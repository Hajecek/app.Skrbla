//
//  IntroLogTests.swift
//  SkrblaTests
//
//  Úvod vidí každý účet jednou, i když jich telefon vystřídá víc.
//

import Foundation
import Testing
@testable import Skrbla

final class IntroLogTests {
    private let suite = "IntroLogTests.\(UUID())"
    private let defaults: UserDefaults
    /// Po každém čtení jako po novém spuštění aplikace.
    private var log: IntroLog { IntroLog(defaults: defaults) }

    init() { defaults = UserDefaults(suiteName: suite)! }
    deinit { UserDefaults.standard.removePersistentDomain(forName: suite) }

    @Test func finishedIntroDoesNotReturn() {
        #expect(!log.isDone(for: "jana"))
        log.finish(for: "jana")
        #expect(log.isDone(for: "jana"))
    }

    @Test func newAccountOnTheSamePhoneSeesIntro() {
        log.finish(for: "jana")
        #expect(!log.isDone(for: "petr"))
        // Kdo se vrátí, ten už ho zná.
        log.finish(for: "petr")
        #expect(log.isDone(for: "jana"))
    }

    @Test func nobodySignedInHasNothingFinished() {
        log.finish(for: nil)
        #expect(!log.isDone(for: nil))
        #expect(!log.isDone(for: "jana"))
    }

    // MARK: - Host si založí účet

    @Test func guestWhoCreatesAnAccountDoesNotRepeatIntro() {
        log.finish(for: "guest")
        log.move(from: "guest", to: "jana")
        #expect(log.isDone(for: "jana"))
        // Další host už je někdo jiný.
        #expect(!log.isDone(for: "guest"))
    }

    @Test func unfinishedGuestDoesNotTakeIntroFromTheAccount() {
        log.finish(for: "jana")
        log.move(from: "guest", to: "jana")
        #expect(log.isDone(for: "jana"))
    }

    // MARK: - Aktualizace ze starší verze

    /// Starší verze měla jednu hodnotu pro celý telefon.
    @Test func updateKeepsIntroFinishedForTheSignedInAccountOnly() {
        defaults.set(true, forKey: "Skrbla.hasCompletedOnboarding")
        log.adoptShared(for: "jana")
        #expect(log.isDone(for: "jana"))
        #expect(!log.isDone(for: "petr"))
        // Při dalším spuštění už je přihlášený někdo jiný.
        log.adoptShared(for: "petr")
        #expect(!log.isDone(for: "petr"))
    }

    /// Kdo se přihlásí až po aktualizaci, může být nový.
    @Test func updateWhileSignedOutLeavesIntroForTheNextAccount() {
        defaults.set(true, forKey: "Skrbla.hasCompletedOnboarding")
        log.adoptShared(for: nil)
        log.adoptShared(for: "petr")
        #expect(!log.isDone(for: "petr"))
    }

    @Test func updateDoesNotSkipAnUnfinishedIntro() {
        log.adoptShared(for: "jana")
        #expect(!log.isDone(for: "jana"))
    }
}
