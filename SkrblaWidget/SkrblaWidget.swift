//
//  SkrblaWidget.swift
//  SkrblaWidget
//
//  Dnešní útrata proti dennímu limitu a maskot, který na ni reaguje. Čísla připravuje aplikace,
//  widget je jen čte z App Group.
//

import AppIntents
import SwiftUI
import WidgetKit

struct SummaryEntry: TimelineEntry {
    let date: Date
    var summary: WidgetSummary?
    /// Snímek pohybu maskota.
    var frame = 0
    /// Maskot právě reaguje na ťuknutí.
    var isPoked = false

    /// Nil, když aplikace žádná platná čísla nepřipravila.
    var day: WidgetSummary.Day? { summary?.day(at: date) }
    var monthlyBudget: Double { summary?.monthlyBudget ?? 0 }
    var mood: MascotMood { MascotMood(day: day, monthlyBudget: monthlyBudget, date: date) }
    var line: String {
        let awaitsPayday = day?.awaitsPayday == true
        return isPoked && !awaitsPayday ? mood.pokedLine : mood.line(at: date, awaitsPayday: awaitsPayday)
    }

    /// Ukázka pro galerii widgetů.
    static let sample = preview(spent: 254, limit: 620, monthSpent: 12_400)

    static func preview(spent: Double, limit: Double?, monthSpent: Double, date: Date = .now, frame: Int = 0) -> Self {
        let calendar = AnalyticsPeriod.calendar
        let today = calendar.startOfDay(for: date)
        let days = (-6...0).compactMap { offset in
            calendar.date(byAdding: .day, value: offset, to: today).map {
                WidgetSummary.Day(
                    start: $0, spent: offset == 0 ? spent : offset == -2 ? 900 : 300, limit: limit, monthSpent: monthSpent
                )
            }
        }
        let summary = WidgetSummary(
            monthlyBudget: limit == nil ? 0 : 20_000, days: days, end: today.addingTimeInterval(86_400)
        )
        return SummaryEntry(date: date, summary: summary, frame: frame)
    }
}

struct SummaryProvider: TimelineProvider {
    func placeholder(in context: Context) -> SummaryEntry { .sample }

    func getSnapshot(in context: Context, completion: @escaping (SummaryEntry) -> Void) {
        let entry = SummaryEntry(date: .now, summary: .load())
        completion(context.isPreview && entry.day == nil ? .sample : entry)
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SummaryEntry>) -> Void) {
        let now = Date()
        let summary = WidgetSummary.load()
        let isPoked = PokeMascotIntent.wasJustPoked(at: now)
        let entries = WidgetFrame.plan(from: now, summary: summary, isPoked: isPoked).enumerated().map { index, frame in
            SummaryEntry(
                date: frame.date, summary: summary, frame: frame.frame,
                isPoked: isPoked && index < 3
            )
        }
        // Zítra se maskot rozhýbe znovu. Nová čísla si o obnovu řeknou sama.
        let calendar = AnalyticsPeriod.calendar
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) ?? now
        completion(Timeline(entries: entries, policy: summary == nil ? .never : .after(tomorrow)))
    }
}

/// Ťuknutí na maskota. Widget se po něm překreslí a maskot zareaguje, aplikace se neotevírá.
struct PokeMascotIntent: AppIntent {
    static let title: LocalizedStringResource = "Pošťouchnout maskota"
    static let isDiscoverable = false
    private static let key = "widget.poke"

    func perform() async throws -> some IntentResult {
        WidgetSummary.sharedDefaults?.set(Date(), forKey: Self.key)
        return .result()
    }

    static func wasJustPoked(at date: Date) -> Bool {
        guard let poke = WidgetSummary.sharedDefaults?.object(forKey: key) as? Date else { return false }
        return (0..<5).contains(date.timeIntervalSince(poke))
    }
}

// MARK: - Texty a barvy

private struct LimitUse {
    let spent: Double
    let limit: Double

