//
//  HelloScene.swift
//  Skrbla
//
//  Maskot spadne na scénu a představí se. Očima jde za prstem a je lechtivý.
//

import SwiftUI

struct HelloScene: View {
    let play: OnboardingPlay

    /// Pozdraví, až se vzpamatuje z pádu.
    @State private var hasGreeted = false

    var body: some View {
        ZStack {
            CoinBurst(kind: .expense, trigger: play.tickles)
                .position(x: 180, y: 200)
            if let line {
                HostBubble(text: line, tail: 0.3)
                    .rotationEffect(.degrees(4))
                    .position(x: 238, y: 62)
                    .id(line)
                    .transition(.scaling(from: 0.3, anchor: UnitPoint(x: 0.6, y: 0.24)))
            }
        }
        .animation(.spring(response: 0.36, dampingFraction: 0.6), value: line)
        .sensoryFeedback(.impact(weight: .light), trigger: play.tickles)
        .task(id: play.hasBegun) {
            guard play.hasBegun else { return }
            try? await Task.sleep(for: .seconds(1.1))
            if !Task.isCancelled { hasGreeted = true }
        }
    }

    private var line: String? {
        if play.isTickled { return play.tickleLine }
        return hasGreeted ? "Ahoj, já jsem Skrbla!" : nil
    }
}
