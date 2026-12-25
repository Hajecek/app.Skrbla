//
//  OnboardingChrome.swift
//  Skrbla
//
//  Všechno kolem jeviště: řada mincí nahoře, slova, tlačítko a mince letící do kapsy.
//

import SwiftUI

// MARK: - Horní lišta

/// Za každou dohranou scénu padne do řady mince.
struct OnboardingBar: View {
    let play: OnboardingPlay
    /// Mince, které už doletěly.
    let landed: Set<OnboardingPlay.Step>
    /// Zvětšený displej malého telefonu, s plnými mincemi by se nevešlo Přeskočit.
    let isTight: Bool
    let onSkip: () -> Void
    /// Kde přihrádky jsou, let mince míří do nich.
    let onPlaced: (OnboardingPlay.Step, CGPoint) -> Void
    let onBackPlaced: (CGPoint) -> Void

    static let slot: CGFloat = 22

    var body: some View {
        let ink = play.step.world.ink, slot = isTight ? 17 : Self.slot
        HStack(spacing: 8) {
            Button { play.back() } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 18, weight: .bold))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .onGeometryChange(for: CGPoint.self) { $0.frame(in: .named(OnboardingView.space)).middle } action: { onBackPlaced($0) }
            .opacity(play.step == .hello ? 0 : 1)
            .disabled(play.step == .hello || play.asking != nil || play.isCelebrating)
            .accessibilityLabel("Zpět")
            .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: isTight ? 3 : 5) {
                ForEach(OnboardingPlay.Step.rewarded) { step in
                    ZStack {
                        Circle()
                            .strokeBorder(ink.opacity(0.5), style: StrokeStyle(lineWidth: 2, dash: [3.4, 3]))
                        if landed.contains(step) {
                            CoinFace(size: slot)
                                .transition(.scaling(from: 1.7))
                        }
                    }
                    .frame(width: slot, height: slot)
                    .onGeometryChange(for: CGPoint.self) { $0.frame(in: .named(OnboardingView.space)).middle } action: { onPlaced(step, $0) }
                }
            }
            .fixedSize()
            .animation(.spring(response: 0.34, dampingFraction: 0.5), value: landed)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Průběh úvodu")
            .accessibilityValue("\(play.earned) z \(OnboardingPlay.Step.rewarded.count)")

            Button("Přeskočit", action: onSkip)
                .font(.system(size: 16, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(height: 44)
                .contentShape(Rectangle())
                .opacity(play.canSkip ? 1 : 0)
                .disabled(!play.canSkip)
                .animation(.easeOut(duration: 0.2), value: play.canSkip)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .buttonStyle(SkrblaPressStyle())
        .foregroundStyle(ink)
        // Barva písma se překlopí, až když k němu dorazí vlna.
        .animation(.easeInOut(duration: 0.2).delay(0.38), value: play.step)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }
}

extension CGRect {
    var middle: CGPoint { CGPoint(x: midX, y: midY) }
}

// MARK: - Mince do kapsy

/// Let mince z jeviště do řady nahoře.
struct FlyingCoin: View, Animatable {
    /// 0 na jevišti, 1 v přihrádce.
    var share: Double
    let from: CGPoint
    let to: CGPoint

    var animatableData: Double {
        get { share }
        set { share = newValue }
    }

    private static let size: CGFloat = 64

    var body: some View {
        let way = Ease.inOut(share)
        let grown = Ease.outBack(share / 0.28)
        CoinFace(size: Self.size)
            .rotation3DEffect(.degrees(way * 720), axis: (x: 0, y: 1, z: 0), perspective: 0.4)
            .scaleEffect(grown * (1 + (OnboardingBar.slot / Self.size - 1) * Ease.inOut((share - 0.3) / 0.7)))
            .position(
                x: from.x + (to.x - from.x) * way,
                // Nejdřív se zvedne, pak zahne k přihrádce.
                y: from.y + (to.y - from.y) * way - 46 * sin(share * .pi)
            )
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

// MARK: - Slova

struct OnboardingWords: View {
    let title: String
    let text: String
    /// Text se mění plynule s číslem, ne celý najednou.
    let isTicking: Bool
    let ink: Color
    /// Za jak dlouho po příchodu scény má nadpis začít.
    let delay: Double
    /// Vedle velkého jeviště na iPadu by drobná slova zanikla.
    let isRoomy: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 10) {
            ZStack(alignment: .top) {
                RisingTitle(text: title, delay: delay, isRoomy: isRoomy)
                    .id(title)
                    .transition(leaving)
            }
            ZStack(alignment: .top) {
                FollowingText(text: text, isTicking: isTicking, delay: delay + (reduceMotion ? 0 : 0.22), isRoomy: isRoomy)
                    .id(title)
                    .transition(leaving)
            }
        }
        .foregroundStyle(ink)
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .animation(.easeOut(duration: 0.3), value: title)
        // VoiceOver čte hned všechno, i co se teprve objevuje.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title.replacing("\n", with: " "))\n\(text)")
        .accessibilityAddTraits(.isHeader)
    }

