//
//  LoginRequestsTests.swift
//  SkrblaTests
//

import Foundation
import Testing
@testable import Skrbla

/// Přihlášení na web čeká na potvrzení v telefonu.
@MainActor
final class LoginRequestsTests {
    private var waiting: LoginRequest?
    private var answers: [Int?] = []
    private var isOwner = true
    private var problem: ServerError?
    private var clearedNotifications = 0
    /// Co se stihne stát, než server odpoví.
    private var whileAnswering: () -> Void = {}

    private lazy var requests = LoginRequests(desk: LoginRequestDesk(
        load: { [unowned self] in
            if let problem { throw problem }
            return waiting
        },
        answer: { [unowned self] _, number in
            whileAnswering()
            if let problem { throw problem }
            answers.append(number)
            waiting = nil
        },
        isOwner: { [unowned self] in isOwner },
        clearNotifications: { [unowned self] in clearedNotifications += 1 }
    ))

    private static func request(_ id: String = "1") -> LoginRequest {
        LoginRequest(id: id, device: "Safari na Macu", target: "web", known: true, afterPassword: false, choices: [12, 48, 90], expiresIn: 120)
    }

    @Test func serverAnswerIsUnderstood() throws {
        let json = #"{"request":{"id":"a","target":"web","device":"Chrome na Windows","known":false,"after_password":true,"choices":[27,84,51],"expires_in":97}}"#
        struct Body: Decodable { var request: LoginRequest? }
        let request = try #require(try ServerSession.decode(Body.self, Data(json.utf8)).request)
        #expect(request.choices == [27, 84, 51])
        #expect(request.afterPassword && !request.known)
        #expect(try ServerSession.decode(Body.self, Data(#"{"request":null}"#.utf8)).request == nil)
    }

    @Test func chosenNumberLetsTheBrowserIn() async {
        waiting = Self.request()
        #expect(await requests.refresh())
        await requests.choose(48)
        #expect(answers == [48])
        #expect(requests.stage == .approved)
        #expect(clearedNotifications == 1)
        await requests.close()
        #expect(requests.request == nil)
        #expect(requests.stage == .asking)
    }

    /// Cizí člověk s odemčeným telefonem nikoho nepustí.
    @Test func strangerWithTheirHandsOnThePhoneLetsNobodyIn() async {
        waiting = Self.request()
        isOwner = false
        await requests.refresh()
        await requests.choose(48)
        #expect(answers.isEmpty)
        #expect(requests.stage == .asking)
    }

    @Test func refusingNeedsNoFaceID() async {
        waiting = Self.request()
        isOwner = false
        await requests.refresh()
        await requests.deny()
        #expect(answers == [nil])
        #expect(requests.stage == .denied)
    }

    @Test func wrongNumberAndLateAnswerAreExplained() async {
        for (code, stage) in [("wrong_number", LoginRequests.Stage.wrong), ("approval_expired", .late)] {
            waiting = Self.request()
            problem = nil
            await requests.refresh()
            problem = ServerError(status: 409, code: code, message: "")
            await requests.choose(12)
            #expect(requests.stage == stage)
            problem = nil
            waiting = nil
            await requests.close()
        }
    }

    /// Bez signálu se odpověď neztratí, žádost zůstane a jde to zkusit znovu.
    @Test func failedAnswerCanBeRepeated() async {
        waiting = Self.request()
        await requests.refresh()
        problem = .offline
        await requests.choose(48)
        #expect(requests.stage == .asking)
        #expect(requests.failure == ServerError.offline.message)
        await requests.refresh()
        #expect(requests.request != nil)
        problem = nil
        await requests.choose(48)
        #expect(requests.stage == .approved)
        #expect(requests.failure == nil)
    }

    @Test func requestCanceledOnTheWebDisappears() async {
        waiting = Self.request()
        await requests.refresh()
        waiting = nil
        #expect(await !requests.refresh())
        #expect(requests.request == nil)
    }

    @Test func nextRequestWaitsUntilTheFirstIsClosed() async {
        waiting = Self.request("1")
        await requests.refresh()
        await requests.deny()
        waiting = Self.request("2")
        await requests.refresh()
        #expect(requests.request?.id == "1")
        await requests.close()
        #expect(requests.request?.id == "2")
        #expect(requests.stage == .asking)
    }

    /// Odhlášení uprostřed odpovědi: na další účet z ní nesmí nic zbýt.
    @Test func signingOutForgetsTheRequest() async {
        waiting = Self.request()
        await requests.refresh()
        whileAnswering = { [unowned self] in requests.reset() }
        await requests.choose(48)
        #expect(requests.request == nil)
        #expect(requests.stage == .asking)
    }

    @Test func expiredRequestIsNotAnswered() async {
        waiting = Self.request()
        await requests.refresh()
        requests.expire()
        #expect(requests.stage == .late)
        await requests.choose(48)
        #expect(answers.isEmpty)
    }

