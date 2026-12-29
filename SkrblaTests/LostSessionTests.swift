//
//  LostSessionTests.swift
//  SkrblaTests
//
//  Přihlášení k serveru skončilo. Aplikace nesmí zůstat přihlášená napůl, bez zpráv a bez fotky.
//

import Foundation
import Testing
@testable import Skrbla

@MainActor @Suite(.serialized)
final class LostSessionTests {
    private let suite = "LostSessionTests.\(UUID())"
    private let defaults: UserDefaults
    private let finance: FinanceStore
    /// Co leží v Keychainu.
    private var saved: SessionVault.Content = .nothing

    init() {
        defaults = UserDefaults(suiteName: suite)!
        finance = FinanceStore(defaults: defaults)
        FakeServer.answer = { _, _ in (500, "") }
        FakeServer.calls = []
        FakeServer.agent = nil
    }

    deinit { UserDefaults.standard.removePersistentDomain(forName: suite) }

    /// Aplikace po spuštění.
    private func launch() -> (server: ServerSession, auth: AuthState) {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [FakeServer.self]
        let vault = SessionVault(load: { self.saved }, save: { self.saved = $0.map { .login($0) } ?? .nothing })
        let server = ServerSession(vault: vault, configuration: configuration, defaults: defaults)
        return (server, AuthState(server: server, finance: finance, defaults: defaults))
    }

