//
//  NotificationSwitchTests.swift
//  SkrblaTests
//

import Foundation
import Testing
@testable import Skrbla

@MainActor
final class NotificationSwitchTests {
    /// Telefon bez systémových oken a bez sítě. Drží, jestli je přihlášený k oznámením a který token platí.
    private final class Phone {
        /// Povolení v systému, `nil` = ještě se neptal.
        var isAllowed: Bool?
        /// Co člověk odpoví v systémovém okně.
        var answer = true
        private(set) var wasAsked = false
        private(set) var isSignedOn = false
        private(set) var token: String?
        private var issued = 0

        init(isAllowed: Bool?) { self.isAllowed = isAllowed }

        var desk: PushDesk {
            PushDesk(
                isAllowed: { self.isAllowed },
                ask: {
                    // Podruhé už se systém neptá, vrátí minulou odpověď.
                    if self.isAllowed == nil {
                        self.wasAsked = true
                        self.isAllowed = self.answer
                    }
                    return self.isAllowed == true
                },
                signOn: { self.isSignedOn = true },
                signOff: { self.isSignedOn = false },
                dropToken: { self.token = nil }
            )
        }

        /// Firebase vydá token jen přihlášenému telefonu. Platný vrací pořád stejný, ke zneplatněnému vydá nový.
        func deliverToken(to app: AppDelegate) {
            guard isSignedOn else { return }
            if token == nil {
                issued += 1
                token = "token \(issued)"
            }
            app.receive(token)
        }
    }

    private let suite = "NotificationSwitchTests.\(UUID())"
    private lazy var defaults = UserDefaults(suiteName: suite)!

    deinit { UserDefaults.standard.removePersistentDomain(forName: suite) }

    /// Aplikace po spuštění. Přepínač si pamatuje z minula.
    private func launch(on phone: Phone) async -> AppDelegate {
        let app = AppDelegate(desk: phone.desk, defaults: defaults)
        await app.refreshNotifications()
        phone.deliverToken(to: app)
        return app
    }

    // MARK: - Vypnuto

    @Test func switchingOffStopsNotifications() async {
        let phone = Phone(isAllowed: true)
        let app = await launch(on: phone)
        #expect(await app.setNotifications(false) == .off)
        #expect(!app.areNotificationsOn)
        #expect(!phone.isSignedOn)
        // Token zná i server. Dokud platí, má kam posílat.
        #expect(phone.token == nil && app.fcmToken == nil)
    }

    @Test func switchStaysOffAfterRestart() async {
        let phone = Phone(isAllowed: true)
        await launch(on: phone).setNotifications(false)
        let app = await launch(on: phone)
        #expect(!app.areNotificationsOn)
        #expect(!phone.isSignedOn && app.fcmToken == nil)
    }

    /// Starší verze přepínač jen uložila a telefon nechala přihlášený.
    @Test func switchTurnedOffInAnOlderVersionCounts() async {
        let phone = Phone(isAllowed: true)
        _ = await launch(on: phone)
        defaults.set(false, forKey: "settings.notifications.general")
        let app = await launch(on: phone)
        #expect(!app.areNotificationsOn)
        #expect(!phone.isSignedOn && app.fcmToken == nil)
    }

    @Test func tokenOnItsWayIsNotAcceptedAfterSwitchingOff() async {
        let app = await launch(on: Phone(isAllowed: true))
        await app.setNotifications(false)
        app.receive("opožděný token")
        #expect(app.fcmToken == nil)
    }

    // MARK: - Zapnuto

    @Test func untouchedSwitchIsOn() async {
        let phone = Phone(isAllowed: true)
        let app = await launch(on: phone)
        #expect(app.areNotificationsOn && phone.isSignedOn)
        #expect(app.fcmToken == "token 1")
    }

    /// Token z doby před vypnutím už nemusí nikam vést, zapnutí si říká o nový.
    @Test func switchingBackOnBringsAFreshToken() async {
        let phone = Phone(isAllowed: true)
        let app = await launch(on: phone)
        await app.setNotifications(false)
        #expect(await app.setNotifications(true) == .on)
        phone.deliverToken(to: app)
        #expect(app.areNotificationsOn && phone.isSignedOn)
        #expect(app.fcmToken == "token 2")
    }

    @Test func freshTokenComesEvenAfterAnOlderVersion() async {
        let phone = Phone(isAllowed: true)
        _ = await launch(on: phone)
        defaults.set(false, forKey: "settings.notifications.general")
        let app = await launch(on: phone)
        await app.setNotifications(true)
        phone.deliverToken(to: app)
        #expect(app.fcmToken == "token 2")
    }

    // MARK: - Povolení v systému

    @Test func onlyTheSwitchAsksForPermission() async {
        let phone = Phone(isAllowed: nil)
        let app = await launch(on: phone)
        #expect(!phone.wasAsked && !app.areNotificationsOn && !phone.isSignedOn)
        #expect(await app.setNotifications(true) == .on)
        #expect(phone.wasAsked && app.areNotificationsOn && phone.isSignedOn)
    }

    /// Kdo právě řekl ne, toho aplikace do nastavení telefonu neposílá.
    @Test func refusalLeavesTheSwitchOff() async {
        let phone = Phone(isAllowed: nil)
        phone.answer = false
        let app = await launch(on: phone)
        #expect(await app.setNotifications(true) == .off)
        #expect(!app.areNotificationsOn && !phone.isSignedOn)
    }

    @Test func systemBanPointsToThePhoneSettings() async {
        let phone = Phone(isAllowed: false)
        let app = await launch(on: phone)
        #expect(await app.setNotifications(true) == .blocked)
        #expect(!app.areNotificationsOn && !phone.isSignedOn)
        // Povolí je tam a vrátí se.
        phone.isAllowed = true
        await app.refreshNotifications()
        #expect(app.areNotificationsOn && phone.isSignedOn)
    }

    @Test func systemBanTurnsTheSwitchOff() async {
        let phone = Phone(isAllowed: true)
        let app = await launch(on: phone)
        phone.isAllowed = false
        await app.refreshNotifications()
        #expect(!app.areNotificationsOn)
    }
}
