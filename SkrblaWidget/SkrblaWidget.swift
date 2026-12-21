//
//  SkrblaWidget.swift
//  SkrblaWidget
//
//  Dnešní útrata proti dennímu limitu a stav měsíčního rozpočtu. Čísla připravuje aplikace,
//  widget je jen čte z App Group.
//

import SwiftUI
import WidgetKit

struct SummaryEntry: TimelineEntry {
    let date: Date
    let monthlyBudget: Double
    /// Nil, když aplikace žádná platná čísla nepřipravila.
    let day: WidgetSummary.Day?

    init(date: Date, summary: WidgetSummary?) {
        self.date = date
        monthlyBudget = summary?.monthlyBudget ?? 0
        day = summary?.day(at: date)
    }

    init(date: Date, monthlyBudget: Double, day: WidgetSummary.Day?) {
        self.date = date
        self.monthlyBudget = monthlyBudget
        self.day = day
    }

    /// Ukázka pro galerii widgetů.
    static let sample = SummaryEntry(
        date: .now, monthlyBudget: 20_000,
        day: .init(start: .now, spent: 254, limit: 620, monthSpent: 12_400)
    )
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
        let dates = summary?.refreshDates(from: now) ?? [now]
        // Další obnovu si vyžádá aplikace, až bude mít nová čísla.
        completion(Timeline(entries: dates.map { SummaryEntry(date: $0, summary: summary) }, policy: .never))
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

    /// V pořádku, blízko limitu, přes limit.
    func color(_ scheme: ColorScheme) -> Color {
        if isOver { return SkrblaTheme.coral }
        return share >= 0.8 ? SkrblaTheme.mustard : SkrblaTheme.positive(scheme)
    }
}

/// Haléře by na malé ploše jen překážely.
private func money(_ value: Double) -> String { SkrblaTheme.formatCurrency(value.rounded()) }

// MARK: - Vzhled

struct SkrblaWidgetEntryView: View {
    let entry: SummaryEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        if let day = entry.day {
            let today = day.limit.map { LimitUse(spent: day.spent, limit: $0) }
            let month = LimitUse(spent: day.monthSpent, limit: entry.monthlyBudget)
            switch family {
            case .accessoryCircular: CircularView(spent: day.spent, today: today)
            case .accessoryRectangular: RectangularView(spent: day.spent, today: today)
            case .accessoryInline: InlineView(spent: day.spent, today: today)
            case .systemSmall:
                TodayView(spent: day.spent, today: today)
            case .systemMedium:
                HStack(spacing: 20) {
                    TodayView(spent: day.spent, today: today)
                    if today != nil { MonthView(month: month) }
                }
            default:
                VStack(spacing: 24) {
                    TodayView(spent: day.spent, today: today)
                    if today != nil { MonthView(month: month) }
                }
            }
        } else {
            MissingView()
        }
    }
}

/// Po odhlášení, před prvním spuštěním, nebo když se aplikace dlouho neotevřela.
private struct MissingView: View {
    @Environment(\.widgetFamily) private var family