    /// Slova staré scény jen zmizí, nová se napíšou sama.
    private var leaving: AnyTransition {
        .asymmetric(insertion: .identity, removal: .opacity.animation(.easeOut(duration: 0.14)))
    }
}

/// Nadpis, kterému písmena vyskakují jedno po druhém.
private struct RisingTitle: View {
    let text: String
    let delay: Double
    let isRoomy: Bool

    @State private var progress = 0.0
    @ScaledMetric(relativeTo: .largeTitle) private var size: CGFloat = 31
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Text(text)
            .font(.system(size: isRoomy ? size * 1.4 : size, weight: .black).width(.expanded))
            .tracking(-0.6)
            .lineLimit(2)
            .minimumScaleFactor(0.6)
            .textRenderer(RiseRenderer(progress: progress, isFlat: reduceMotion))
            .onAppear {
                withAnimation(.linear(duration: reduceMotion ? 0.3 : 0.75).delay(delay)) { progress = 1 }
            }
    }
}

private struct RiseRenderer: TextRenderer, Animatable {
    /// 0 nic není vidět, 1 všechna písmena stojí.
    var progress: Double
    /// Bez pohybu, celý nadpis se jen prolne.
    let isFlat: Bool

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    /// Do stran nic: vystředěné řádky by systém o okraj posunul a nadpis by uhnul doprava.
    var displayPadding: EdgeInsets { EdgeInsets(top: 24, leading: 0, bottom: 40, trailing: 0) }

    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        let glyphs = layout.flatMap { line in line.flatMap { run in Array(run) } }
        for (index, glyph) in glyphs.enumerated() {
            var letter = context
            if isFlat {
                letter.opacity = progress
            } else {
                let start = Double(index) / Double(max(1, glyphs.count)) * 0.55
                let share = (progress - start) / 0.45
                guard share > 0 else { continue }
                let rest = 1 - Ease.outBack(share), box = glyph.typographicBounds.rect
                letter.opacity = min(1, share * 3)
                letter.translateBy(x: box.midX, y: box.maxY)
                letter.rotate(by: .degrees(rest * 24))
                letter.translateBy(x: -box.midX, y: -box.maxY + rest * 34)
            }
            letter.draw(glyph)
        }
    }
}

/// Text pod nadpisem. V nové scéně počká, až se začne psát nadpis, v té samé se jen prolne do dalšího.
private struct FollowingText: View {
    let text: String
    let isTicking: Bool
    let delay: Double
    let isRoomy: Bool

    @State private var isIn = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .top) {
            BalancedLines {
                Text(text)
                    .font(.system(isRoomy ? .title3 : .body, weight: .medium))
                    .opacity(0.86)
                    .lineSpacing(2)
                    .contentTransition(isTicking ? .numericText() : .identity)
            }
            .id(isTicking ? "" : text)
            .transition(.asymmetric(
                insertion: (reduceMotion ? AnyTransition.opacity : AnyTransition(.blurReplace)).animation(.easeOut(duration: 0.35).delay(0.12)),
                removal: .opacity.animation(.easeOut(duration: 0.14))
            ))
        }
        .animation(.easeOut(duration: 0.3), value: text)
        .opacity(isIn ? 1 : 0)
        .blur(radius: isIn || reduceMotion ? 0 : 6)
        .onAppear { withAnimation(.easeOut(duration: 0.4).delay(delay)) { isIn = true } }
    }
}