    // MARK: Shrnutí do lišty

    /// Obnovení po návratu do aplikace shrnutou žádost nevytáhne zpátky přes obrazovku.
    @Test func minimizedRequestStaysInTheBar() async {
        waiting = Self.request()
        await requests.refresh()
        requests.minimize()
        #expect(requests.isMinimized)
        await requests.refresh()
        #expect(requests.isMinimized)
        requests.restore()
        #expect(!requests.isMinimized)
        #expect(requests.request != nil)
    }

    /// Další přihlášení musí být vidět hned, i když předchozí čekalo v liště.
    @Test func nextRequestOpensOverTheBar() async {
        waiting = Self.request("1")
        await requests.refresh()
        requests.minimize()
        waiting = Self.request("2")
        await requests.refresh()
        #expect(requests.request?.id == "2")
        #expect(!requests.isMinimized)
    }

    @Test func onlyAnUnansweredRequestCanBeMinimized() async {
        requests.minimize()
        #expect(!requests.isMinimized)
        waiting = Self.request()
        await requests.refresh()
        whileAnswering = { [unowned self] in
            requests.minimize()
            #expect(!requests.isMinimized)
        }
        await requests.deny()
        requests.minimize()
        #expect(!requests.isMinimized)
    }

    /// Klávesa pod prstem, který žádost stáhl do lišty, za člověka neodpoví.
    @Test func minimizedRequestIsNotAnswered() async {
        waiting = Self.request()
        await requests.refresh()
        requests.minimize()
        await requests.choose(48)
        await requests.deny()
        #expect(answers.isEmpty)
        #expect(requests.stage == .asking)

        requests.restore()
        await requests.choose(48)
        #expect(answers == [48])
    }

    /// Lišta řekne, že čas vypršel, a teprve pak zmizí.
    @Test func requestExpiresInTheBar() async {
        waiting = Self.request()
        await requests.refresh()
        requests.minimize()
        requests.expire()
        #expect(requests.stage == .late)
        #expect(requests.isMinimized)
        waiting = nil
        await requests.close()
        #expect(!requests.isMinimized)
        #expect(requests.request == nil)
    }

    @Test func requestCanceledOnTheWebLeavesTheBar() async {
        waiting = Self.request()
        await requests.refresh()
        requests.minimize()
        waiting = nil
        await requests.refresh()
        #expect(!requests.isMinimized)
    }

    // MARK: Odpočet

    @Test func clockCountsWholeSeconds() {
        let now = Date.now
        #expect(LoginClock.secondsLeft(until: now.addingTimeInterval(120), at: now) == 120)
        // Hodiny tikají o chlup vedle celé vteřiny, číslo kvůli tomu nesmí přeskočit.
        #expect(LoginClock.secondsLeft(until: now.addingTimeInterval(107.001), at: now) == 107)
        #expect(LoginClock.secondsLeft(until: now.addingTimeInterval(106.6), at: now) == 107)
        #expect(LoginClock.secondsLeft(until: now.addingTimeInterval(-3), at: now) == 0)
        #expect(LoginClock.text(120) == "2:00")
        #expect(LoginClock.text(67) == "1:07")
        #expect(LoginClock.text(9) == "0:09")
    }

    /// Žárovky zhasínají zdola nahoru k ceduli s časem.
    @Test func lightsGoOutTowardsTheSign() {
        #expect((0..<10).allSatisfy { DoorLights.level($0, of: 10, share: 1) == 1 })
        #expect((0..<10).allSatisfy { DoorLights.level($0, of: 10, share: 0) == 0 })
        #expect(DoorLights.level(0, of: 10, share: 0.45) == 0)
        #expect(abs(DoorLights.level(5, of: 10, share: 0.45) - 0.5) < 0.001)
        #expect(DoorLights.level(9, of: 10, share: 0.45) == 1)
    }

    @Test func onlyLoginNotificationsOpenTheRequest() {
        #expect(LoginRequests.isLogin(["type": "login", "request_id": "1"]))
        #expect(!LoginRequests.isLogin(["type": "chat"]))
        #expect(!LoginRequests.isLogin([:]))
    }

    /// Kdo právě odemkl aplikaci, se neověřuje podruhé. Po minutě už ano.
    @Test func recentUnlockCountsForAMinute() {
        let check = OwnerCheck()
        let now = Date.now
        #expect(!check.isFresh(at: now))
        check.passed(at: now)
        #expect(check.isFresh(at: now.addingTimeInterval(59)))
        #expect(!check.isFresh(at: now.addingTimeInterval(61)))
        // Posunuté hodiny ověření neprodlouží.
        #expect(!check.isFresh(at: now.addingTimeInterval(-10)))
        check.forget()
        #expect(!check.isFresh(at: now))
    }
}
