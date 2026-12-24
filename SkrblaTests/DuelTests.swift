//
//  DuelTests.swift
//  SkrblaTests
//
//  Pravidla souboje, let střel přes hranici dob a rozhovory.
//

import CoreGraphics
import Testing
@testable import Skrbla

struct DuelTests {
    typealias Side = TugOfWar.Side

    @Test(arguments: [Side.knight, .future])
    func movesAlternateFairly(first: Side) {
        let moves = Duel(first: first).moves
        #expect(moves.first == .volley(first))
        for side in [Side.knight, .future] {
            #expect(moves.filter { $0 == .volley(side) }.count == 1)
            #expect(moves.filter { $0 == .strike(side) }.count == 1)
        }
    }

    /// Každý tah přijde na řadu právě jednou a na konci už nikdo.
    @Test func turnsFollowEachOther() {
        var duel = Duel(first: .knight)
        var seen: [Int] = []
        while !duel.isOver, duel.time < 60 {
            if let turn = duel.turn, seen.last != turn.index {
                #expect(duel.time >= Duel.opening && turn.time < 0.1)
                seen.append(turn.index)
            }
            duel.step(1.0 / 60)
        }
        #expect(seen == Array(duel.moves.indices))
        #expect(duel.turn == nil)
    }

    /// Co si oba dají sami, na vyřazení nesmí stačit ani jednomu.
    @Test func scriptedDamageIsNotDeadly() {
        let total = Duel.Damage.sneaky + Duel.Damage.strike + 2 * Duel.Damage.clash
        #expect(total < 0.8)
    }

    @Test func knockoutIsAnnouncedOnce() {
        var duel = Duel(first: .future)
        var knockouts = 0, taps = 0
        while duel.health.knight > 0, taps < 100 {
            if duel.hit(.knight, Duel.Damage.help) { knockouts += 1 }
            taps += 1
        }
        #expect(knockouts == 1 && taps == 15)
        let again = duel.hit(.knight, 1)
        #expect(!again)
        #expect(duel.health.future == 1)
    }

    // MARK: - Střely

    private func events(_ range: inout ShotRange, seconds: Double) -> [ShotRange.Event] {
        (0..<Int(seconds * 60)).flatMap { _ in range.step(1.0 / 60, seam: 100) }
    }

    @Test func shotChangesEraAtSeam() throws {
        var range = ShotRange()
        range.fire(.light, from: .zero, to: CGPoint(x: 200, y: 40), arch: 30, flight: 1, delay: 0.2, target: .future, damage: 0.1)
        var kinds: [String] = []
        for event in events(&range, seconds: 2) {
            switch event {
            case .launched(let shot):
                kinds.append("launched")
                #expect(shot.era(100) == .knight)
            case .crossed(let shot):
                kinds.append("crossed")
                #expect(shot.era(100) == .future)
            case .landed(let shot):
                kinds.append("landed")
                #expect(shot.target == .future && shot.damage == 0.1)
            }
        }
        #expect(kinds == ["launched", "crossed", "landed"])
        #expect(range.shots.isEmpty)
    }

    @Test func ceaseFireKeepsTheSky() {
        var range = ShotRange()
        range.fire(.light, from: .zero, to: CGPoint(x: 200, y: 0), flight: 1, target: .future)
        range.fire(.heavy, from: .zero, to: CGPoint(x: 200, y: 0), flight: 1, isFar: true)
        range.ceaseFire()
        #expect(range.shots.map(\.isFar) == [true])
    }

    // MARK: - Řeč

    @Test func answerPushesOlderBubbleUp() {
        var dialogue = Dialogue()
        dialogue.say([.knight("Remíza?"), .future("Remíza.")])
        var most = 0
        for _ in 0..<600 {
            let bubbles = dialogue.step(1.0 / 60, isCalm: false)
            most = max(most, bubbles.count)
            #expect(bubbles.last?.lift ?? 0 == 0)
        }
        #expect(most == 2)
        #expect(dialogue.isIdle)
    }

    /// Každý má vždycky nejvýš jednu bublinu.
    @Test func shoutReplacesOwnBubble() {
        var dialogue = Dialogue()
        dialogue.say([.knight("Za krále!")], holdsLast: true)
        _ = dialogue.step(0.1, isCalm: false)
        dialogue.shout(.future("Boost!"))
        dialogue.shout(.knight("Do boje!"))
        let bubbles = dialogue.step(0.1, isCalm: false)
        #expect(bubbles.map(\.line.text) == ["Boost!", "Do boje!"])
    }

    /// Bubliny jsou krátké, delší text by zakryl půlku scény.
    @Test func linesStayShort() {
        let pairs = WelcomeLine.talks + WelcomeLine.meetings + WelcomeLine.challenges + WelcomeLine.enough + WelcomeLine.draws
            + WelcomeLine.clashes + WelcomeLine.refusals + WelcomeLine.victories.knight + WelcomeLine.victories.future
        let calls = [
            WelcomeLine.volleys, WelcomeLine.guards, WelcomeLine.ouches, WelcomeLine.strikes, WelcomeLine.booms, WelcomeLine.pokes
        ].flatMap { $0.knight + $0.future }
        for text in pairs.flatMap({ $0 }).map(\.text) + calls { #expect(text.count <= 27, "\(text)") }
    }
}
