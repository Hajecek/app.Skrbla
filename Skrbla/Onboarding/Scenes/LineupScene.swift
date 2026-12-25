//
//  LineupScene.swift
//  Skrbla
//
//  Přehled výdajů jako policejní rekognice: kategorie stojí v řadě a jsou tak vysoké, kolik utratily.
//  Prst na někoho ukáže, ten se začne vymlouvat a nejdražší se přizná.
//

import SwiftUI

enum LineupSpots {
    static let floor: CGFloat = 396
    static let width: CGFloat = 60
    static let headSize: CGFloat = 78

    static func x(_ index: Int) -> CGFloat { 44 + CGFloat(index) * 68 }

    /// Jak vysoko na stěně je částka. Podle stejných čar měří i pozadí.
    static func y(_ amount: Double) -> CGFloat {
        let most = Double(OnboardingStory.suspects.map(\.amount).max() ?? 1)
        return floor - 24 - 118 * amount / most
    }

    /// Koho má prst nad sebou.
    static func suspect(at point: CGPoint) -> ExpenseCategory? {
        guard point.y > 170 else { return nil }
        let suspects = OnboardingStory.suspects
        let index = Int(((point.x - x(0)) / (x(1) - x(0))).rounded())
        return suspects.indices.contains(index) ? suspects[index].category : nil
    }

    static func head(of category: ExpenseCategory) -> CGPoint {
        let suspects = OnboardingStory.suspects
        guard let index = suspects.firstIndex(where: { $0.category == category }) else { return CGPoint(x: 180, y: 240) }
        return CGPoint(x: x(index), y: y(Double(suspects[index].amount)) - headSize * 0.18)
    }
}

struct LineupScene: View {
    let play: OnboardingPlay

    @State private var flash = 0.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            ForEach(Array(OnboardingStory.suspects.enumerated()), id: \.element.id) { index, suspect in
                let isGuilty = play.isSolved && suspect.category == OnboardingStory.culprit
                SuspectView(suspect: suspect, order: index, isAimed: play.aimed == suspect.category, feeling: feeling(suspect.category))
                    .position(x: LineupSpots.x(index), y: LineupSpots.floor)
                    .zIndex(isGuilty ? 1 : 0)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(suspect.category.rawValue), \(OnboardingStory.money(suspect.amount))")
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { play.accuse(suspect.category) }
            }
            if play.isSolved {
                Stamp()
                    .position(x: LineupSpots.head(of: OnboardingStory.culprit).x, y: 338)
                    .transition(.scaling(from: 2.4))
                    .zIndex(2)
            }
            if let speaking = play.speaking {
                let head = LineupSpots.head(of: speaking), width: CGFloat = 164, x = min(272, max(88, head.x))
                HostBubble(text: speaking.alibi, tail: 0.5 + (head.x - x) / width, width: width, size: 15)
                    .id(speaking)
                    .position(x: x, y: head.y - 70)
                    .transition(.scaling(from: 0.3, anchor: UnitPoint(x: x / StageFrame.size.width, y: (head.y - 36) / StageFrame.size.height)))
                    .zIndex(3)
            }
        }
        .frame(width: StageFrame.size.width, height: StageFrame.size.height)
        // Blesk policejního fotografa. Je přes celý displej, uvnitř jeviště by posunul všechno ostatní.
        .overlay {
            Color.white
                .frame(width: 1200, height: 1200)
                .opacity(flash)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .named(OnboardingStage.space))
                .onChanged { play.aim(at: LineupSpots.suspect(at: $0.location)) }
                .onEnded { drag in
                    if let suspect = LineupSpots.suspect(at: drag.location) { play.accuse(suspect) } else { play.aim(at: nil) }
                }
        )
        .animation(.spring(response: 0.32, dampingFraction: 0.6), value: play.aimed)
        .animation(.spring(response: 0.36, dampingFraction: 0.62), value: play.speaking)
        .animation(.spring(response: 0.34, dampingFraction: 0.58), value: play.isSolved)
        .onChange(of: play.isSolved) { _, isSolved in
            guard isSolved, !reduceMotion else { return }
            flash = 0.75
            withAnimation(.easeOut(duration: 0.45)) { flash = 0 }
        }
        .sensoryFeedback(.selection, trigger: play.aimed) { _, aimed in aimed != nil }
        .sensoryFeedback(.impact(weight: .light), trigger: play.speaking)
        .sensoryFeedback(.success, trigger: play.isSolved) { _, isSolved in isSolved }
    }

    private func feeling(_ category: ExpenseCategory) -> Feeling {
        if play.isSolved { return category == OnboardingStory.culprit ? .straining : .happy }
        return play.aimed == category || play.speaking == category ? .shocked : .calm
    }
}

/// Kužel světla, který z detektiva míří na toho, na koho se ukazuje. Kreslí se za maskotem.
struct LineupLight: View {
    let play: OnboardingPlay
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var target: ExpenseCategory? {
        play.aimed ?? play.speaking ?? (play.isSolved ? OnboardingStory.culprit : nil)
    }

