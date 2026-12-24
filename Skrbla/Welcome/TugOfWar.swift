//
//  TugOfWar.swift
//  Skrbla
//
//  Přetahovaná o minci. Jen počítá: bez pomoci je to nerozhodně, s pomocí jeden vyhraje.
//

import Foundation

struct TugOfWar {
    enum Side: Equatable {
        case knight, future

        var other: Side { self == .knight ? .future : .knight }
        /// Rytíř tahá doleva, budoucnost doprava.
        var direction: Double { self == .knight ? -1 : 1 }
    }

    /// Kde je mince: -1 vyhrál rytíř, 1 budoucnost.
    private(set) var position = 0.0
    private(set) var velocity = 0.0
    /// Kam táhne prst, -1 až 1.
    var pull = 0.0 {
        didSet { pull = max(-1, min(1, pull)) }
    }

    /// Povzbuzení z ťuknutí, časem vyprchá.
    private var boost = 0.0
    private var clock: Double

    /// `start` posune střídání sil, ať není každé kolo stejné.
    init(start: Double = 0) { clock = start }

    mutating func cheer(_ side: Side) {
        boost = max(-1.6, min(1.6, boost + side.direction * 0.45))
    }

    /// Posune hru o `elapsed` a vrátí vítěze, jakmile se mince dostane na kraj.
    mutating func step(_ elapsed: Double) -> Side? {
        var left = min(elapsed, 0.1)
        while left > 0 {
            let dt = min(left, 1.0 / 120)
            left -= dt
            clock += dt
            boost *= exp(-dt / 1.2)
            // Síly se samy přelévají ze strany na stranu, ale na výhru to nestačí.
            let sway = 0.30 * sin(clock * 1.1) + 0.14 * sin(clock * 2.7 + 1) + 0.10 * sin(clock * 6.5)
            let goal = sway + boost + pull * 1.5
            velocity += (5.5 * (goal - position) - 4 * velocity) * dt
            position += velocity * dt
            if abs(position) >= 1 {
                position = position < 0 ? -1 : 1
                return position < 0 ? .knight : .future
            }
        }
        return nil
    }
}
