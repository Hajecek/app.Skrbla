//
//  Duel.swift
//  Skrbla
//
//  Souboj o minci. Jen pravidla: kdo je kdy na řadě a kolik mu zbývá sil. Bez pomoci
//  skončí remízou, s pomocí jeden druhého porazí.
//

import Foundation

struct Duel {
    typealias Side = TugOfWar.Side

    enum Move: Equatable {
        /// Salva, kterou druhý vykryje, až na poslední střelu.
        case volley(Side)
        /// Jedna velká rána: katapult nebo raketa.
        case strike(Side)
        /// Zkřížené čepele uprostřed.
        case clash

        var length: Double {
            switch self {
            case .volley: 2.5
            case .strike: 2.3
            case .clash: 2.8
            }
        }
    }

    struct Turn {
        let index: Int
        let move: Move
        /// Čas od začátku tahu.
        let time: Double
    }

    /// Kolik co ubere.
    enum Damage {
        static let sneaky = 0.14, strike = 0.22, clash = 0.07
        /// Střela za ťuknutí.
        static let help = 0.07
    }

    /// Než se poprvé vystřelí, vyskočí nápis a oba tasí.
    static let opening = 1.15

    let moves: [Move]
    private(set) var time = 0.0
    private(set) var health = Sides(knight: 1.0, future: 1.0)

    init(first: Side) {
        moves = [.volley(first), .volley(first.other), .clash, .strike(first), .strike(first.other), .clash]
    }

    /// Kdo je zrovna na řadě. Na začátku a po posledním tahu nikdo.
    var turn: Turn? {
        var left = time - Self.opening
        guard left >= 0 else { return nil }
        for (index, move) in moves.enumerated() {
            if left < move.length { return Turn(index: index, move: move, time: left) }
            left -= move.length
        }
        return nil
    }

    var isOver: Bool { time >= Self.opening + moves.reduce(0) { $0 + $1.length } }

    mutating func step(_ dt: Double) { time += dt }

    /// Vrátí true, když tím zasažený přišel o poslední síly.
    mutating func hit(_ side: Side, _ damage: Double) -> Bool {
        guard health[side] > 0 else { return false }
        health[side] = max(0, health[side] - damage)
        // Zbytek po odčítání desetinných čísel už síla není.
        if health[side] < 0.001 { health[side] = 0 }
        return health[side] == 0
    }
}