    /// Člověk se někdy dřív přihlásil přes Apple nebo Google.
    private func signIn(as owner: String = "eva") {
        let user = LocalUser(name: "Eva", email: "eva@example.test", owner: owner)
        defaults.set(true, forKey: "Skrbla.isLoggedIn")
        defaults.set(try? JSONEncoder().encode(user), forKey: "Skrbla.currentUser")
        saved = .login(Data(#"{"user":{"id":"eva","email":"eva@example.test","username":"eva","firstName":"Eva"},"accessToken":"starý","refreshToken":"obnova"}"#.utf8))
    }

    private static let renewed = """
        {"user":{"id":"eva","email":"eva@example.test","username":"eva","first_name":"Eva","last_name":null,
        "avatar_url":"https://skrbla.cz/eva.jpg"},"access_token":"čerstvý","refresh_token":"další","expires_in":3600}
        """

    private func ask(_ server: ServerSession) async throws {
        let _: ServerSession.Empty = try await server.send("GET", "chats/unread")
    }

    /// Server zná jen čerstvý token. `refresh` je jeho odpověď na obnovení.
    private func expire(refresh: (Int, String)) {
        FakeServer.answer = { path, token in
            if path.hasSuffix("auth/refresh") { return refresh }
            return token == "Bearer čerstvý" ? (200, "{}") : (401, #"{"error":{"code":"unauthenticated","message":"Vypršelo."}}"#)
        }
    }

    // MARK: - Obnovení

    @Test func renewedLoginIsSavedWithThePhoto() async throws {
        signIn()
        expire(refresh: (200, Self.renewed))
        try await ask(launch().server)

        // Po dalším spuštění už se obnovovat nemusí.
        FakeServer.calls = []
        let (server, auth) = launch()
        #expect(server.user?.avatarUrl == "https://skrbla.cz/eva.jpg")
        try await ask(server)
        #expect(FakeServer.calls == ["chats/unread"])
        #expect(!auth.hasLostSession)
    }

    @Test func refusedLoginSignsTheWholeAppOut() async {
        signIn()
        finance.open("eva")
        finance.addExpense(Expense(title: "Káva", amount: 80, category: .food, date: Date()))
        expire(refresh: (401, #"{"error":{"code":"invalid_refresh","message":"Neplatný."}}"#))
        let (server, auth) = launch()
        #expect(auth.isLoggedIn && !auth.hasLostSession && auth.showsFinance)

        await #expect(throws: ServerError.signedOut) { try await self.ask(server) }
        #expect(auth.hasLostSession)
        // Pod zámkem účet ještě čeká na odemčení, widget a živá aktivita už ale částky ukazovat nesmí.
        #expect(auth.isLoggedIn && !auth.showsFinance)
        auth.leaveLostAccount()
        #expect(!auth.isLoggedIn && auth.currentUser == nil && !auth.hasLostSession && !auth.showsFinance)
        #expect(auth.authError == ServerError.signedOut.message)
        #expect(finance.expenses.isEmpty)
        #expect(!launch().auth.isLoggedIn)

        // O neodeslané výdaje nepřijde, po přihlášení se zase otevřou.
        finance.open("eva")
        #expect(finance.expenses.map(\.title) == ["Káva"])
        #expect(finance.pendingCount == 1)
    }

    /// Bez signálu, při výpadku serveru ani na Wi-Fi s vlastní přihlašovací stránkou se nikdo odhlásit nesmí.
    @Test(arguments: [(500, ""), (503, "<html>"), (401, "<html>Wi-Fi v hotelu</html>"), (200, "<html>")])
    func otherFailuresKeepTheLogin(status: Int, body: String) async {
        signIn()
        let before = saved
        expire(refresh: (status, body))
        let (server, auth) = launch()
        await #expect(throws: ServerError.self) { try await self.ask(server) }
        #expect(!auth.hasLostSession)
        #expect(server.user?.id == "eva")
        #expect(saved == before)
    }

    // MARK: - Odhlášení na dálku

    /// Oznámení z webu probudí aplikaci na pozadí, nikdo ji neotevřel ani neodemkl.
    @Test func remoteSignOutLeavesTheAccountRightAway() async {
        signIn()
        expire(refresh: (401, #"{"error":{"code":"invalid_refresh","message":"Neplatný."}}"#))
        let auth = launch().auth
        #expect(await auth.leaveIfSignedOut())
        #expect(!auth.isLoggedIn && !auth.showsFinance)
        #expect(auth.authError == ServerError.signedOut.message)
        #expect(!launch().auth.isLoggedIn)
    }

    /// Oznámení mohlo dorazit pozdě, až po novém přihlášení. Rozhoduje server, ne oznámení.
    @Test(arguments: [(200, "{}"), (500, ""), (503, "<html>")])
    func lateOrUnconfirmedNoticeKeepsTheAccount(status: Int, body: String) async {
        signIn()
        FakeServer.answer = { _, _ in (status, body) }
        let auth = launch().auth
        #expect(await !auth.leaveIfSignedOut())
        #expect(auth.isLoggedIn && auth.showsFinance)
    }

    @Test func guestIgnoresTheNotice() async {
        signIn(as: LocalUser.guestOwner)
        saved = .nothing
        let auth = launch().auth
        #expect(await !auth.leaveIfSignedOut())
        #expect(auth.isLoggedIn)
    }

    @Test func onlyTheSignOutNoticeSignsOut() {
        #expect(AuthState.isSignOut(["type": "signed_out"]))
        #expect(!AuthState.isSignOut(["type": "login"]) && !AuthState.isSignOut([:]))
    }

    // MARK: - Spuštění

    /// Telefon obnovený ze zálohy, nebo starší verze, která už napůl přihlášená je.
    @Test func accountWithoutLoginIsLostRightAfterLaunch() {
        signIn()
        saved = .nothing
        let auth = launch().auth
        #expect(auth.hasLostSession)
        auth.leaveLostAccount()
        #expect(!auth.isLoggedIn)
    }

    @Test func unreadableLoginIsNotLost() {
        signIn()
        saved = .unreadable
        let auth = launch().auth
        #expect(!auth.hasLostSession)
        auth.leaveLostAccount()
        #expect(auth.isLoggedIn)
    }

    /// Než se telefon po zapnutí poprvé odemkne, nejde přečíst ani nastavení, ani Keychain.
    @Test func launchBeforeFirstUnlockDeletesNothing() {
        saved = .unreadable
        _ = launch()
        #expect(saved == .unreadable)
    }

    @Test func loginLeftByDeletedAppIsCleared() {
        signIn()
        defaults.set(false, forKey: "Skrbla.isLoggedIn")
        #expect(launch().server.user == nil)
        #expect(saved == .nothing)
    }

    // MARK: - Ze kterého telefonu

    /// Podle hlavičky ukazuje profil na webu, kde všude je účet přihlášený.
    @Test func serverLearnsWhichDeviceIsAsking() async throws {
        signIn()
        FakeServer.answer = { _, _ in (200, "{}") }
        try await ask(launch().server)
        let agent = try #require(FakeServer.agent)
        // Jen označení modelu. Název telefonu serveru nepatří, bývá v něm jméno člověka.
        #expect(agent.wholeMatch(of: /Skrbla\/[\d.]+ \((iPhone|iPad)\d+,\d+; iOS [\d.]+\)/) != nil, "\(agent)")
    }

    @Test(arguments: [LocalUser.guestOwner, LocalUser.localOwnerPrefix + "eva@example.test"])
    func accountsOnlyInThePhoneNeedNoLogin(owner: String) {
        signIn(as: owner)
        saved = .nothing
        let auth = launch().auth
        #expect(!auth.hasLostSession && auth.showsFinance)
        auth.leaveLostAccount()
        #expect(auth.isLoggedIn)
    }
}

/// Server v testu. Odpovídá podle cesty a tokenu.
private final class FakeServer: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var answer: (_ path: String, _ token: String?) -> (Int, String) = { _, _ in (500, "") }
    nonisolated(unsafe) static var calls: [String] = []
    nonisolated(unsafe) static var agent: String?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        let url = request.url!
        Self.calls.append(url.path.components(separatedBy: "/v1/").last ?? url.path)
        Self.agent = request.value(forHTTPHeaderField: "User-Agent")
        let (status, body) = Self.answer(url.path, request.value(forHTTPHeaderField: "Authorization"))
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}