    /// Vyčerpaná část, 1 = přesně na limitu. Může být i víc.
    var share: Double { limit > 0 ? spent / limit : spent > 0 ? 1 : 0 }
    var remaining: Double { limit - spent }
    var isOver: Bool { spent > limit }
    var percent: String { "\(Int((share * 100).rounded()))\u{00A0}%" }
}

/// Haléře by na malé ploše jen překážely.
private func money(_ value: Double) -> String { SkrblaTheme.formatCurrency(value.rounded()) }

// MARK: - Vzhled

struct SkrblaWidgetEntryView: View {
    let entry: SummaryEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        let spent = entry.day?.spent
        let today = entry.day.flatMap { day in day.limit.map { LimitUse(spent: day.spent, limit: $0) } }
        switch family {
        case .accessoryCircular: CircularView(spent: spent, today: today)
        case .accessoryRectangular: RectangularView(spent: spent, today: today, awaitsPayday: entry.day?.awaitsPayday == true)
        case .accessoryInline: InlineView(spent: spent, today: today)
        default: MascotCard(entry: entry, family: family)
        }
    }
}

/// Widget na ploše: nahoře čísla, dole maskot v náladě podle nich.
struct MascotCard: View {
    let entry: SummaryEntry
    let family: WidgetFamily

    var body: some View {
        GeometryReader { proxy in
            let isWaiting = entry.mood == .noBudget
            let spot = isWaiting ? MascotLayout.seat(in: proxy.size) : MascotLayout.center(in: proxy.size)
            ZStack(alignment: .topLeading) {
                if isWaiting {
                    let slot = MascotLayout.slot(in: proxy.size)
                    BudgetSlot(isCaretVisible: entry.frame.isMultiple(of: 2), showsCurrency: family != .systemSmall, height: slot.height)
                        .frame(width: slot.width, height: slot.height)
                        .position(x: slot.midX, y: slot.midY)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                Button(intent: PokeMascotIntent()) {
                    MascotCharacter(mood: entry.mood, frame: entry.frame, size: spot.size)
                        // Po ťuknutí nadskočí.
                        .offset(y: entry.isPoked && !entry.frame.isMultiple(of: 2) ? -spot.size * 0.08 : 0)
                        .contentShape(Circle())
                }
                .buttonStyle(MascotButtonStyle())
                .accessibilityLabel("Pošťouchnout maskota")
                .animation(.mascot, value: entry.frame)
                // Jiná nálada je jiná postavička, stará odjede dolů a nová vyskočí.
                .id(entry.mood)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .position(x: spot.x, y: spot.y)

                texts
                    .foregroundStyle(entry.mood.textColor)
                    .padding(16)
                    .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
                    .allowsHitTesting(false)
            }
        }
    }

    @ViewBuilder
    private var texts: some View {
        switch family {
        case .systemSmall:
            headline(numberSize: entry.mood == .noBudget ? 24 : 27)
        case .systemMedium:
            VStack(alignment: .leading, spacing: 0) {
                headline(numberSize: 32)
                quip.padding(.top, 2)
                Spacer(minLength: 6)
                if entry.day?.limit != nil { WeekRow(entry: entry, dot: 18) }
            }
            .frame(width: 166, alignment: .leading)
        default:
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) {
                    headline(numberSize: 38)
                    Spacer(minLength: 12)
                    if let day = entry.day, day.limit != nil {
                        let month = LimitUse(spent: day.monthSpent, limit: entry.monthlyBudget)
                        figure(month.isOver ? "Rozpočet přečerpán" : "Z rozpočtu zbývá", abs(month.remaining), size: 20)
                    }
                }
                quip.padding(.top, 2)
                if entry.day?.limit != nil {
                    WeekRow(entry: entry, dot: 26).padding(.top, 14)
                }
            }
        }
    }

    private var quip: some View {
        Text(entry.line)
            .font(.system(size: 14, weight: .semibold, design: .rounded))
            .opacity(0.9)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .contentTransition(.opacity)
    }

    @ViewBuilder
    private func headline(numberSize: CGFloat) -> some View {
        if let day = entry.day {
            if let limit = day.limit {
                let today = LimitUse(spent: day.spent, limit: limit)
                figure(today.isOver ? "Dnes přes limit" : "Dnes zbývá", abs(today.remaining), size: numberSize)
            } else {
                figure("Dnes utraceno", day.spent, size: numberSize)
            }
        } else {
            Text("Otevři Skrblu")
                .font(.system(size: numberSize * 0.7, weight: .heavy, design: .rounded))
                .minimumScaleFactor(0.7)
        }
    }

    private func figure(_ title: String, _ amount: Double, size: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: -1) {
            Text(title)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .opacity(0.9)
            Text(money(amount))
                .font(.system(size: size, weight: .heavy, design: .rounded))
                .monospacedDigit()
                .contentTransition(.numericText(value: amount))
                .minimumScaleFactor(0.5)
                .privacySensitive()
        }
        .lineLimit(1)
        .accessibilityElement(children: .combine)
    }
}