/// Zúží text tak, aby řádky vyšly zhruba stejně dlouhé a na posledním nezbylo jedno slovo. Řádků nepřidá.
private struct BalancedLines: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let text = subviews.first else { return .zero }
        let full = text.sizeThatFits(proposal)
        var low = full.width / 2, high = full.width
        while high - low > 3 {
            let middle = (low + high) / 2
            if text.sizeThatFits(ProposedViewSize(width: middle, height: nil)).height > full.height + 1 {
                low = middle
            } else {
                high = middle
            }
        }
        return CGSize(width: high.rounded(.up), height: full.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        // S přesnou výškou by zaokrouhlení poslední řádek uřízlo.
        subviews.first?.place(
            at: CGPoint(x: bounds.midX, y: bounds.minY), anchor: .top, proposal: ProposedViewSize(width: bounds.width + 0.5, height: nil)
        )
    }
}

// MARK: - Tlačítka

struct OnboardingControls: View {
    let play: OnboardingPlay
    /// Barvy aplikace, do nich vede poslední tlačítko.
    let home: OnboardingWorld
    let onAct: () -> Void
    let onAside: () -> Void
    /// Tlačítko, ze kterého se má rozlít barva další scény.
    let onPlaced: (CGRect) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 4) {
            ZStack {
                switch play.action {
                // Počká, až z tlačítka zmizí nápis, jinak se přes sebe na okamžik přepíšou.
                case .show: hint.transition(.asymmetric(insertion: swap.animation(spring.delay(0.14)), removal: swap))
                case nil: EmptyView()
                // Nafoukne se z něj vlna stejné barvy, samo jen zmizí.
                default: primary.transition(.asymmetric(insertion: swap, removal: .opacity.animation(.easeOut(duration: 0.16))))
                }
            }
            .frame(maxWidth: .infinity)
            .frame(minHeight: 62)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(OnboardingView.space)) } action: { onPlaced($0) }

            ZStack {
                if play.aside != nil {
                    Button(play.asideTitle, action: onAside)
                        .font(.system(.callout, weight: .semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .foregroundStyle(play.step.world.ink)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                        .buttonStyle(SkrblaPressStyle())
                        .transition(.opacity)
                }
            }
            // Místo pro druhou možnost je pořád, ať tlačítko neposkakuje.
            .frame(minHeight: 44)
        }
        .animation(spring, value: play.action)
        .animation(.easeOut(duration: 0.2), value: play.aside)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }

    private var swap: AnyTransition { .scaling(from: 0.7) }

    private var spring: Animation {
        reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.42, dampingFraction: 0.74)
    }

    /// Nápověda, co udělat prstem. Kdo nechce nebo nemůže, tomu to ťuknutí předvede.
    private var hint: some View {
        let ink = play.step.world.ink
        return Button(action: onAct) {
            HStack(spacing: 10) {
                Image(systemName: play.hint.symbol)
                    .symbolEffect(.bounce.up, options: .repeat(.periodic(delay: 1.4)), isActive: !reduceMotion)
                Text(play.hint.text)
                    .contentTransition(.opacity)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .font(.system(.body, weight: .bold))
            .foregroundStyle(ink)
            .padding(.horizontal, 24)
            .padding(.vertical, 14)
            .frame(minHeight: 54)
            .background(ink.opacity(0.13), in: Capsule())
            .overlay { Capsule().strokeBorder(ink.opacity(0.22), lineWidth: 1.5) }
            .contentShape(Capsule())
        }
        .buttonStyle(SkrblaPressStyle())
        .accessibilityHint("Předvede to za tebe")
    }

    /// Kapka barvy další scény.
    private var primary: some View {
        let next = play.step.next?.world ?? home
        return Button(action: onAct) {
            HStack(spacing: 9) {
                if play.action == .granted {
                    Image(systemName: "checkmark")
                        .transition(.scaling(from: 0.2))
                }
                Text(play.actionTitle)
                    .contentTransition(play.action == .saveBudget ? .numericText() : .opacity)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .font(.system(.title3, weight: .bold))
            .foregroundStyle(next.ink)
            .padding(.horizontal, 24)
            .frame(maxWidth: .infinity, minHeight: 62)
            .background(next.base, in: Capsule())
            .overlay {
                // Lesk kapky.
                Capsule().strokeBorder(
                    LinearGradient(colors: [.white.opacity(0.5), .white.opacity(0.06)], startPoint: .top, endPoint: .bottom), lineWidth: 1.5
                )
            }
            .shadow(color: SkrblaTheme.ink.opacity(0.25), radius: 14, y: 8)
            .contentShape(Capsule())
            .animation(.snappy(duration: 0.2), value: play.actionTitle)
        }
        .buttonStyle(SkrblaPressStyle())
        .disabled(play.asking != nil || play.action == .granted)
    }
}
