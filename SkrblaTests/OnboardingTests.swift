//
//  OnboardingTests.swift
//  SkrblaTests
//

import CoreGraphics
import Foundation
import SwiftUI
import Testing
@testable import Skrbla

@MainActor
struct OnboardingTests {
    /// Oprávnění bez systémových oken. Pamatuje si, na co se úvod ptal.
    private final class Desk {
        var states: [OnboardingPermission: PermissionState]
        var answer: PermissionAnswer
        var asked: [OnboardingPermission] = []

        init(_ state: PermissionState = .unknown, answer: PermissionAnswer = .granted) {
            states = Dictionary(uniqueKeysWithValues: OnboardingPermission.allCases.map { ($0, state) })
            self.answer = answer
        }

        var desk: PermissionDesk {
            PermissionDesk(state: { self.states[$0] ?? .unavailable }, ask: { permission in
                self.asked.append(permission)
                return self.answer
            }, method: { .faceID })
        }
    }

    private func play(_ desk: Desk, isGuest: Bool = false, isReplay: Bool = false) async -> OnboardingPlay {
        let play = OnboardingPlay(isGuest: isGuest, isReplay: isReplay, desk: desk.desk, pause: { _ in })
        play.begin()
        await play.refreshPermissions()
        return play
    }

    /// Počká, až doběhne všechno, co ukázka postupně spustila.
    private func settle(_ play: OnboardingPlay) async {
        var last: Task<Void, Never>?
        while let task = play.running, task != last {
            await task.value
            last = task
        }
    }

    /// Ťukne na tlačítko dole, až když je scéna dávno na místě.
    private func tap(_ play: OnboardingPlay) { play.act(now: .distantFuture) }

    /// Projde scénu jen tlačítkem dole, jako VoiceOver.
    private func finishScene(_ play: OnboardingPlay) async {
        while play.action == .show {
            tap(play)
            await settle(play)
        }
        if case .ask(let permission) = play.action { await play.ask(permission) } else { tap(play) }
    }

    private func walk(_ play: OnboardingPlay, to step: OnboardingPlay.Step) async {
        while play.step != step { await finishScene(play) }
    }

    // MARK: - Průchod

    @Test func buttonAloneWalksThroughEverything() async {
        let desk = Desk()
        let play = await play(desk)
        var seen = [play.step]
        while play.step != .finale {
            await finishScene(play)
            seen.append(play.step)
        }
        #expect(seen == OnboardingPlay.Step.allCases)
        #expect(play.earned == OnboardingPlay.Step.rewarded.count)
        // Každé oprávnění přijde právě jednou a u své funkce.
        #expect(desk.asked == [.camera, .notifications, .voice, .faceID])
        #expect(play.action == .finish && !play.isFinished)
        tap(play)
        #expect(play.isFinished)
    }

    @Test func refusingEverythingStillLeadsToTheEnd() async {
        let desk = Desk(answer: .denied)
        let play = await play(desk)
        await walk(play, to: .finale)
        #expect(desk.asked.count == 4)
        #expect(play.states[.camera] == .denied)
    }

    @Test func guestIsNotAskedForCamera() async {
        let desk = Desk()
        let play = await play(desk, isGuest: true)
        await walk(play, to: .finale)
        #expect(desk.asked == [.notifications, .voice, .faceID])
    }

    @Test func replayAsksForNothingDecided() async {
        let desk = Desk(.granted)
        desk.states[.faceID] = .unknown
        let play = await play(desk, isReplay: true)
        await walk(play, to: .finale)
        #expect(desk.asked.isEmpty)
    }

    @Test func backReturnsToFinishedScene() async {
        let play = await play(Desk())
        await walk(play, to: .receipt)
        play.back()
        #expect(play.step == .expense && play.isPlayed && play.action == .next)
        #expect(play.move.isForward == false && play.move.from == .receipt)
    }

    @Test func secondTapOfADoubleTapStaysInTheOldScene() async {
        let play = await play(Desk())
        await walk(play, to: .budget)
        // Rozpočet, který ještě ani nebyl vidět, se nesmí uložit.
        play.act(now: play.move.at.addingTimeInterval(0.3))
        #expect(play.step == .budget && play.savedBudget == nil)
        play.act(now: play.move.at.addingTimeInterval(1))
        #expect(play.step == .finale && play.savedBudget == play.budget)
        play.act(now: play.move.at.addingTimeInterval(0.3))
        #expect(!play.isFinished)
    }