    var body: some View {
        LampBeam(x: target.map { LineupSpots.head(of: $0).x } ?? 180)
            .fill(LinearGradient(colors: [.white.opacity(0.75), .white.opacity(0.28)], startPoint: UnitPoint(x: 0.5, y: 0.2), endPoint: .bottom))
            .opacity(target == nil ? 0 : 1)
            .animation(reduceMotion ? nil : .spring(response: 0.4, dampingFraction: 0.78), value: target)
            .frame(width: StageFrame.size.width, height: StageFrame.size.height)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

private struct LampBeam: Shape {
    var x: CGFloat

    var animatableData: CGFloat {
        get { x }
        set { x = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let lamp = CGPoint(x: 180, y: 86), half = LineupSpots.headSize * 0.62
        return Path { path in
            path.move(to: CGPoint(x: lamp.x - 14, y: lamp.y))
            path.addLine(to: CGPoint(x: lamp.x + 14, y: lamp.y))
            path.addLine(to: CGPoint(x: x + half, y: LineupSpots.floor))
            path.addQuadCurve(to: CGPoint(x: x - half, y: LineupSpots.floor), control: CGPoint(x: x, y: LineupSpots.floor + 20))
            path.closeSubpath()
        }
    }
}

/// Podezřelý. Tělo je sloupec grafu, na hlavě je vidět, že nemá čisté svědomí.
private struct SuspectView: View {
    let suspect: OnboardingStory.Suspect
    let order: Int
    let isAimed: Bool
    let feeling: Feeling

    @State private var isUp = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var height: CGFloat { LineupSpots.floor - LineupSpots.y(Double(suspect.amount)) }

    var body: some View {
        ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                UnevenRoundedRectangle(topLeadingRadius: 20, bottomLeadingRadius: 5, bottomTrailingRadius: 5, topTrailingRadius: 20, style: .continuous)
                    .fill(suspect.category.color)
                    .stroke(SkrblaTheme.ink, lineWidth: 3.5)
                    .overlay(alignment: .bottom) {
                        Text(OnboardingStory.money(suspect.amount).replacing("\u{00A0}Kč", with: ""))
                            .font(.system(size: 15, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                            .minimumScaleFactor(0.7)
                            .padding(.bottom, 6)
                    }
                    .frame(width: LineupSpots.width, height: isUp ? height : 6)
            }
            head
                .offset(y: -(isUp ? height : 6) + LineupSpots.headSize * 0.32)
                .scaleEffect(isUp ? 1 : 0.4, anchor: .bottom)
                .opacity(isUp ? 1 : 0)
        }
        .frame(width: LineupSpots.headSize, height: 260, alignment: .bottom)
        .scaleEffect(x: isAimed ? 1.07 : 1, y: isAimed ? 0.93 : 1, anchor: .bottom)
        .overlay(alignment: .bottom) {
            Text(suspect.category.rawValue)
                .font(.system(size: 12.5, weight: .bold))
                .foregroundStyle(SkrblaTheme.ink)
                .fixedSize()
                .offset(y: 21)
                .opacity(isUp ? 1 : 0)
        }
        // Stojí nohama na podlaze.
        .offset(y: -130)
        .onAppear {
            withAnimation(
                reduceMotion ? .easeOut(duration: 0.3) : .spring(response: 0.62, dampingFraction: 0.62).delay(0.42 + Double(order) * 0.09)
            ) { isUp = true }
        }
    }

    private var head: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate + Double(order) * 1.9
            PlainMascot(size: LineupSpots.headSize, hue: suspect.category.plush, pose: CostumePose(
                // Oči těkají ze strany na stranu.
                feeling: feeling, look: CGPoint(x: reduceMotion ? 0 : (sin(time * 0.9) > 0 ? 0.7 : -0.7), y: -0.35),
                isBlinking: !reduceMotion && feeling == .calm && time.truncatingRemainder(dividingBy: 3.9) > 3.76
            ))
            .rotationEffect(.degrees(reduceMotion ? 0 : sin(time * 1.6) * 2.6))
        }
        .frame(width: LineupSpots.headSize, height: LineupSpots.headSize)
    }
}

/// Razítko na případu.
private struct Stamp: View {
    var body: some View {
        Text("Dopaden")
            .font(.system(size: 22, weight: .black).width(.expanded))
            .foregroundStyle(Color(hex: 0xC4213D))
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(.white, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 9, style: .continuous).inset(by: 3).strokeBorder(Color(hex: 0xC4213D), lineWidth: 3) }
            .fixedSize()
            .rotationEffect(.degrees(-9))
            .inkShadow(0.2)
            .accessibilityHidden(true)
    }
}

private extension ExpenseCategory {
    /// O kolik se plyš přebarví, aby se hlava hodila k barvě kategorie.
    var plush: Angle {
        switch self {
        case .food: .degrees(-128)
        case .shopping: .degrees(128)
        case .subscriptions: .degrees(104)
        case .entertainment: .degrees(-166)
        case .transport: .degrees(74)
        case .housing, .health, .other: .zero
        }
    }
}
