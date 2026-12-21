//
//  DailyLimitLiveActivity.swift
//  SkrblaWidget
//
//  Dnešní útrata proti dennímu limitu na zamčené obrazovce a v Dynamic Islandu.
//  Systém animuje jen přechod mezi dvěma stavy, proto mají prvky v každém stavu stejnou stavbu.
//

import ActivityKit
import SwiftUI
import WidgetKit

private typealias LimitState = DailyLimitAttributes.ContentState

struct DailyLimitLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: DailyLimitAttributes.self) { context in
            LimitCard(state: context.state, isStale: context.isStale)
                .activityBackgroundTint(.black)
                .activitySystemActionForegroundColor(.white)
                .widgetURL(SkrblaLink.home)
        } dynamicIsland: { context in
            let state = context.state
            return DynamicIsland {
                // Jediná oblast přes celou šířku, scéna z ní sahá nahoru až ke kameře.
                DynamicIslandExpandedRegion(.bottom) {
                    LimitCard(state: state, isStale: context.isStale, isIsland: true)
                        .padding(.top, -LimitCard.cameraHeight)
                }
            } compactLeading: {
                IslandWidthReader { isLimited in
                    // Celé zmenšené, vedle částky by se jinak prstenec uřízl.
                    let side: CGFloat = isLimited ? 22 : LimitRing.side
                    LimitRing(state: state, isStale: context.isStale)
                        .scaleEffect(side / LimitRing.side)
                        .frame(width: side, height: side)
                }
            } compactTrailing: {
                IslandWidthReader { isLimited in
                    CompactAmount(state: state, isLimited: isLimited)
                }
            } minimal: {
                LimitRing(state: state, isStale: context.isStale)
                    .accessibilityLabel(state.spokenText)
            }
            // Barva až k okraji ostrovu.
            .contentMargins(.all, 0, for: .expanded)
            .widgetURL(SkrblaLink.home)
            .keylineTint(state.tint)
        }
    }
}

// MARK: - Texty a barvy

private extension DailyLimitAttributes.ContentState {
    /// Stejné rozdělení barev jako v přehledu: v pořádku, blízko limitu, přes limit.
    var tint: Color {
        if isOver { return SkrblaTheme.coral }
        return share >= 0.8 ? SkrblaTheme.mustard : SkrblaTheme.lime
    }

    /// Na černém podkladu by šedá kategorie Ostatní splynula s dráhou.
    func color(of category: ExpenseCategory) -> Color {
        category == .other ? Color(hex: 0xA9A7B2) : category.color
    }

    var percentText: String { "\(Int((share * 100).rounded()))\u{00A0}%" }

    var headlineText: String {
        hidesAmounts ? percentText : Self.money(abs(remaining))
    }

    var compactText: String {
        hidesAmounts ? percentText : (isOver ? "−" : "") + Self.money(abs(remaining))
    }

    /// Bez měny a tisíce zkráceně, pro ostrov sdílený s jinou aplikací.
    var shortText: String {
        if hidesAmounts { return percentText }
        let value = abs(remaining).rounded()
        let sign = isOver ? "−" : ""
        guard value >= 1_000 else { return sign + String(Int(value)) }
        let thousands = value / 1_000
        let digits = thousands < 9.95 ? 1 : 0
        return sign + thousands.formatted(
            .number.precision(.fractionLength(0...digits)).locale(Locale(identifier: "cs_CZ"))
        ) + "k"
    }

    func label(isStale: Bool) -> String {
        if hidesAmounts { return isStale ? "Včera z limitu" : "Dnes z limitu" }
        if isOver { return isStale ? "Včera přes limit" : "Dnes přes limit" }
        return isStale ? "Včera zbylo" : "Dnes zbývá"
    }

    var spokenText: String {
        hidesAmounts ? "Vyčerpáno \(percentText) denního limitu" : "\(label(isStale: false)) \(headlineText)"
    }

    /// Haléře by na malé ploše jen překážely.
    static func money(_ value: Double) -> String { SkrblaTheme.formatCurrency(value.rounded()) }
}

private extension Animation {
    static let limit = Animation.spring(duration: 0.9, bounce: 0.22)
}

// MARK: - Zamčená obrazovka

/// Stejná scéna jako ve widgetu na ploše: vlevo čísla, vpravo maskot, který na výdaj zareaguje.
private struct LimitCard: View {
    let state: LimitState
    let isStale: Bool
    var isIsland = false

    static let cameraHeight: CGFloat = 37
    @Environment(\.isLuminanceReduced) private var isLuminanceReduced

