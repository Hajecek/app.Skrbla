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
    @MainActor
    private final class Phone {
        /// Povolení v systému, `nil` = ještě se neptal.
        var isAllowed: Bool?
        /// Co člověk odpoví v systémovém okně.
        var answer = true
        /// Bez signálu se zrušení tokenu k Firebase nedostane. Od Applu se telefon odhlásí i tak.
        var isOffline = false
        private(set) var wasAsked = false
        /// Co se v aplikaci děje, zatímco je přes ni systémové okno.
        var whileAsking: () -> Void = {}
        private(set) var isSignedOn = false
        private(set) var token: String?
        static let signOut = "Odhlášeno na dálku"
        /// Oznámení, která už v telefonu leží.
        var delivered: [String] = []
        private var issued = 0

        init(isAllowed: Bool?) { self.isAllowed = isAllowed }

        var desk: PushDesk {
            PushDesk(
                isAllowed: { self.isAllowed },
                ask: {
                    // Podruhé už se systém neptá, vrátí minulou odpověď.
                    if self.isAllowed == nil {
                        self.wasAsked = true
                        self.whileAsking()
                        self.isAllowed = self.answer
                    }
                    return self.isAllowed == true
                },
                signOn: { self.isSignedOn = true },
                signOff: { self.isSignedOn = false },
                dropToken: { done in
                    if !self.isOffline { self.token = nil }
                    done(!self.isOffline)
                },
                clearDelivered: { keepsSignOut in self.delivered.removeAll { !keepsSignOut || $0 != Self.signOut } }
            )
        }

        /// Firebase vydá token jen přihlášenému telefonu. Platný vrací pořád stejný, ke zneplatněnému vydá nový.
        func deliverToken(to app: AppDelegate) {
            guard isSignedOn, !isOffline else { return }
            if token == nil {
                issued += 1
                token = "token \(issued)"
            }
            app.receive(token)
        }
    }

    private let suite = "NotificationSwitchTests.\(UUID())"
    private let defaults: UserDefaults

    init() {
        defaults = UserDefaults(suiteName: suite)!
        hasAccount = true
    }

    deinit { UserDefaults.standard.removePersistentDomain(forName: suite) }

    /// Aplikace po spuštění. Přepínač si pamatuje z minula.
    private func launch(on phone: Phone) async -> AppDelegate {
        let app = AppDelegate(desk: phone.desk, defaults: defaults)
        await app.refreshNotifications()
        phone.deliverToken(to: app)
        return app
    }

    /// Přihlášení ukládá `AuthState`.
    private var hasAccount: Bool {
        get { defaults.bool(forKey: "Skrbla.isLoggedIn") }
        set { defaults.set(newValue, forKey: "Skrbla.isLoggedIn") }
    }

    private func logOut(of app: AppDelegate) async {
        hasAccount = false
        await app.accountChanged().value
    }

    private func logIn(to app: AppDelegate, on phone: Phone) async {
        hasAccount = true
        await app.accountChanged().value
        phone.deliverToken(to: app)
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

    /// Dokud starý token platí, server by přes něj posílal vedle nového.
    @Test func switchingOnWithoutSignalCatchesUpLater() async {
        let phone = Phone(isAllowed: true)
        let app = await launch(on: phone)
        phone.isOffline = true
        await app.setNotifications(false)
        #expect(await app.setNotifications(true) == .on)
        #expect(app.areNotificationsOn && !phone.isSignedOn)
        phone.isOffline = false
        app.retryTokenDrop()
        phone.deliverToken(to: app)
        #expect(phone.isSignedOn && app.fcmToken == "token 2")
    }

    // MARK: - Odhlášení z účtu

    @Test func loggingOutStopsNotifications() async {
        let phone = Phone(isAllowed: true)
        let app = await launch(on: phone)
        await logOut(of: app)
        #expect(!phone.isSignedOn)
        #expect(phone.token == nil && app.fcmToken == nil)
    }

    /// Na zamčené obrazovce by zprávy starého účtu četl kdokoli.
    @Test func logoutClearsWhatHasAlreadyArrived() async {
        let phone = Phone(isAllowed: true)
        let app = await launch(on: phone)
        phone.delivered = ["Nová zpráva"]
        await app.setNotifications(false)
        #expect(phone.delivered == ["Nová zpráva"])
        await logOut(of: app)
        #expect(phone.delivered.isEmpty)
    }

    /// Jinak by zmizelo dřív, než si ho kdo přečte. S dalším účtem už ale nesouvisí.
    @Test func noticeAboutRemoteSignOutStaysUntilTheNextLogin() async {
        let phone = Phone(isAllowed: true)
        let app = await launch(on: phone)
        phone.delivered = ["Nová zpráva", Phone.signOut]
        await logOut(of: app)
        #expect(phone.delivered == [Phone.signOut])
        await logIn(to: app, on: phone)
        #expect(phone.delivered.isEmpty)
    }

    /// Starší verze po odhlášení telefon při každém spuštění zase přihlásila.
    @Test func phoneWithoutAnAccountStaysSignedOffAfterRestart() async {
        let phone = Phone(isAllowed: true)
        _ = await launch(on: phone)
        hasAccount = false
        let app = await launch(on: phone)
        #expect(!phone.isSignedOn && app.fcmToken == nil)
    }

    @Test func nextAccountGetsAFreshToken() async {
        let phone = Phone(isAllowed: true)
        let app = await launch(on: phone)
        await logOut(of: app)
        await logIn(to: app, on: phone)
        #expect(app.areNotificationsOn && phone.isSignedOn)
        #expect(app.fcmToken == "token 2")
    }

    /// Token ze starší verze server pořád zná u účtu, který se odhlásil.
    @Test func freshTokenComesEvenAfterLogoutInAnOlderVersion() async {
        let phone = Phone(isAllowed: true)
        _ = await launch(on: phone)
        hasAccount = false
        let app = await launch(on: phone)
        await logIn(to: app, on: phone)
        #expect(app.fcmToken == "token 2")
    }

    /// Vypršelé přihlášení jde vystřídat jiným účtem i bez odhlášení.
    @Test func switchingAccountsBringsAFreshToken() async {
        let phone = Phone(isAllowed: true)
        let app = await launch(on: phone)
        await logIn(to: app, on: phone)
        #expect(phone.isSignedOn && app.fcmToken == "token 2")
    }

    /// Pod novým účtem se token posílá serveru hned po přihlášení. Ten starý by se tam ještě stihl dostat.
    @Test func oldTokenEndsTheMomentTheAccountChanges() async {
        let app = await launch(on: Phone(isAllowed: true))
        app.accountChanged()
        #expect(app.fcmToken == nil)
    }

    @Test func tokenOnItsWayIsNotAcceptedAfterLogout() async {
        let app = await launch(on: Phone(isAllowed: true))
        await logOut(of: app)
        app.receive("opožděný token")
        #expect(app.fcmToken == nil)
    }

    @Test func logoutKeepsTheSwitchOff() async {
        let phone = Phone(isAllowed: true)
        let app = await launch(on: phone)
        await app.setNotifications(false)
        await logOut(of: app)
        await logIn(to: app, on: phone)
        #expect(!app.areNotificationsOn && !phone.isSignedOn)
    }

    /// Po prvním přihlášení není co rušit a oznámení na nic nečekají.
    @Test func firstAccountGetsNotificationsOnceAllowed() async {
        hasAccount = false
        let phone = Phone(isAllowed: nil)
        let app = await launch(on: phone)
        await logIn(to: app, on: phone)
        #expect(!phone.wasAsked && !phone.isSignedOn)
        #expect(await app.setNotifications(true) == .on)
        #expect(phone.isSignedOn)
    }

    // MARK: - Odhlášení bez signálu

    /// Firebase by dalšímu účtu vydala zase ten starý token a chodila by oznámení obou.
    @Test func logoutWithoutSignalDoesNotPassTheOldTokenOn() async {
        let phone = Phone(isAllowed: true)
        let app = await launch(on: phone)
        phone.isOffline = true
        await logOut(of: app)
        #expect(!phone.isSignedOn)
        phone.isOffline = false
        await logIn(to: app, on: phone)
        #expect(phone.isSignedOn && app.fcmToken == "token 2")
    }

    /// Host se přihlásí i bez signálu. Telefon počká, než starý token přestane platit.
    @Test func phoneWaitsUntilTheOldTokenEnds() async {
        let phone = Phone(isAllowed: true)
        let app = await launch(on: phone)
        phone.isOffline = true
        await logOut(of: app)
        await logIn(to: app, on: phone)
        app.receive("token 1")
        #expect(!phone.isSignedOn && app.fcmToken == nil)
        phone.isOffline = false
        app.retryTokenDrop()
        phone.deliverToken(to: app)
        #expect(phone.isSignedOn && app.fcmToken == "token 2")
    }

    @Test func unfinishedLogoutSurvivesRestart() async {
        let phone = Phone(isAllowed: true)
        let first = await launch(on: phone)
        phone.isOffline = true
        await logOut(of: first)
        await logIn(to: first, on: phone)
        phone.isOffline = false
        let app = await launch(on: phone)
        #expect(phone.isSignedOn && app.fcmToken == "token 2")
    }

    /// Vlastní chyba Firebase znamená, že token už není nebo nikdy nebyl. Čekat se má jen na spojení.
    @Test func onlyLostConnectionKeepsTheTokenAlive() {
        #expect(PushDesk.isTokenGone(after: nil))
        #expect(PushDesk.isTokenGone(after: NSError(domain: "com.google.fcm", code: 6)))
        #expect(!PushDesk.isTokenGone(after: URLError(.notConnectedToInternet)))
        #expect(!PushDesk.isTokenGone(after: NSError(domain: "com.firebase.installations", code: 2)))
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

    /// Systémové okno aplikaci uspí a zase probudí. Telefon se přihlásí až po odpovědi.
    @Test func phoneWaitsForTheAnswer() async {
        let phone = Phone(isAllowed: nil)
        phone.answer = false
        let app = await launch(on: phone)
        await app.setNotifications(false)
        phone.whileAsking = { app.retryTokenDrop() }
        #expect(await app.setNotifications(true) == .off)
        #expect(phone.wasAsked && !phone.isSignedOn)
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