    @Test(arguments: [OnboardingPlay.Step.receipt, .split, .lineup, .assistant, .lock])
    func leavingInTheMiddleOfTheShowStopsIt(_ step: OnboardingPlay.Step) async {
        let play = await play(Desk())
        await walk(play, to: step)
        tap(play)
        #expect(play.isShowing)
        play.back()
        let thump = play.thump
        await settle(play)
        // Na předchozí scéně už nic nebouchne a mince za nedohranou ukázku nepřiletí.
        #expect(!play.isShowing && play.thump == thump && !play.played.contains(step))
        tap(play)
        #expect(play.step == step && play.action == .show)
        // Účtenka se čte znovu odshora.
        #expect(play.beam == play.read && play.beam == (play.isScanned ? 1 : 0))
    }

    // MARK: - Oprávnění

    @Test func explanationHasOnlyTheWayToTheSystemQuestion() async {
        let play = await play(Desk())
        await walk(play, to: .receipt)
        tap(play)
        await settle(play)
        #expect(play.action == .ask(.camera))
        #expect(play.aside == nil && !play.canSkip)
    }

    @Test func deniedBeforeOffersSettingsAndGoesOn() async {
        let desk = Desk(.denied)
        let play = await play(desk)
        await walk(play, to: .receipt)
        tap(play)
        await settle(play)
        #expect(play.action == .next && play.aside == .openSettings)
        tap(play)
        #expect(play.step == .split && desk.asked.isEmpty)
    }

    @Test(arguments: [PermissionAnswer.dismissed, .failed])
    func closedFaceQuestionIsNotADeadEnd(_ answer: PermissionAnswer) async {
        let desk = Desk()
        let play = await play(desk)
        await walk(play, to: .lock)
        desk.answer = answer
        await finishScene(play)
        // Nic se nepovolilo, jít dál se ale dá i bez druhého pokusu.
        #expect(play.step == .lock && play.states[.faceID] == .unknown)
        #expect(play.hasTrouble == (answer == .failed))
        #expect(play.action == .next && play.aside == .retry(.faceID) && play.canSkip)
        desk.answer = .granted
        await play.ask(.faceID)
        #expect(play.step == .budget && !play.hasTrouble && play.states[.faceID] == .granted)
        // Systém o Face ID předem nic neprozradí, odpověď se ale nesmí zapomenout.
        await play.refreshPermissions()
        #expect(play.states[.faceID] == .granted)
    }

    // MARK: - Ukázky

    @Test func netCatchesOnlyWhatIsUnderIt() async {
        let play = await play(Desk()), start = Date(timeIntervalSince1970: 1_000)
        await walk(play, to: .payday)
        // První máchnutí peníze vyplaší, samo nic nechytí.
        play.swing(at: CGPoint(x: 5, y: 425), now: start)
        #expect(play.chase == .flying && play.caught.isEmpty)
        for index in OnboardingStory.runaways.indices {
            let time = PaydayFlight.departure(index) + 0.4
            play.swing(at: PaydayFlight.spot(index, at: time), now: start.addingTimeInterval(time))
            #expect(play.caught[index] != nil)
        }
        #expect(play.chase == .over && play.net == nil)
        #expect(Set(play.caught.values.map(\.order)) == Set(OnboardingStory.runaways.indices))
        await settle(play)
        #expect(play.isPlayed && play.earned == 0)
    }

    @Test func moneyFliesIntoNetHeldStill() async {
        let play = await play(Desk()), start = Date(timeIntervalSince1970: 1_000)
        await walk(play, to: .payday)
        let time = PaydayFlight.departure(4) + 0.5
        play.swing(at: PaydayFlight.spot(4, at: time), now: start)
        #expect(play.chase == .flying && play.caught.isEmpty)
        play.sweep(now: start.addingTimeInterval(time))
        #expect(play.caught[4] != nil)
        // Bez síťky se nechytá.
        let count = play.caught.count
        play.lowerNet()
        for tick in 0..<240 { play.sweep(now: start.addingTimeInterval(time + Double(tick) / 60)) }
        #expect(play.caught.count == count)
    }