    var body: some View {
        let mood = state.mood(isStale: isStale)
        VStack(alignment: .leading, spacing: isIsland ? 12 : 5) {
            LimitHeadline(state: state, isStale: isStale, size: isIsland ? 44 : 34)
            LimitBar(state: state)
            // V ostrovu stačí částka a maskot, celý se otevírá ťuknutím.
            if !isIsland { LastExpenseRow(state: state) }
        }
        // Ostrov má kulatější rohy.
        .padding(.leading, isIsland ? 26 : 16)
        .padding(.vertical, 13)
        // Vpravo je místo pro maskota.
        .padding(.trailing, 178)
        .frame(height: 158)
        .background {
            GeometryReader { proxy in
                let spot = MascotLayout.center(in: proxy.size)
                ZStack {
                    // Na ztlumeném displeji by barevná plocha svítila zbytečně.
                    if !isLuminanceReduced { MascotScene(mood: mood, frame: state.pose) }
                    // Podklad ostrovu je vždycky černý, bez přechodu by kamera ve scéně tvořila díru.
                    if isIsland {
                        LinearGradient(
                            stops: [.init(color: .black, location: 0.22), .init(color: .clear, location: 0.52)],
                            startPoint: .top, endPoint: .bottom
                        )
                    }
                    MoodyMascot(mood: mood, pose: state.pose, size: spot.size)
                        // Spodek scény v ostrovu zakrývá jeho rámeček.
                        .position(x: spot.x, y: spot.y - (isIsland ? 9 : 0))
                }
            }
        }
        .clipped()
    }
}

private struct MoodyMascot: View {
    let mood: MascotMood
    let pose: Int
    let size: CGFloat

    // Bez `.id` a přechodu: živá aktivita by je přehrála při každé póze a maskot by problikával.
    var body: some View {
        MascotCharacter(mood: mood, frame: pose, size: size)
            .animation(.mascot, value: pose)
    }
}

private struct LimitHeadline: View {
    let state: LimitState
    let isStale: Bool
    let size: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(state.label(isStale: isStale))
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.white.opacity(0.9))
                .contentTransition(.opacity)
            Text(state.headlineText)
                .font(.system(size: size, weight: .medium, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.white)
                .contentTransition(.numericText(value: state.hidesAmounts ? state.share : state.remaining))
                .minimumScaleFactor(0.55)
        }
        .lineLimit(1)
        .animation(.limit, value: state)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Pruh

/// Útrata poskládaná z kategorií. Dráha je celý limit, po překročení celá útrata a limit na ní označí ryska.
private struct LimitBar: View {
    let state: LimitState

    private static let height: CGFloat = 16
    private static let knob: CGFloat = 26

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let total = max(state.limit, state.spent, 1)
            let end = width * min(state.spent / total, 1)
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(.black.opacity(0.35))

                // Všechny kategorie jsou tu pořád, jen s nulovou šířkou. Nová tak z nuly vyroste.
                HStack(spacing: 0) {
                    ForEach(ExpenseCategory.allCases) { category in
                        let part = width * state.amount(of: category) / total
                        Rectangle()
                            .fill(state.color(of: category))
                            .padding(.trailing, part > 5 ? 2 : 0)
                            .frame(width: part)
                    }
                }
                .clipShape(Capsule())

                Capsule()
                    .fill(.white)
                    .frame(width: 3, height: Self.height + 6)
                    .offset(x: width * state.limit / total - 1.5)
                    .opacity(state.isOver && state.limit > 0 ? 1 : 0)

                Circle()
                    .fill(.white)
                    .frame(width: Self.knob, height: Self.knob)
                    .overlay {
                        Image(systemName: state.lastCategory.systemImage)
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(.black)
                            .contentTransition(.symbolEffect(.replace))
                    }
                    .overlay { Circle().strokeBorder(.black, lineWidth: 2).padding(-2) }
                    .offset(x: min(max(end - Self.knob / 2, 0), width - Self.knob))
            }
            .frame(height: Self.height)
            .frame(maxHeight: .infinity)
        }
        .frame(height: Self.knob)
        .animation(.limit, value: state)
        .accessibilityElement()
        .accessibilityLabel("Vyčerpáno \(state.percentText) denního limitu")
    }
}

// MARK: - Poslední výdaj

private struct LastExpenseRow: View {
    let state: LimitState

