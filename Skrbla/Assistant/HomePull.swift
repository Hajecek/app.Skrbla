//
//  HomePull.swift
//  Skrbla
//
//  Stažení domovské obrazovky dolů: shora se rozsvítí záře s nápovědou
//  a po puštění za prahem se otevře asistent.
//

import SwiftUI

/// Vlastní objekt, aby se při tažení nepřekresloval celý HomeView.
@Observable
final class HomePull {
    /// Od jakého stažení se po puštění otevře asistent.
    static let threshold: CGFloat = 110

    var distance: CGFloat = 0
    /// Asistent se otevírá a záři už kreslí `AssistantHaze`.
    var isHandedOver = false

    var isArmed: Bool { distance >= Self.threshold }
}

/// Posune obsah o zlomek stažení. Hlavička a zůstatek se tak hýbou pomaleji než karty.
private struct PullShift: ViewModifier {
    let pull: HomePull
    let ratio: CGFloat

    func body(content: Content) -> some View {
        content.offset(y: pull.distance * ratio)
    }
}

extension View {
    func pullShift(_ pull: HomePull, ratio: CGFloat) -> some View {
        modifier(PullShift(pull: pull, ratio: ratio))
    }
}

/// Teplá záře od horního okraje, roste se stažením.
struct PullGlow: View {
    let pull: HomePull

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        TopGlow(radius: pull.distance * 1.3, strength: 0.44, colorScheme: colorScheme)
            .opacity(pull.isHandedOver ? 0 : min(1, pull.distance / 50))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

private struct TopGlow: View {
    let radius: CGFloat
    let strength: CGFloat
    let colorScheme: ColorScheme

    var body: some View {
        let tint = colorScheme == .dark ? Color(hex: 0xFFF1D8) : Color(hex: 0xF2C66B)

        RadialGradient(
            stops: [
                .init(color: tint.opacity(strength), location: 0),
                .init(color: tint.opacity(strength * 0.77), location: 0.28),
                .init(color: tint.opacity(strength * 0.36), location: 0.62),
                .init(color: tint.opacity(0), location: 1)
            ],
            center: .top,
            startRadius: 0,
            endRadius: max(radius, 1)
        )
    }
}

/// Po puštění záře nezhasne: zšedne a jako vlna se přelije přes otevírající se
/// chat až ke spodnímu okraji, kde teprve zmizí.
struct AssistantHaze: View {
    @Environment(\.colorScheme) private var colorScheme
    @State private var isSpread = false

    var body: some View {
        GeometryReader { proxy in
            Wave(progress: isSpread ? 1 : 0, height: proxy.size.height, colorScheme: colorScheme)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear {
            withAnimation(.linear(duration: 1.1)) { isSpread = true }
        }
    }

    private struct Wave: View, Animatable {
        var progress: CGFloat
        let height: CGFloat
        let colorScheme: ColorScheme

        var animatableData: CGFloat {
            get { progress }
            set { progress = newValue }
        }

        var body: some View {
            let isDark = colorScheme == .dark
            // Začíná barvou a silou záře ze stažení, aby přechod nebyl vidět.
            let start = min(1, progress * 4)
            let tint = (isDark ? Color(hex: 0xFFF1D8) : Color(hex: 0xF2C66B))
                .mix(with: isDark ? Color(hex: 0xC9CFD2) : Color(hex: 0x7F8B91), by: start)
            // Sílu drží, dokud čelo vlny není dole.
            let fade = 1 - max(0, (progress - 0.8) / 0.2)
            let strength = (0.44 + 0.2 * start) * fade
            // Za hřebenem se obrazovka zase čistí.
            let crest = 0.02 + 0.6 * progress
            let trail = max(0, 1 - 1.5 * progress)
            let slope = trail + (1 - trail) * 0.3

            RadialGradient(
                stops: [
                    .init(color: tint.opacity(strength * trail), location: 0),
                    .init(color: tint.opacity(strength * slope), location: crest * 0.55),
                    .init(color: tint.opacity(strength * (slope + (1 - slope) * 0.75)), location: crest * 0.82),
                    .init(color: tint.opacity(strength), location: crest),
                    .init(color: tint.opacity(strength * 0.4), location: crest + (1 - crest) * 0.5),
                    .init(color: tint.opacity(0), location: 1)
                ],
                center: .top,
                startRadius: 0,
                endRadius: 240 + (height * 2.2 - 240) * pow(progress, 1.1)
            )
        }
    }
}

struct PullHint: View {
    let pull: HomePull

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Text("Přejeď prstem a zeptej se Skrbly")
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(colorScheme == .dark ? Color(hex: 0xFFFBEF) : SkrblaTheme.ink)
            .padding(.top, 10)
            .opacity(min(1, max(0, (pull.distance - 38) / 46)))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .sensoryFeedback(.impact(weight: .medium), trigger: pull.isArmed) { _, armed in armed }
    }
}
