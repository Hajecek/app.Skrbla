//
//  LockScene.swift
//  Skrbla
//
//  Zámek: zlodějíčci se plíží k agentovi, dokud uživatel podržením štítu nezamkne.
//

import SwiftUI

enum LockSpots {
    static let shield = CGPoint(x: 180, y: 338)

    struct Thief {
        /// Kam se odváží a odkud přijde. Stejným směrem pak uteče.
        let near: CGPoint
        let away: CGPoint
        let size: CGFloat
        let hue: Double
        let tilt: Double

        /// Místo na jeho cestě, tak daleko od `near`.
        func spot(_ distance: CGFloat) -> CGPoint {
            let way = CGSize(width: away.x - near.x, height: away.y - near.y), length = max(1, hypot(way.width, way.height))
            return CGPoint(x: near.x + way.width / length * distance, y: near.y + way.height / length * distance)
        }
    }

    /// Kam doběhne po zamčení. Tak daleko, že není vidět ani na iPadu na šířku.
    static let escape: CGFloat = 1100

    static let thieves = [
        Thief(near: CGPoint(x: 24, y: 300), away: CGPoint(x: -190, y: 380), size: 134, hue: 120, tilt: 24),
        Thief(near: CGPoint(x: 336, y: 292), away: CGPoint(x: 560, y: 400), size: 124, hue: -115, tilt: -22),
        Thief(near: CGPoint(x: 326, y: 58), away: CGPoint(x: 540, y: -90), size: 100, hue: 60, tilt: -30)
    ]
}

struct LockScene: View {
    let play: OnboardingPlay

    var body: some View {
        ZStack {
            ForEach(Array(LockSpots.thieves.enumerated()), id: \.offset) { index, thief in
                CreepingThief(thief: thief, order: index, isHolding: play.isHolding, isLocked: play.isLocked)
            }
            ShieldButton(isHolding: play.isHolding, isLocked: play.isLocked)
                .contentShape(Circle())
                .onLongPressGesture(minimumDuration: 60, maximumDistance: 80) {} onPressingChanged: { play.hold($0) }
                .entrance(1)
                .position(LockSpots.shield)
        }
        .sensoryFeedback(.impact(weight: .light), trigger: play.isHolding) { _, isHolding in isHolding }
        .sensoryFeedback(.success, trigger: play.isLocked) { _, isLocked in isLocked }
    }
}

private struct CreepingThief: View {
    let thief: LockSpots.Thief
    let order: Int
    let isHolding: Bool
    let isLocked: Bool

    @State private var isNear = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let isScared = isHolding || isLocked
        TimelineView(.animation(paused: reduceMotion)) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate + Double(order) * 1.3
            let motion = reduceMotion ? 0.0 : isScared ? 0.35 : 1.0
            // Krok vpřed a zase kousek zpátky.
            let step = sin(time * 1.1) * 9 * motion
            let toCenter = CGSize(width: 180 - thief.near.x, height: 170 - thief.near.y)
            let length = max(1, hypot(toCenter.width, toCenter.height))
            ThiefMascot(
                size: thief.size, hue: .degrees(thief.hue),
                look: CGSize(width: toCenter.width / length * 22, height: toCenter.height / length * 22), isCaught: isScared
            )
            .rotationEffect(.degrees(thief.tilt + sin(time * 2.3) * 3 * motion + (isScared && !reduceMotion ? sin(time * 42) * 2.5 : 0)))
            .offset(x: toCenter.width / length * step, y: toCenter.height / length * step)
        }
        .frame(width: thief.size, height: thief.size)
        // Na širokém displeji by bylo vidět, jak čeká na svou chvíli.
        .opacity(isNear && !(reduceMotion && isLocked) ? 1 : 0)
        .animation(.easeOut(duration: 0.15), value: isNear)
        .position(spot)
        .animation(
            isLocked ? .easeIn(duration: 1.1).delay(Double(order) * 0.05) : isHolding ? .easeOut(duration: OnboardingPlay.holdTime) : .spring(response: 0.7, dampingFraction: 0.8),
            value: [isLocked, isHolding, isNear]
        )
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task {
            // Nejdřív stojí agent, pak se teprve odváží.
            try? await Task.sleep(for: .seconds(0.75 + Double(order) * 0.22))
            isNear = true
        }
    }

    private var spot: CGPoint {
        if reduceMotion { return thief.near }
        if isLocked { return thief.spot(LockSpots.escape) }
        if !isNear { return thief.away }
        // Při držení štítu couvá.
        return isHolding ? thief.spot(52) : thief.near
    }
}

/// Štít, který se podržením zamkne.
private struct ShieldButton: View {
    let isHolding: Bool
    let isLocked: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Circle()
                .fill(.white.opacity(0.16))
            Circle()
                .stroke(.white.opacity(0.3), lineWidth: 9)
            Circle()
                .trim(from: 0, to: isHolding || isLocked ? 1 : 0)
                .stroke(SkrblaTheme.lime, style: StrokeStyle(lineWidth: 9, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(isLocked ? nil : isHolding ? .linear(duration: OnboardingPlay.holdTime) : .easeOut(duration: 0.25), value: isHolding)
            ShieldShape()
                .fill(isLocked ? SkrblaTheme.lime : .white)
                .overlay { ShieldShape().stroke(Color(hex: 0x1E1931), style: StrokeStyle(lineWidth: 5, lineJoin: .round)) }
                .overlay {
                    Image(systemName: isLocked ? "lock.fill" : "lock.open.fill")
                        .font(.system(size: 34, weight: .bold))
                        .foregroundStyle(Color(hex: 0x1E1931))
                        .contentTransition(.symbolEffect(.replace.downUp))
                        .offset(y: -3)
                }
                .frame(width: 88, height: 100)
                .scaleEffect(isHolding ? 0.88 : 1)
                .keyframeAnimator(initialValue: 1.0, trigger: isLocked) { view, scale in
                    view.scaleEffect(scale)
                } keyframes: { _ in
                    CubicKeyframe(isLocked && !reduceMotion ? 1.28 : 1, duration: 0.14)
                    SpringKeyframe(1, duration: 0.6, spring: .bouncy)
                }
        }
        .frame(width: 152, height: 152)
        .animation(.spring(response: 0.3, dampingFraction: 0.6), value: isHolding)
        .animation(.spring(response: 0.4, dampingFraction: 0.6), value: isLocked)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(isLocked ? "Zamčeno" : "Štít")
    }
}
