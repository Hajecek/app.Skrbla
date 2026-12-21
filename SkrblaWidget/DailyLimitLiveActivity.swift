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
                DynamicIslandExpandedRegion(.leading, priority: 1) {
                    LimitHeadline(state: state, isStale: context.isStale, size: 28)
                        // Oblast vedle kamery je úzká, číslo ale leží až pod ní.
                        .fixedSize()
                        .padding(.leading, 6)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    MoodyMascot(mood: state.mood(isStale: context.isStale), pose: state.pose, size: 58)
                        .padding(.trailing, 10)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 6) {
                        LimitBar(state: state)
                        LastExpenseRow(state: state, height: 28)
                    }
                    .padding(.horizontal, 6)
                    // Ostrov má nejvýš 160 bodů, bez toho by spodní řádek uřízly rohy.
                    .padding(.top, -10)
                }
            } compactLeading: {
                MoodyMascot(mood: state.mood(isStale: context.isStale), pose: state.pose, size: 26)
            } compactTrailing: {
                Text(state.compactText)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(state.tint)
                    .contentTransition(.numericText(value: state.remaining))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .accessibilityLabel(state.spokenText)
            } minimal: {
                LimitRing(state: state)
                    .frame(width: 23, height: 23)
                    .accessibilityLabel(state.spokenText)
            }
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
    @Environment(\.isLuminanceReduced) private var isLuminanceReduced

    var body: some View {
        let mood = state.mood(isStale: isStale)
        VStack(alignment: .leading, spacing: 5) {
            LimitHeadline(state: state, isStale: isStale, size: 34, color: .white)
            LimitBar(state: state, track: .black.opacity(0.35))
            LastExpenseRow(state: state, color: .white)
        }
        .padding(.leading, 16)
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
                    MoodyMascot(mood: mood, pose: state.pose, size: spot.size)
                        .position(x: spot.x, y: spot.y)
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
    /// Bez barvy se bere barva stavu, ta patří na černou.
    var color: Color?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(state.label(isStale: isStale))
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle((color ?? state.tint).opacity(color == nil ? 0.75 : 0.9))
                .contentTransition(.opacity)
            Text(state.headlineText)
                .font(.system(size: size, weight: .medium, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(color ?? state.tint)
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
    var track: Color?

    private static let height: CGFloat = 16
    private static let knob: CGFloat = 26

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let total = max(state.limit, state.spent, 1)
            let end = width * min(state.spent / total, 1)
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(track ?? state.tint.opacity(0.24))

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
    var height: CGFloat = 32
    /// Na barevné kartě vedle maskota zbývá místo jen na plus.
    var color: Color?

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: -1) {
                Text(state.lastTitle)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                Text(state.hidesAmounts ? state.lastCategory.rawValue : "− \(LimitState.money(state.lastAmount))")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(color == nil ? 0.6 : 0.85))
            }
            .lineLimit(1)
            // Nový výdaj starý vystrčí nahoru.
            .id("\(state.lastTitle)-\(state.lastAmount)")
            .transition(.push(from: .bottom))

            Spacer(minLength: 0)

            Link(destination: SkrblaLink.add) {
                Group {
                    if color == nil {
                        Label("Přidat", systemImage: "plus")
                    } else {
                        Image(systemName: "plus")
                    }
                }
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(color ?? state.tint)
                .padding(.horizontal, 16)
                .frame(height: height)
                .background((color ?? state.tint).opacity(0.22), in: .capsule)
            }
            .accessibilityLabel("Přidat výdaj")
        }
        .frame(height: height)
        .clipped()
        .animation(.limit, value: state)
    }
}

// MARK: - Kroužek

private struct LimitRing: View {
    let state: LimitState

    var body: some View {
        ZStack {
            Circle()
                .stroke(state.tint.opacity(0.3), lineWidth: 3)
            Circle()
                .trim(from: 0, to: min(state.share, 1))
                .stroke(state.tint, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Image(systemName: state.isOver ? "exclamationmark" : state.lastCategory.systemImage)
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(state.tint)
                .contentTransition(.symbolEffect(.replace))
        }
        .padding(1.5)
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