    private static let height: CGFloat = 32

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: -1) {
                Text(state.lastTitle)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                Text(state.hidesAmounts ? state.lastCategory.rawValue : "− \(LimitState.money(state.lastAmount))")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.85))
            }
            .lineLimit(1)
            // Nový výdaj starý vystrčí nahoru.
            .id("\(state.lastTitle)-\(state.lastAmount)")
            .transition(.push(from: .bottom))

            Spacer(minLength: 0)

            Link(destination: SkrblaLink.add) {
                // Vedle maskota zbývá místo jen na plus.
                Image(systemName: "plus")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .frame(height: Self.height)
                    .background(.white.opacity(0.22), in: .capsule)
            }
            .accessibilityLabel("Přidat výdaj")
        }
        .frame(height: Self.height)
        .clipped()
        .animation(.limit, value: state)
    }
}

// MARK: - Kroužek

/// Předá obsahu, jestli se o ostrov dělí jiná aplikace. Starší iOS to neprozradí.
private struct IslandWidthReader<Content: View>: View {
    @ViewBuilder let content: (Bool) -> Content

    var body: some View {
        if #available(iOS 27.0, *) {
            Reader(content: content)
        } else {
            content(false)
        }
    }

    @available(iOS 27.0, *)
    private struct Reader: View {
        let content: (Bool) -> Content
        @Environment(\.isDynamicIslandLimitedInWidth) private var isLimited

        var body: some View { content(isLimited) }
    }
}

/// Částka v malém ostrovu. Když se o ostrov dělí jiná aplikace, zbývá na ni jen pár bodů vedle kolečka.
private struct CompactAmount: View {
    let state: LimitState
    let isLimited: Bool

    var body: some View {
        // Radši kratší nebo žádná částka než uříznutá.
        ViewThatFits(in: .horizontal) {
            if !isLimited { amount(state.compactText, size: 15) }
            amount(state.shortText, size: 15)
            amount(state.shortText, size: 12)
            // Přes limit je částka červená, znaménko se dá oželet.
            amount(state.shortText.replacingOccurrences(of: "−", with: ""), size: 12)
            Color.clear.frame(width: 0, height: 0)
        }
        .accessibilityElement()
        .accessibilityLabel(state.spokenText)
    }

    private func amount(_ text: String, size: CGFloat) -> some View {
        Text(text)
            .font(.system(size: size, weight: .semibold, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(state.tint)
            .contentTransition(.numericText(value: state.remaining))
            .lineLimit(1)
            .fixedSize()
    }
}

/// Maskot v barvách své nálady, prstenec kolem ukazuje vyčerpanou část limitu.
private struct LimitRing: View {
    let state: LimitState
    let isStale: Bool
    static let side: CGFloat = 27

    var body: some View {
        let mood = state.mood(isStale: isStale)
        ZStack {
            Circle()
                .fill(LinearGradient(colors: mood.skyColors, startPoint: .top, endPoint: .bottom))
                .overlay {
                    MoodyMascot(mood: mood, pose: state.pose, size: 19)
                        .offset(y: 2)
                }
                .clipShape(Circle())
                .padding(2.5)
            Circle()
                .stroke(state.tint.opacity(0.3), lineWidth: 2)
            Circle()
                .trim(from: 0, to: min(state.share, 1))
                .stroke(state.tint, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .padding(1)
        .frame(width: Self.side, height: Self.side)
        .animation(.limit, value: state)
        .accessibilityHidden(true)
    }
}

// MARK: - Náhledy

private extension DailyLimitAttributes.ContentState {
    static func sample(_ slices: [Slice], last: String, hidesAmounts: Bool = false) -> Self {
        Self(
            limit: 620, spent: slices.reduce(0) { $0 + $1.amount }, slices: slices,
            lastTitle: last, lastAmount: slices.last?.amount ?? 0, lastCategory: slices.last?.category ?? .other,
            hidesAmounts: hidesAmounts
        )
    }

    static let morning = sample([.init(category: .food, amount: 85)], last: "Káva")
    static let noon = sample(
        [.init(category: .food, amount: 254), .init(category: .transport, amount: 60)],
        last: "Tramvaj"
    )
    static let evening = sample(
        [.init(category: .food, amount: 254), .init(category: .transport, amount: 60),
         .init(category: .entertainment, amount: 440)],
        last: "Kino"
    )
}

#Preview("Zamčená obrazovka", as: .content, using: DailyLimitAttributes(day: .now, startedAt: .now)) {
    DailyLimitLiveActivity()
} contentStates: {
    DailyLimitAttributes.ContentState.morning
    DailyLimitAttributes.ContentState.noon
    DailyLimitAttributes.ContentState.evening
}

#Preview("Dynamic Island", as: .dynamicIsland(.expanded), using: DailyLimitAttributes(day: .now, startedAt: .now)) {
    DailyLimitLiveActivity()
} contentStates: {
    DailyLimitAttributes.ContentState.morning
    DailyLimitAttributes.ContentState.noon
    DailyLimitAttributes.ContentState.evening
}