    var body: some View {
        switch family {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                Image(systemName: "creditcard.fill")
            }
            .accessibilityLabel("Otevři Skrblu")
        case .accessoryRectangular, .accessoryInline:
            Text("Otevři Skrblu")
        default:
            VStack(alignment: .leading, spacing: 4) {
                Text("Skrbla").font(.headline)
                Text("Otevři aplikaci, ať má widget čerstvá čísla.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}

private struct TodayView: View {
    let spent: Double
    let today: LimitUse?

    var body: some View {
        if let today {
            FigureView(
                title: today.isOver ? "Dnes přes limit" : "Dnes zbývá",
                amount: abs(today.remaining), gauge: today,
                caption: "\(money(spent)) z \(money(today.limit))"
            )
        } else {
            VStack(alignment: .leading, spacing: 0) {
                HeadlineView(title: "Dnes utraceno", amount: spent, color: nil)
                Spacer(minLength: 8)
                Text("Pro denní limit si nastav rozpočet")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}

private struct MonthView: View {
    let month: LimitUse

    var body: some View {
        FigureView(
            title: month.isOver ? "Rozpočet přečerpán" : "Z rozpočtu zbývá",
            amount: abs(month.remaining), gauge: month,
            caption: "\(money(month.spent)) z \(money(month.limit))"
        )
    }
}

private struct FigureView: View {
    let title: String
    let amount: Double
    let gauge: LimitUse
    let caption: String
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let color = gauge.color(colorScheme)
        VStack(alignment: .leading, spacing: 0) {
            HeadlineView(title: title, amount: amount, color: gauge.isOver ? color : nil)
            Spacer(minLength: 8)
            BarView(share: gauge.share, color: color)
            Text(caption)
                .font(.caption)
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.top, 8)
                .privacySensitive()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .combine)
    }
}

private struct HeadlineView: View {
    let title: String
    let amount: Double
    /// Nil = běžná barva textu.
    let color: Color?
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .minimumScaleFactor(0.8)
            Text(money(amount))
                .font(.system(.title, design: .rounded, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(color ?? SkrblaTheme.text(colorScheme))
                .minimumScaleFactor(0.5)
                .privacySensitive()
        }
        .lineLimit(1)
    }
}

private struct BarView: View {
    let share: Double
    let color: Color

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(color.opacity(0.22))
                if share > 0 {
                    // Nejmenší útrata je aspoň kolečko, jinak by se tvar zdeformoval.
                    Capsule()
                        .fill(color)
                        .frame(width: max(proxy.size.width * min(share, 1), proxy.size.height))
                        .widgetAccentable()
                }
            }
        }
        .frame(height: 10)
        .accessibilityHidden(true)
    }
}

// MARK: - Zamčená obrazovka

private struct CircularView: View {
    let spent: Double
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
        } else {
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
        }
    }
}

private struct RectangularView: View {
    let spent: Double
    let today: LimitUse?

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
            } else {
                Text("Dnes utraceno")
                    .font(.caption)
                Text(money(spent))
                    .font(.headline)
                    .privacySensitive()
                    .widgetAccentable()
                Text("Nastav si rozpočet")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .lineLimit(1)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct InlineView: View {
    let spent: Double
    let today: LimitUse?

    var body: some View {
        Group {
            if let today {
                Text(today.isOver ? "\(money(-today.remaining)) přes limit" : "Dnes zbývá \(money(today.remaining))")
            } else {
                Text("Dnes utraceno \(money(spent))")
            }
        }
        .privacySensitive()
    }
}

// MARK: - Widget

private struct WidgetBackground: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View { SkrblaTheme.surface(colorScheme) }
}

struct SkrblaWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetSummary.widgetKind, provider: SummaryProvider()) { entry in
            SkrblaWidgetEntryView(entry: entry)
                .containerBackground(for: .widget) { WidgetBackground() }
        }
        .configurationDisplayName("Denní limit")
        .description("Kolik dnes ještě můžeš utratit a jak je na tom měsíční rozpočet.")
        .supportedFamilies([
            .systemSmall, .systemMedium, .systemLarge, .accessoryCircular, .accessoryRectangular, .accessoryInline
        ])
    }
}

private extension SummaryEntry {
    static func preview(spent: Double, limit: Double?, monthSpent: Double) -> SummaryEntry {
        SummaryEntry(
            date: .now, monthlyBudget: limit == nil ? 0 : 20_000,
            day: .init(start: .now, spent: spent, limit: limit, monthSpent: monthSpent)
        )
    }
}

#Preview(as: .systemSmall) {
    SkrblaWidget()
} timeline: {
    SummaryEntry.sample
    SummaryEntry.preview(spent: 560, limit: 620, monthSpent: 17_000)
    SummaryEntry.preview(spent: 754, limit: 620, monthSpent: 20_900)
    SummaryEntry.preview(spent: 254, limit: nil, monthSpent: 12_400)
    SummaryEntry(date: .now, summary: nil)
}
