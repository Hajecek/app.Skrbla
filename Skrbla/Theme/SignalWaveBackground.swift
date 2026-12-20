//
//  SignalWaveBackground.swift
//  Skrbla
//

import SwiftUI

/// Animované pozadí dashboardu: světelné vlny přes celou šířku od horního okraje k řadě akcí, tečou nahodile různými směry a mizí do barvy pozadí.
struct SignalWaveBackground: View {
    /// Krytí vln vůči barvě pozadí, nižší hodnoty nechají vyniknout obsah.
    var waveOpacity: Double = 0.6
    var isPaused = false
    /// Vlny přes celou výšku, jinak se vytratí u řady akcí. Horní část je v obou případech stejná.
    var fillsScreen = false

    @Environment(\.colorScheme) private var scheme
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Společný začátek, aby pohyb při přechodu mezi obrazovkami navazoval.
    /// Náhodný posun zajistí při každém spuštění jiný průběh.
    private static let start = Date().addingTimeInterval(-.random(in: 0...500))

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: isPaused || reduceMotion || scenePhase == .background)) { timeline in
            let time = reduceMotion ? 0 : timeline.date.timeIntervalSince(Self.start)
            Rectangle()
                .fill(palette.base)
                .colorEffect(
                    ShaderLibrary.signalWaves(
                        .boundingRect,
                        .float(time),
                        .float(waveOpacity),
                        .float(scheme == .dark ? 0.05 : 0.03),
                        .float(fillsScreen ? 1 : 0),
                        .color(palette.base),
                        .color(palette.rim),
                        .color(palette.second),
                        .color(palette.middle),
                        .color(palette.fourth),
                        .color(palette.core)
                    )
                )
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var palette: Palette { scheme == .dark ? .dark : .light }

    private struct Palette {
        let base, rim, second, middle, fourth, core: Color

        static let dark = Palette(
            base: SkrblaTheme.background(.dark),
            rim: Color(hex: 0x4434B0),
            second: Color(hex: 0x5D82E4),
            middle: Color(hex: 0x8FD8C6),
            fourth: Color(hex: 0x5E9C34),
            core: Color(hex: 0x447E24)
        )

        /// Stejné odstíny zesvětlené tak, aby na nich zůstal čitelný tmavý text.
        static let light = Palette(
            base: SkrblaTheme.background(.light),
            rim: Color(hex: 0xC3BDF3),
            second: Color(hex: 0xB0C5F8),
            middle: Color(hex: 0xC4F0E5),
            fourth: Color(hex: 0xBDE39B),
            core: Color(hex: 0xA5D67F)
        )
    }
}

#Preview("Tmavé") {
    SignalWaveBackground().preferredColorScheme(.dark)
}

#Preview("Světlé") {
    SignalWaveBackground().preferredColorScheme(.light)
}
