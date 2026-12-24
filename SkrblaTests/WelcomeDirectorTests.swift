//
//  WelcomeDirectorTests.swift
//  SkrblaTests
//
//  Úvod po startu: díra sežere maskota, na přihlášení ho vyprskne a panel vyjede právě jednou.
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
        play(from: 0, to: 6.5) { time, frame in
            now = time
            wasPulled = wasPulled || frame.pull != nil
            hadTunnel = hadTunnel || (frame.tunnel != nil && !frame.hasWorlds)
            // Panel smí vyjet, až když je za ním přihlašovací obrazovka.
            if frame.hasWorlds { #expect(frame.original == nil) }
            last = frame
        }
        #expect(wasPulled && hadTunnel)
        let ready = try #require(readyAt.first)
        #expect(readyAt.count == 1)
        #expect(ready > 3 && ready < 3.6)
        // Oba stojí na svých stranách a díra s tunelem zmizely.
        let knight = try #require(last.knight), future = try #require(last.future)
        #expect(knight.center.x < size.width / 2 && future.center.x > size.width / 2)
        #expect(!knight.isFlying && !future.isFlying)
        #expect(last.hole == nil && last.tunnel == nil)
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
        play(from: 0, to: 0.4) { _, frame in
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
}
