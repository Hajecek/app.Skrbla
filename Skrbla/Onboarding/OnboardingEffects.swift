//
//  OnboardingEffects.swift
//  Skrbla
//
//  Efekty přes celou obrazovku: rázová vlna v pozadí a záře kolem displeje. Kreslí je grafický čip,
//  výpočty jsou v Onboarding.metal.
//

import SwiftUI

/// Pozadí se rozvlní od místa, kde na scéně něco bouchlo.
struct ThumpWave: ViewModifier {
    let thump: OnboardingPlay.Thump
    let stage: StageFrame

    /// Kde v úvodu leží roh pozadí, to sahá i pod výřez displeje.
    @State private var screen = CGRect.zero
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let length = 1.05

    func body(content: Content) -> some View {
        let spot = stage.point(thump.spot.x, thump.spot.y)
        let center = CGPoint(x: spot.x - screen.minX, y: spot.y - screen.minY), reach = hypot(screen.width, screen.height) * 0.8
        content
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(OnboardingView.space)) } action: { screen = $0 }
            .keyframeAnimator(initialValue: 1.0, trigger: thump.count) { view, share in
                view.layerEffect(
                    ShaderLibrary.onboardingShock(.boundingRect, .float2(center), .float(share), .float(reach)),
                    maxSampleOffset: CGSize(width: 32, height: 32), isEnabled: share < 1 && !reduceMotion
                )
            } keyframes: { _ in
                MoveKeyframe(0)
                LinearKeyframe(1, duration: Self.length)
            }
    }
}

/// Barevná záře po obvodu displeje, dokud Skrbla AI bdí. Když přemýšlí, rozhoří se.
struct AssistantGlow: View {
    /// 0 nic, 1 naplno.
    let strength: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 40, paused: reduceMotion || strength == 0)) { timeline in
            let time = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3_600)
            Rectangle()
                .modifier(Glow(strength: strength, time: time))
        }
        .animation(.easeInOut(duration: 0.6), value: strength)
        .allowsHitTesting(false)
    }

    private struct Glow: ViewModifier, Animatable {
        var strength: Double
        let time: Double

        var animatableData: Double {
            get { strength }
            set { strength = newValue }
        }

        func body(content: Content) -> some View {
            content.colorEffect(ShaderLibrary.onboardingGlow(
                .boundingRect, .float(time), .float(strength),
                .color(SkrblaTheme.lime), .color(Color(hex: 0xFFB486)), .color(Color(hex: 0xF078C8)), .color(Color(hex: 0x7C8CFF))
            ))
        }
    }
}
