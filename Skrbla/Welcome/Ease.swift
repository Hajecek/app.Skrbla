//
//  Ease.swift
//  Skrbla
//
//  Křivky pohybu pro uvítací scénu.
//

import CoreGraphics
import Foundation

/// Vstup mimo 0 až 1 se ořízne, takže se dá psát rovnou (čas - začátek) / délka.
enum Ease {
    private static func clip(_ value: Double) -> Double { max(0, min(1, value)) }

    static func inOut(_ value: Double) -> Double {
        let x = clip(value)
        return x * x * (3 - 2 * x)
    }

    static func inCubic(_ value: Double) -> Double { pow(clip(value), 3) }
    static func outCubic(_ value: Double) -> Double { 1 - pow(1 - clip(value), 3) }

    /// Mírně přeletí cíl a vrátí se.
    static func outBack(_ value: Double) -> Double {
        let rest = clip(value) - 1
        return 1 + 2.7 * pow(rest, 3) + 1.7 * pow(rest, 2)
    }

    /// Nahoru a zase dolů.
    static func pulse(_ value: Double) -> Double { sin(clip(value) * .pi) }

    /// Zmáčknutí, které se dopruží.
    static func wobble(_ time: Double, _ depth: Double) -> CGSize {
        guard time >= 0, time < 1.5 else { return CGSize(width: 1, height: 1) }
        let amount = depth * exp(-6 * time) * cos(19 * time)
        return CGSize(width: 1 + amount, height: 1 - amount)
    }
}
