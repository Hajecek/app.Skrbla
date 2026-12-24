//
//  WelcomeDirectorTests.swift
//  SkrblaTests
//
//  Úvod po startu: díra sežere maskota, na přihlášení ho vyprskne a odletí. Pak se bojuje a přetahuje.
//

import SwiftUI
import Testing
@testable import Skrbla

@MainActor
struct WelcomeDirectorTests {
    private let director = WelcomeDirector()
    private let begin = Date(timeIntervalSinceReferenceDate: 1000)
    private let size = CGSize(width: 402, height: 874)

    init() {
        director.size = size
        director.top = 62
        director.targetFloor = 590
        _ = director.frame(at: begin)
    }

    /// Přehraje úsek po šedesátinách a každý snímek předá dál.
    private func play(from start: Double, to end: Double, _ watch: (Double, WelcomeFrame) -> Void) {
        for tick in Int(start * 60) + 1...Int(end * 60) {
            let time = Double(tick) / 60
            watch(time, director.frame(at: begin.addingTimeInterval(time)))
        }
    }

    @Test func firstFrameMatchesLaunchScreen() throws {
        let frame = director.frame(at: begin.addingTimeInterval(0.1))
        let mascot = try #require(frame.original)
        #expect(mascot.center == CGPoint(x: size.width / 2, y: size.height / 2))
        #expect(mascot.size == LaunchView.mascotSize)
        #expect(mascot.pose == CostumePose())
        #expect(!frame.hasWorlds && frame.hole == nil)
    }

    @Test func holeEatsMascotAndSpitsOutBoth() throws {
        var readyAt: [Double] = [], now = 0.0
        director.onReady = { readyAt.append(now) }
        director.start(afterLaunch: true)

        var wasPulled = false, hadTunnel = false, last = WelcomeFrame()
        var inTunnel = 0
        play(from: 0, to: 10) { time, frame in
            now = time
            wasPulled = wasPulled || frame.pull != nil
            hadTunnel = hadTunnel || (frame.tunnel != nil && !frame.hasWorlds)
            if frame.tunnel != nil { inTunnel += 1 }
            // Panel smí vyjet, až když je za ním přihlašovací obrazovka.
            if frame.hasWorlds { #expect(frame.original == nil) }
            last = frame
        }
        #expect(wasPulled && hadTunnel)
        let ready = try #require(readyAt.first)
        #expect(readyAt.count == 1)
        #expect(ready > 5.4 && ready < 6)
        // Tunelem se letí aspoň tři sekundy.
        #expect(inTunnel > 180)
        // Oba stojí na svých stranách, mince mezi nimi a díra odletěla.
        let knight = try #require(last.knight), future = try #require(last.future)
        #expect(knight.center.x < size.width / 2 && future.center.x > size.width / 2)
        #expect(!knight.isFlying && !future.isFlying)
        #expect(last.hole == nil && last.tunnel == nil && last.coin != nil)
    }

    @Test func tapSkipsToLogin() {
        var isReady = false
        director.onReady = { isReady = true }
        director.start(afterLaunch: true)
        play(from: 0, to: 0.8) { _, _ in }
        director.endDrag(at: CGPoint(x: 200, y: 700))
        #expect(!isReady)
        play(from: 0.8, to: 1.2) { _, frame in #expect(frame.original == nil) }
        #expect(isReady)
    }

    @Test func afterLogoutThereIsNoHunt() {
        var isReady = false
        director.onReady = { isReady = true }
        director.start(afterLaunch: false)
        play(from: 0, to: 0.35) { _, frame in
            #expect(frame.original == nil && frame.hole == nil && frame.hasWorlds)
        }
        #expect(isReady)
    }

    @Test func reducedMotionShowsFinishedScene() {
        var isReady = false
        director.onReady = { isReady = true }
        director.isCalm = true
        director.start(afterLaunch: true)
        #expect(isReady)
        let frame = director.frame(at: begin.addingTimeInterval(0.1))
        #expect(frame.hasWorlds && frame.knight != nil && frame.future != nil)
        #expect(frame.hole == nil && frame.tunnel == nil && frame.punch == 0)
    }

    /// Zásek uprostřed úvodu nesmí nic přeskočit.
    @Test func stallOnlyDelaysTheHunt() {
        director.start(afterLaunch: true)
        play(from: 0, to: 0.5) { _, _ in }
        let frame = director.frame(at: begin.addingTimeInterval(3.5))
        #expect(frame.original != nil && frame.tunnel == nil)
    }

    // MARK: - Souboj

    /// Bez pomoci se bojuje do remízy, pak se oba chytí mince a po chvíli bojují znovu.
    @Test func fightAndTugTakeTurns() {
        director.start(afterLaunch: false)
        var story: [String] = [], hadShots = false
        play(from: 0, to: 45) { _, frame in
            let part = frame.tension != nil ? "tug" : (frame.bars?.shown ?? 0) > 0.9 ? "duel" : nil
            if let part, story.last != part { story.append(part) }
            hadShots = hadShots || frame.shots.contains { $0.target != nil }
            if let bars = frame.bars { #expect(bars.health.knight > 0 && bars.health.future > 0) }
        }
        #expect(hadShots)
        #expect(Array(story.prefix(3)) == ["duel", "tug", "duel"])
    }

    @Test(arguments: [(CGFloat(80), TugOfWar.Side.knight), (320, .future)])
    func tappingWinsTheFight(x: CGFloat, winner: TugOfWar.Side) throws {
        director.start(afterLaunch: false)
        play(from: 0, to: 6) { _, _ in }
        var end = WelcomeFrame()
        for tap in 0..<16 {
            director.endDrag(at: CGPoint(x: x, y: 500))
            play(from: 6 + Double(tap) * 0.15, to: 6.15 + Double(tap) * 0.15) { _, frame in end = frame }
        }
        play(from: 8.4, to: 9.6) { _, frame in end = frame }
        #expect(end[winner]?.pose.feeling == .happy)
        // Vítězův svět zabral skoro celou obrazovku.
        #expect(winner == .knight ? end.seam > size.width * 0.8 : end.seam < size.width * 0.2)
        // Díra si pro poraženého přijede a zase zmizí.
        var hadHole = false
        play(from: 9.6, to: 14) { _, frame in
            hadHole = hadHole || frame.hole != nil
            end = frame
        }
        #expect(hadHole && end.hole == nil && end.tension != nil)
        #expect(end.knight != nil && end.future != nil)
    }

    /// Při psaní hesla se nebojuje, oba si zakryjí oči.
    @Test func passwordStopsTheFight() {
        director.start(afterLaunch: false)
        play(from: 0, to: 7) { _, _ in }
        director.isCovered = true
        play(from: 7, to: 8.5) { time, frame in
            #expect(!frame.shots.contains { $0.target != nil })
            guard time > 8.2 else { return }
            #expect(frame.knight?.pose.isCovered == true && frame.future?.pose.isCovered == true)
            #expect(frame.tension != nil)
        }
        // A nezačne se ani později.
        play(from: 8.5, to: 30) { _, frame in #expect(frame.bars == nil || frame.bars!.shown < 0.5) }
    }

    /// Při čekání na server se vrátí díra a po odpovědi zase zmizí.
    @Test func holeWaitsWithYou() {
        director.start(afterLaunch: false)
        play(from: 0, to: 7) { _, _ in }
        director.isBusy = true
        play(from: 7, to: 8.5) { time, frame in if time > 8 { #expect(frame.hole != nil) } }
        director.isBusy = false
        play(from: 8.5, to: 10) { time, frame in if time > 9.5 { #expect(frame.hole == nil) } }
    }
}
