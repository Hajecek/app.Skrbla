//
//  Dialogue.swift
//  Skrbla
//
//  Kdo zrovna mluví: pořadí vět, délka bublin a ticho mezi hádkami.
//

import Foundation

struct Dialogue {
    private struct Spoken {
        let id: Int
        let line: WelcomeLine
        var age = 0.0
        let isLast: Bool

        /// Předchozí věta zůstane vidět, dokud na ni druhý odpovídá.
        var life: Double { line.duration * (isLast ? 1.25 : 1.9) }
    }

    private var script: [WelcomeLine] = []
    private var spoken: [Spoken] = []
    private var holdsLast = false
    private var pause = 0.0
    /// Jak rychle přijde odpověď, 1 je v klidu.
    private var pace = 1.0
    /// Za jak dlouho smí začít další hádka.
    private var rest = 0.0
    private var nextID = 0

    /// Nikdo nemluví a chvíle klidu už uběhla.
    var isIdle: Bool { rest <= 0 && script.isEmpty && spoken.isEmpty }

    /// Začne nový rozhovor, ten starý se utne.
    mutating func say(_ lines: [WelcomeLine], holdsLast: Bool = false, together: Bool = false, pace: Double = 1) {
        spoken = []
        self.pace = pace
        self.holdsLast = holdsLast
        pause = 0
        rest = 2.2
        script = together ? [] : lines
        if together { lines.forEach { append($0, isLast: true) } }
    }

    /// Výkřik do hry, druhého nepřeruší.
    mutating func shout(_ line: WelcomeLine) {
        script = []
        holdsLast = false
        append(line, isLast: true)
    }

    mutating func hush(for rest: Double = 1) {
        script = []
        holdsLast = false
        self.rest = rest
    }

    private mutating func append(_ line: WelcomeLine, isLast: Bool) {
        spoken.removeAll { $0.line.side == line.side }
        spoken.append(Spoken(id: nextID, line: line, isLast: isLast))
        nextID += 1
    }

    /// Posune řeč o `dt` a vrátí viditelné bubliny, poslední je nejnovější.
    mutating func step(_ dt: Double, isCalm: Bool) -> [WelcomeFrame.Bubble] {
        rest -= dt
        pause -= dt
        if pause <= 0, !script.isEmpty {
            let line = script.removeFirst()
            append(line, isLast: script.isEmpty)
            pause = line.duration * pace
        }
        for index in spoken.indices { spoken[index].age += dt }
        spoken.removeAll { !(holdsLast && $0.isLast) && $0.age > $0.life }
        if !spoken.isEmpty || !script.isEmpty { rest = max(rest, 1.5) }
        let newest = spoken.last
        return spoken.map { item in
            let leaving = holdsLast && item.isLast ? 1 : min(1, (item.life - item.age) / 0.18)
            return WelcomeFrame.Bubble(
                id: item.id, line: item.line,
                scale: isCalm ? 1 : Ease.outBack(item.age / 0.28), opacity: min(1, item.age / 0.12) * leaving,
                // Vedle sebe se dvě bubliny nevejdou, starší uhne nahoru.
                lift: newest.map { $0.id == item.id ? 0 : 52 * (isCalm ? 1 : Ease.outCubic($0.age / 0.22)) } ?? 0
            )
        }
    }
}