/// Prázdné políčko, které čeká na vyplnění. Kurzor v něm mezi snímky bliká.
private struct BudgetSlot: View {
    let isCaretVisible: Bool
    /// Na malé velikosti by měnu zakryly maskotovy nohy.
    let showsCurrency: Bool
    let height: CGFloat
    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: min(height * 0.36, 18), style: .continuous)
        let ink = MascotMood.noBudget.textColor
        HStack(spacing: height * 0.16) {
            Text("Rozpočet")
                .font(.system(size: height * 0.32, weight: .bold, design: .rounded))
            Capsule()
                .frame(width: 2.5, height: height * 0.46)
                .opacity(isCaretVisible ? 1 : 0.15)
            Spacer(minLength: 0)
            if showsCurrency {
                Text("Kč")
                    .font(.system(size: height * 0.36, weight: .heavy, design: .rounded))
                    .opacity(0.45)
            }
        }
        .lineLimit(1)
        .foregroundStyle(ink)
        .padding(.horizontal, height * 0.32)
        .frame(maxHeight: .infinity)
        // Tónovaná plocha zná jen průhlednost, na plné bílé by text zmizel.
        .background(.white.opacity(renderingMode == .fullColor ? 0.92 : 0.16), in: shape)
        .overlay {
            shape.strokeBorder(ink.opacity(0.45), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
        }
        .accessibilityElement()
        .accessibilityLabel("Rozpočet není vyplněný")
    }
}

/// Výchozí styl maskota po ťuknutí zprůhlední, dokud se widget nepřekreslí.
private struct MascotButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label }
}

/// Které dny tohoto týdne se vešly do limitu.
private struct WeekRow: View {
    let entry: SummaryEntry
    let dot: CGFloat

    private static let names = ["Po", "Út", "St", "Čt", "Pá", "So", "Ne"]