    /// Maskot nesmí truchlit nad skoro plnou síťkou ani jásat nad prázdnou.
    @Test func haulMatchesTheCatch() async {
        let hauls = (0...8).map { OnboardingPlay.Haul(caught: $0, of: 8) }
        #expect(hauls == [.nothing, .few, .few, .few, .few, .most, .most, .most, .everything])

        let play = await play(Desk())
        await walk(play, to: .payday)
        tap(play)
        await settle(play)
        #expect(play.chase == .over && play.haul == .nothing && play.paydayLine == "Zbyl nám jen mol.")

        // Napodruhé je zase co chytat.
        #expect(play.action == .next && play.aside == .chaseAgain)
        play.chaseAgain()
        #expect(play.action == .show && play.aside == nil && play.title.hasPrefix("Výplata"))
        #expect(notesInSight(play) == OnboardingStory.runaways.count)
        tap(play)
        await settle(play)
        #expect(play.action == .next)
    }

    @Test func leavingTheChaseBringsTheMoneyBack() async {
        let play = await play(Desk())
        await walk(play, to: .payday)
        tap(play)
        #expect(play.chase == .flying && play.action == nil)
        play.back()
        await settle(play)
        #expect(play.step == .hello && play.chase == .waiting && !play.played.contains(.payday))
        tap(play)
        #expect(play.action == .show)
        #expect(notesInSight(play) == OnboardingStory.runaways.count)
    }

    /// Kolik bankovek čeká na jevišti.
    private func notesInSight(_ play: OnboardingPlay) -> Int {
        let time = Date().addingTimeInterval(60).timeIntervalSince(play.chaseStart)
        return PaydayFlight.lanes.indices.count { PaydayFlight.opacity($0, at: time) == 1 && PaydayFlight.spot($0, at: time) == PaydayFlight.lanes[$0].home }
    }

    @Test func everyNoteCanBeCaught() {
        #expect(PaydayFlight.lanes.count == OnboardingStory.runaways.count)
        let stage = CGRect(origin: .zero, size: StageFrame.size).insetBy(dx: 10, dy: 10)
        for index in PaydayFlight.lanes.indices {
            for isStill in [false, true] {
                let ticks = (0..<Int(PaydayFlight.length * 60)).filter { tick in
                    let time = Double(tick) / 60, spot = PaydayFlight.spot(index, at: time, isStill: isStill)
                    return time > PaydayFlight.departure(index) && stage.contains(spot) && PaydayFlight.isInReach(index, of: spot, at: time, isStill: isStill)
                }
                // Aspoň vteřinu po vzlétnutí je na jevišti a dá se chytit.
                #expect(ticks.count > 60, "bankovka \(index), bez pohybu \(isStill)")
            }
        }
    }

    @Test func onlyTheCulpritSolvesTheCase() async {
        let play = await play(Desk())
        await walk(play, to: .lineup)
        play.aim(at: .transport)
        play.accuse(.transport)
        await settle(play)
        #expect(play.speaking == .transport && play.aimed == nil && !play.isSolved && play.action == .show)
        play.accuse(OnboardingStory.culprit)
        await settle(play)
        #expect(play.isSolved && play.isPlayed && play.action == .next)
        // Vymlouvat se můžou dál, na výsledku to nic nemění.
        play.accuse(.shopping)
        #expect(play.speaking == .shopping && play.isSolved)
    }

    @Test func onlyFoodSavesThePizza() async {
        let play = await play(Desk())
        await walk(play, to: .expense)
        play.add()
        await settle(play)
        #expect(play.entry == .category && play.digits == 3)
        play.choose(.transport)
        await settle(play)
        #expect(play.entry == .category && !play.isPlayed)
        // Kategorie, která jen projela pod prstem, se neuloží.
        play.choose(.food)
        play.choose(.housing)
        await settle(play)
        #expect(play.entry == .category)
        play.choose(.food)
        await settle(play)
        #expect(play.entry == .saved && play.isPlayed)
    }

    @Test func receiptRemembersWhatWasRead() async {
        let play = await play(Desk())
        await walk(play, to: .receipt)
        play.scan(to: 0.6)
        play.scan(to: 0.2)
        #expect(play.beam == 0.2 && play.read == 0.6 && !play.isScanned)
        play.scan(to: 1.4)
        await settle(play)
        #expect(play.isScanned && play.read == 1 && play.isPlayed)
    }

