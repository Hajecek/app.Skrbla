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

/// Po puštění záře nezhasne: zšedne, popluje dolů a zhruba v půlce obrazovky se
/// rozplyne. Kreslí se dvakrát, pod chatem i v jeho pozadí, aby při prolnutí
/// nezmizela a přitom nikdy nepřekryla obsah.
struct AssistantHaze: View {
    let height: CGFloat

    @Environment(\.colorScheme) private var colorScheme
    @State private var isSpread = false

    var body: some View {
        Wave(progress: isSpread ? 1 : 0, height: height, colorScheme: colorScheme)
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
            let tint = (isDark ? Color(hex: 0xFFF1D8) : Color(hex: 0xF2C66B))
                .mix(with: isDark ? Color(hex: 0xC9CFD2) : Color(hex: 0x7F8B91), by: min(1, progress * 4))
            let strength = 0.44 * (1 - pow(progress, 1.8))
            let crest = 0.02 + 0.4 * progress

            RadialGradient(
                stops: [
                    .init(color: tint.opacity(strength * (1 - 0.7 * progress)), location: 0),
                    .init(color: tint.opacity(strength), location: crest),
                    .init(color: tint.opacity(strength * 0.4), location: crest + (1 - crest) * 0.45),
                    .init(color: tint.opacity(strength * 0.1), location: crest + (1 - crest) * 0.75),
                    .init(color: tint.opacity(0), location: 1)
                ],
                center: .top,
                startRadius: 0,
                endRadius: 240 + (height * 1.05 - 240) * progress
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