    var body: some View {
        let week = entry.summary?.week(at: entry.date) ?? []
        HStack(spacing: 0) {
            ForEach(Array(zip(Self.names, week).enumerated()), id: \.offset) { index, item in
                VStack(spacing: 3) {
                    Text(item.0)
                        .font(.system(size: dot > 20 ? 12 : 10, weight: .bold, design: .rounded))
                        .opacity(isToday(item.1) ? 1 : 0.75)
                    mark(item.1)
                        .frame(width: dot, height: dot)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Tento týden v limitu \(week.filter { isPast($0) && $0?.isOver == false }.count) dní")
    }

    private func isToday(_ day: WidgetSummary.Day?) -> Bool { day != nil && day == entry.day }
    private func isPast(_ day: WidgetSummary.Day?) -> Bool { day.map { $0.start <= entry.date } ?? false }

    @ViewBuilder
    private func mark(_ day: WidgetSummary.Day?) -> some View {
        if let day, isPast(day) {
            Circle()
                .fill(.white.opacity(day.isOver ? 0.25 : 1))
                .overlay {
                    Image(systemName: day.isOver ? "xmark" : "checkmark")
                        .font(.system(size: dot * 0.48, weight: .black))
                        .foregroundStyle(day.isOver ? .white : entry.mood.skyColors[0])
                        .contentTransition(.symbolEffect(.replace))
                }
                .overlay {
                    if isToday(day) { Circle().strokeBorder(.white, lineWidth: 1.5).padding(-3) }
                }
        } else {
            Circle().fill(.white.opacity(0.2))
        }
    }
}

// MARK: - Zamčená obrazovka

private struct CircularView: View {
    let spent: Double?
    let today: LimitUse?

    var body: some View {
        if let today {
            Gauge(value: min(today.share, 1)) {
                Image(systemName: "creditcard.fill")
            } currentValueLabel: {
                Text(today.percent).privacySensitive()
            }
            .gaugeStyle(.accessoryCircularCapacity)
            .accessibilityLabel("Vyčerpáno z denního limitu")
            .accessibilityValue(today.percent)
        } else if let spent {
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 0) {
                    Text("Dnes").font(.caption2)
                    Text(money(spent))
                        .font(.headline)
                        .minimumScaleFactor(0.5)
                        .privacySensitive()
                }
                .lineLimit(1)
                .padding(6)
            }
        } else {
            ZStack {
                AccessoryWidgetBackground()
                Image(systemName: "creditcard.fill")
            }
            .accessibilityLabel("Otevři Skrblu")
        }
    }
}

private struct RectangularView: View {
    let spent: Double?
    let today: LimitUse?
    let awaitsPayday: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let today {
                Text(today.isOver ? "Dnes přes limit" : "Dnes zbývá")
                    .font(.caption)
                Text(money(abs(today.remaining)))
                    .font(.headline)
                    .privacySensitive()
                    .widgetAccentable()
                Gauge(value: min(today.share, 1)) { EmptyView() }
                    .gaugeStyle(.accessoryLinearCapacity)
            } else if let spent {
                Text("Dnes utraceno")
                    .font(.caption)
                Text(money(spent))
                    .font(.headline)
                    .privacySensitive()
                    .widgetAccentable()
                Text(awaitsPayday ? "Přišla výplata?" : "Nastav si rozpočet")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Text("Otevři Skrblu")
            }
        }
        .lineLimit(1)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct InlineView: View {
    let spent: Double?
    let today: LimitUse?

    var body: some View {
        Group {
            if let today {
                Text(today.isOver ? "\(money(-today.remaining)) přes limit" : "Dnes zbývá \(money(today.remaining))")
            } else if let spent {
                Text("Dnes utraceno \(money(spent))")
            } else {
                Text("Otevři Skrblu")
            }
        }
        .privacySensitive()
    }
}

// MARK: - Widget

struct SkrblaWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetSummary.widgetKind, provider: SummaryProvider()) { entry in
            SkrblaWidgetEntryView(entry: entry)
                // Bez rozpočtu vede celý widget k jeho vyplnění, malý ani jinak odkaz mít neumí.
                .widgetURL(entry.mood == .noBudget ? SkrblaLink.budget : nil)
                .containerBackground(for: .widget) { MascotScene(mood: entry.mood, frame: entry.frame) }
        }
        .configurationDisplayName("Denní limit")
        .description("Maskot hlídá, kolik dnes ještě můžeš utratit.")
        .supportedFamilies([
            .systemSmall, .systemMedium, .systemLarge, .accessoryCircular, .accessoryRectangular, .accessoryInline
        ])
        // Maskot sahá až k okraji.
        .contentMarginsDisabled()
    }
}

#Preview(as: .systemSmall) {
    SkrblaWidget()
} timeline: {
    SummaryEntry.sample
    SummaryEntry.preview(spent: 254, limit: 620, monthSpent: 12_400, frame: 1)
    SummaryEntry.preview(spent: 560, limit: 620, monthSpent: 17_000, frame: 1)
    SummaryEntry.preview(spent: 754, limit: 620, monthSpent: 18_900)
    SummaryEntry.preview(spent: 254, limit: nil, monthSpent: 12_400)
    SummaryEntry(date: .now, summary: nil)
}