    @Test func friendMustLandOnPizza() async {
        let play = await play(Desk())
        await walk(play, to: .split)
        play.carry(to: CGPoint(x: 330, y: 400))
        play.drop()
        #expect(play.friendAt == nil && !play.isShared)
        play.carry(to: CGPoint(x: 200, y: 230))
        play.drop()
        await settle(play)
        #expect(play.isShared && play.hasMessage && play.isPlayed)
    }

    @Test func shortPullLetsHimSleep() async {
        let play = await play(Desk())
        await walk(play, to: .assistant)
        play.pull(by: 60)
        #expect(play.pull > 0 && !play.isPullArmed)
        play.release()
        #expect(play.talk == .asleep && play.pull == 0)
        play.pull(by: 200)
        #expect(play.isPullArmed)
        play.release()
        await settle(play)
        #expect(play.talk == .awake && !play.isPlayed && play.action == .show)
    }

    @Test func assistantKeepsAnswering() async {
        let play = await play(Desk(.granted))
        await walk(play, to: .assistant)
        play.consult(OnboardingStory.questions[1])
        #expect(play.question == nil, "spící neodpovídá")
        tap(play)
        await settle(play)
        play.consult(OnboardingStory.questions[1])
        await settle(play)
        #expect(play.talk == .answered && play.question == OnboardingStory.questions[1] && play.isPlayed)
        play.consult(OnboardingStory.questions[2])
        #expect(play.talk == .asked && play.action == .next)
        await settle(play)
        #expect(play.talk == .answered && play.question == OnboardingStory.questions[2])
    }

    @Test func budgetIsSavedOnlyByButton() async {
        let play = await play(Desk())
        await walk(play, to: .budget)
        play.budget = 35_000
        #expect(play.savedBudget == nil && play.aside == .skipBudget)
        play.skipBudget()
        #expect(play.step == .finale && play.savedBudget == nil && !play.played.contains(.budget))
        play.back()
        tap(play)
        #expect(play.savedBudget == 35_000 && play.played.contains(.budget))
        // Kdo se vrátí a rozmyslí si to, tomu se nic neuloží.
        play.back()
        play.skipBudget()
        #expect(play.step == .finale && play.savedBudget == nil && !play.played.contains(.budget))
    }

    @Test func budgetFromTheServerIsNotReplacedByTheDefault() async {
        let play = await play(Desk())
        await walk(play, to: .lineup)
        #expect(play.budget == OnboardingStory.Budget.usual)
        // Na novém telefonu dorazí rozpočet ze serveru až uprostřed úvodu.
        play.learn(stored: 35_000)
        #expect(play.budget == 35_000)
        await walk(play, to: .budget)
        #expect(play.asideTitle == "Nechat, jak je")
        play.budget = 12_000
        // Kdo už pravítkem pohnul, tomu částka pod prstem neuteče.
        play.learn(stored: 40_000)
        #expect(play.budget == 12_000 && play.stored == 40_000)
    }

    @Test func storedBudgetIsReadSafely() {
        #expect([0, -5, 0.4, .nan].allSatisfy { OnboardingStory.Budget.whole($0) == nil })
        #expect(OnboardingStory.Budget.whole(34_500.9) == 34_500)
        // Nastavení vezme jakkoli dlouhé číslo, úvod na něm nesmí spadnout.
        #expect([1e30, .infinity].allSatisfy { OnboardingStory.Budget.whole($0) == 1_000_000_000 })
    }

    // MARK: - Příběh

    @Test func pizzaAddsUp() {
        #expect(OnboardingStory.receipt.reduce(0) { $0 + $1.price } == OnboardingStory.price)
        #expect(OnboardingStory.share * 2 == OnboardingStory.price)
    }

    @Test func culpritIsTheBiggestSpender() {
        let spent = OnboardingStory.month().reduce(0) { $0 + $1.amount }
        let flown = OnboardingStory.runaways.reduce(0) { $0 + $1.price }
        #expect(Int(spent) == flown + OnboardingStory.share)
        #expect(OnboardingStory.suspects.reduce(0) { $0 + $1.amount } == Int(spent))
        #expect(OnboardingStory.culprit == .food && OnboardingStory.guilt == 40)
        // Vtip o kafi sedí, jen když je kafe největší položka toho, kdo utratil nejvíc.
        let coffee = OnboardingStory.runaways[0]
        #expect(coffee.category == .food && coffee.price == OnboardingStory.runaways.map(\.price).max())
    }

