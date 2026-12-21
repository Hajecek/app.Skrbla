//
//  RippleWaveBackground.swift
//  Skrbla
//

import SwiftUI

/// Pozadí přidání: příbuzné vlnám z domovské obrazovky, ale v teplých barvách a s oblouky z pravého horního rohu.
/// Obrazovka přidání je vždy tmavá, proto má jen jednu paletu.
struct RippleWaveBackground: View {
    var waveOpacity: Double = 0.72

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Náhodný začátek, aby vzorec vypadal při každém spuštění jinak.
    private static let start = Date().addingTimeInterval(-.random(in: 0...500))

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion || scenePhase == .background)) { timeline in
            let time = reduceMotion ? 0 : timeline.date.timeIntervalSince(Self.start)
            Rectangle()
                .fill(.black)
                .colorEffect(
                    ShaderLibrary.rippleWaves(
                        .boundingRect,
                        .float(time),
                        .float(waveOpacity),
                        .float(0.05),
                        .color(.black),
                        .color(Color(hex: 0x4A1F86)),
                        .color(Color(hex: 0xA23AA8)),
                        .color(Color(hex: 0xE8587E)),
                        .color(Color(hex: 0xF08C4A)),
                        .color(Color(hex: 0xE9B44A))
                    )
                )
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

#Preview {
    RippleWaveBackground()
}
