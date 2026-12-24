//
//  TugOfWarTests.swift
//  SkrblaTests
//

import Testing
@testable import Skrbla

struct TugOfWarTests {
    /// Vrátí vítěze a čas, kdy vyhrál.
    private func play(_ game: inout TugOfWar, seconds: Double, frame: Double = 1.0 / 60) -> (winner: TugOfWar.Side, time: Double)? {
        for index in 0..<Int(seconds / frame) {
            if let winner = game.step(frame) { return (winner, Double(index) * frame) }
        }
        return nil
    }

    @Test(arguments: [0.0, 3, 17, 240])
    func isDrawWithoutHelp(start: Double) {
        var game = TugOfWar(start: start)
        #expect(play(&game, seconds: 300) == nil)
        #expect(abs(game.position) < 0.8)
    }

    @Test(arguments: [(-1.0, TugOfWar.Side.knight), (1.0, .future)])
    func fingerDecides(pull: Double, winner: TugOfWar.Side) throws {
        var game = TugOfWar(start: 5)
        game.pull = pull
        let result = try #require(play(&game, seconds: 10))
        #expect(result.winner == winner)
        // Není to hned, ale ani se nečeká.
        #expect((0.4...3).contains(result.time))
    }

    @Test(arguments: [TugOfWar.Side.knight, .future])
    func cheeringWins(side: TugOfWar.Side) {
        var game = TugOfWar()
        var winner: TugOfWar.Side?
        for _ in 0..<12 where winner == nil {
            game.cheer(side)
            winner = play(&game, seconds: 0.25)?.winner
        }
        #expect(winner == side)
    }

    /// Jedno ťuknutí s mincí jen pohne.
    @Test func singleCheerIsNotEnough() {
        var game = TugOfWar()
        game.cheer(.future)
        #expect(play(&game, seconds: 5) == nil)
    }

    @Test func longFrameIsHarmless() {
        var game = TugOfWar()
        #expect(game.step(600) == nil)
        #expect(abs(game.position) < 0.5)
    }

    @Test func pullIsLimited() {
        var game = TugOfWar()
        game.pull = 40
        #expect(game.pull == 1)
        game.pull = -40
        #expect(game.pull == -1)
    }
}