    @Test func fingerFindsEverySuspect() {
        for suspect in OnboardingStory.suspects {
            let head = LineupSpots.head(of: suspect.category)
            #expect(LineupSpots.suspect(at: head) == suspect.category)
            #expect(LineupSpots.suspect(at: CGPoint(x: head.x + 20, y: LineupSpots.floor)) == suspect.category)
            #expect((LineupSpots.width / 2...StageFrame.size.width - LineupSpots.width / 2).contains(head.x))
        }
        #expect(LineupSpots.suspect(at: CGPoint(x: 180, y: 60)) == nil)
        #expect(LineupSpots.suspect(at: CGPoint(x: -60, y: 380)) == nil)
    }

    /// Obraz a prst musí mít podezřelé na stejném místě.
    @Test func suspectsStandWhereTheFingerPoints() async throws {
        let play = await play(Desk())
        await walk(play, to: .lineup)
        let image = try #require(ImageRenderer(content: LineupScene(play: play)).cgImage)
        let width = Int(StageFrame.size.width), height = Int(StageFrame.size.height)
        #expect(image.width == width && image.height == height)
        var ink = [UInt8](repeating: 0, count: width * height)
        try ink.withUnsafeMutableBytes { memory in
            let canvas = try #require(CGContext(
                data: memory.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue
            ))
            canvas.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        let feet = Int(LineupSpots.floor) - 3
        for index in OnboardingStory.suspects.indices {
            #expect(ink[feet * width + Int(LineupSpots.x(index))] > 200, "podezřelý \(index) nestojí na svém místě")
        }
    }

    @Test func assistantAnswersFromTheStory() {
        let answers = OnboardingStory.questions.map { OnboardingStory.answer(to: $0) }
        #expect(!answers.contains(AssistantEngine.fallback) && !answers.contains(AssistantEngine.howToAdd))
        #expect(answers[0].contains(OnboardingStory.money(1_750)) && answers[0].contains("\(OnboardingStory.guilt)\u{00A0}%"))
        #expect(answers[1].contains(OnboardingStory.money(15_631)))
        #expect(answers[2].contains("Posilovna") && answers[2].contains(OnboardingStory.money(175)))
    }

    // MARK: - Texty

    /// Všechno, co se dá v úvodu přečíst, když se jde jen tlačítkem.
    private func words(_ desk: Desk, isGuest: Bool) async -> [(title: String, text: String)] {
        let play = await play(desk, isGuest: isGuest)
        var found: [(String, String)] = []
        func note() { found.append((play.title, play.text(daily: 15_000, topic: nil))) }
        while play.step != .finale {
            note()
            while play.action == .show {
                tap(play)
                note()
                await settle(play)
                note()
            }
            if case .ask(let permission) = play.action { await play.ask(permission) } else { tap(play) }
        }
        note()
        return found + FinaleTopic.allCases.map { (play.title, play.text(daily: 0, topic: $0)) }
    }

    @Test(arguments: [PermissionState.unknown, .granted, .denied, .unavailable], [false, true])
    func wordsFitAndSoundLikeSkrbla(_ state: PermissionState, isGuest: Bool) async {
        for (title, text) in await words(Desk(state, answer: .denied), isGuest: isGuest) {
            let lines = title.components(separatedBy: "\n")
            #expect(lines.count == 2 && lines.allSatisfy { $0.count <= 18 }, "\(title)")
            #expect(text.count <= 135, "\(text.count): \(text)")
            #expect(!text.contains("—") && !text.contains("  ") && !text.contains("SAI"), "\(text)")
            #expect(text.last.map { ".!?…".contains($0) } == true, "\(text)")
        }
    }

    /// Oznámení vypnutá přepínačem v Nastavení Skrbly. Systém je sice povoluje, ale nic nepřijde.
    @Test(arguments: [false, true])
    func introPromisesNoPingsWhenTheyAreSwitchedOff(isGuest: Bool) async {
        let desk = Desk(.granted)
        desk.states[.notifications] = .unavailable
        let play = await play(desk, isGuest: isGuest)
        await walk(play, to: .split)
        while play.action == .show {
            tap(play)
            await settle(play)
        }
        let text = play.text(daily: 0, topic: nil)
        #expect(text.contains("vypnutá") && !text.contains("cinknu"), "\(text)")
        #expect(play.action == .next && play.aside == nil)
    }

    @Test func budgetPicturesFollowTheMoney() {
        typealias Budget = OnboardingStory.Budget
        #expect(Budget.comfort(Budget.range.lowerBound) == 0 && Budget.comfort(Budget.range.upperBound) == 1)
        #expect(Budget.comfort(8_000) < Budget.comfort(16_000))
        // Posun o pár tisíc kolem obvyklé částky musí být na sloupečku vidět.
        #expect(Budget.coins(Budget.usual - 5_000) < Budget.coins(Budget.usual))
        #expect(Budget.coins(Budget.usual) < Budget.coins(Budget.usual + 5_000))
        #expect(Budget.coins(Budget.range.lowerBound) == 2)
        #expect(Budget.coins(Budget.range.upperBound) == 13)
        // I s nejvyšším sloupečkem zůstane maskot na jevišti.
        #expect(BudgetSpots.floor - 13 * BudgetSpots.coin - 54 - 64 > 0)
    }

    // MARK: - Vlna

    @Test func floodGrowsOutOfTheButtonAndCoversEverything() {
        let screen = CGRect(x: 0, y: 0, width: 402, height: 874), button = CGRect(x: 24, y: 742, width: 354, height: 62)
        func flood(_ progress: Double) -> Path { FloodShape(progress: progress, source: button).path(in: screen) }
        #expect(flood(0).isEmpty)
        // Na začátku obkresluje tlačítko, na konci zakryje celý displej i s rohy.
        let start = flood(0.001).boundingRect
        #expect(abs(start.minX - button.minX) < 2 && abs(start.maxX - button.maxX) < 2 && abs(start.height - button.height) < 4)
        #expect(flood(1).boundingRect.contains(screen))
        let nearlyDone = flood(0.999)
        for corner in [CGPoint(x: 1, y: 1), CGPoint(x: 401, y: 1), CGPoint(x: 1, y: 873), CGPoint(x: 401, y: 873)] {
            #expect(nearlyDone.contains(corner))
        }
        // Obrys nemá zuby: směr sousedních úseček se nikde nezlomí.
        for progress in stride(from: 0.02, to: 1, by: 0.02) {
            var points: [CGPoint] = []
            flood(progress).forEach { element in
                switch element {
                case .move(let point), .line(let point): points.append(point)
                default: break
                }
            }
            for index in points.indices {
                let a = points[index], b = points[(index + 1) % points.count], c = points[(index + 2) % points.count]
                let bend = atan2((b.x - a.x) * (c.y - b.y) - (b.y - a.y) * (c.x - b.x), (b.x - a.x) * (c.x - b.x) + (b.y - a.y) * (c.y - b.y))
                #expect(abs(bend) < 0.3, "zlom při \(progress)")
            }
        }
    }

    // MARK: - Skok

    @Test(arguments: [HostLeap.Kind.spin, .fall])
    func leapStartsAndEndsWhereItShould(_ kind: HostLeap.Kind) {
        let from = HostSpot(x: 180, y: -300, size: 230), to = HostSpot(x: 90, y: 150, size: 140)
        let leap = HostLeap(kind: kind, from: from, to: to)
        let start = leap.frame(at: 0)
        #expect(abs(to.x + start.shift.width - from.x) < 0.01 && abs(to.y + start.shift.height - from.y) < 0.01)
        #expect(leap.frame(at: leap.duration) == HostLeap.Frame())
    }

    @Test func costumeChangesOnlyWhenEdgeOn() {
        let leap = HostLeap(kind: .spin, from: HostSpot(x: 180, y: 230, size: 236), to: HostSpot(x: 180, y: 104, size: 176))
        var last = leap.frame(at: 0)
        #expect(last.side == .old)
        for tick in 1...Int(leap.duration * 120) {
            let next = leap.frame(at: Double(tick) / 120)
            #expect(abs(next.turn) <= 90)
            if next.side != last.side { #expect(abs(next.turn) > 60 && abs(last.turn) > 60) }
            #expect(hypot(next.shift.width - last.shift.width, next.shift.height - last.shift.height) < 9)
            last = next
        }
        #expect(last.side == .new && abs(last.turn) < 0.01)
    }
}
