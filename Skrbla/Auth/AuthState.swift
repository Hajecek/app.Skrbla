//
//  AuthState.swift
//  Skrbla
//
//  Globální stav přihlášení. E-mail, Apple i Google ověřuje server, jen host zůstává v telefonu.
//

import Combine
import Foundation

@MainActor
final class AuthState: ObservableObject {
    static let shared = AuthState()

    private let loggedInKey = "Skrbla.isLoggedIn"
    private let userKey = "Skrbla.currentUser"
    private let appleProfilesKey = "Skrbla.appleProfiles"
    private static let guestEmail = "host@skrbla.local"
    private let appleSignIn = AppleSignIn()
    private let googleSignIn = GoogleSignIn()
    private let introLog: IntroLog
    private let server: ServerSession
    private let finance: FinanceStore
    private let defaults: UserDefaults

    @Published var isBusy = false
    @Published var authError: String?
    /// Heslo prošlo a čeká se, až přihlášení potvrdí starý telefon.
    @Published private(set) var approval: PhoneApproval?
    /// Zvýší se, když jeden účet vystřídá jiný bez odhlášení. Obrazovky pak začnou znovu.
    @Published private(set) var accountSwitches = 0
    /// Přihlášený účet už má úvod za sebou.
    @Published private(set) var hasSeenIntro = false

    @Published private(set) var isLoggedIn: Bool {
        didSet {
            defaults.set(isLoggedIn, forKey: loggedInKey)
            if !isLoggedIn {
                currentUser = nil
            }
        }
    }

    @Published private(set) var currentUser: LocalUser? {
        didSet {
            if let user = currentUser, let data = try? JSONEncoder().encode(user) {
                defaults.set(data, forKey: userKey)
            } else {
                defaults.removeObject(forKey: userKey)
            }
            finance.open(currentUser?.owner)
            hasSeenIntro = introLog.isDone(for: currentUser?.owner)
        }
    }

    init(server: ServerSession = .shared, finance: FinanceStore = .shared, defaults: UserDefaults = .standard) {
        self.server = server
        self.finance = finance
        self.defaults = defaults
        introLog = IntroLog(defaults: defaults)
        self.isLoggedIn = defaults.bool(forKey: loggedInKey)
        if let data = defaults.data(forKey: userKey),
           let user = try? JSONDecoder().decode(LocalUser.self, from: data) {
            self.currentUser = user
        } else {
            self.currentUser = nil
        }
        // Uživatel ze starší verze ještě vlastníka dat nemá.
        if isLoggedIn, var user = currentUser, user.owner == nil {
            let owner = server.user?.id
                ?? (user.email == Self.guestEmail ? LocalUser.guestOwner : LocalUser.localOwnerPrefix + user.email)
            DashboardStore.rename(from: user.email, to: owner, defaults: defaults)
            user.owner = owner
            currentUser = user
            // V initu se `didSet` nevolá.
            defaults.set(try? JSONEncoder().encode(user), forKey: userKey)
        }
        let owner = isLoggedIn ? currentUser?.owner : nil
        finance.open(owner)
        introLog.adoptShared(for: owner)
        hasSeenIntro = introLog.isDone(for: owner)
    }

    func finishIntro() {
        introLog.finish(for: currentUser?.owner)
        hasSeenIntro = true
    }

    func setLoggedIn(_ value: Bool, user: LocalUser? = nil) {
        if let user {
            currentUser = user
        } else if !value {
            currentUser = nil
        }
        isLoggedIn = value
    }

    /// Přihlášení účtem na serveru. Vrátí text chyby, nebo `nil`.
    func logIn(email: String, password: String) async -> String? {
        await connect { try await server.logIn(email: email, password: password) }
    }

    func register(firstName: String, lastName: String, email: String, password: String) async -> String? {
        await connect {
            try await server.register(firstName: firstName, lastName: lastName, email: email, password: password)
        }
    }

    private func connect(_ request: () async throws -> ServerUser) async -> String? {
        do {
            let account = try await request()
            approval = nil
            open(account)
            return nil
        } catch let needed as PhoneApproval {
            approval = needed
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    enum ApprovalAnswer: Equatable { case waiting, done, refused(String) }

    /// Zeptá se serveru, jestli starý telefon už odpověděl. Schváleného rovnou přihlásí.
    func checkApproval() async -> ApprovalAnswer {
        guard let approval else { return .done }
        do {
            guard let account = try await server.finishLogIn(approval) else { return .waiting }
            self.approval = nil
            open(account)
            return .done
        } catch is CancellationError {
            return .waiting
        } catch let error as ServerError where error.status == 0 || error.status >= 500 {
            return .waiting
        } catch {
            return .refused(error.localizedDescription)
        }
    }

    /// Záchranný kód místo starého telefonu. Vrátí text chyby, nebo `nil`.
    func recover(with code: String) async -> String? {
        guard let approval else { return nil }
        return await connect { try await server.recover(approval, code: code) }
    }

    func cancelApproval(because message: String? = nil) {
        approval = nil
        authError = message
    }

    private func open(_ account: ServerUser) {
        guard !isLoggedIn || currentUser?.owner != account.id else { return }
        // Starší verze držela rozložení Domů podle e-mailu.
        DashboardStore.rename(from: account.email, to: account.id, defaults: defaults)
        if isLoggedIn, var user = currentUser, let old = user.owner, !LocalUser.isServerOwner(old) {
            // Host si k datům v telefonu založil účet, takže patří jemu.
            DashboardStore.rename(from: old, to: account.id, defaults: defaults)
            introLog.move(from: old, to: account.id)
            if Self.isPlaceholder(user.email) {
                user.name = account.displayName
                user.email = account.email
            }
            user.owner = account.id
            currentUser = user
            finance.takeOver(old)
        } else {
            if isLoggedIn { accountSwitches += 1 }
            setLoggedIn(true, user: LocalUser(name: account.displayName, email: account.email, owner: account.id))
        }
    }

    private static func isPlaceholder(_ email: String?) -> Bool {
        guard let email else { return false }
        return email == guestEmail || email.hasSuffix("@appleid.skrbla") || email.hasSuffix("@google.skrbla")
    }

    func continueAsGuest() {
        let user = LocalUser(name: "Host", email: Self.guestEmail, owner: LocalUser.guestOwner)
        setLoggedIn(true, user: user)
    }

    func updateProfile(name: String, email: String) {
        guard var user = currentUser else { return }
        user.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        user.email = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        currentUser = user
    }

    func logOut() {
        server.logOut()
        setLoggedIn(false)
        authError = nil
    }

    /// Účet je ze serveru, ale přihlášení k němu telefon nemá. Napůl by aplikace zůstat neměla:
    /// zprávy ani fotka by v ní nebyly a výdaje by se neukládaly.
    var hasLostSession: Bool {
        isLoggedIn && LocalUser.isServerOwner(currentUser?.owner) && server.isSignedOut
    }

    /// Smí se částky ukázat i mimo aplikaci, ve widgetu a v živé aktivitě? Po odhlášení ze serveru už ne,
    /// ani když účet ještě pod zámkem čeká na odemčení. Ztracený telefon nikdo neodemkne.
    var showsFinance: Bool { isLoggedIn && !hasLostSession }

    /// Dokončí odhlášení, které začal server. Výdaje v telefonu počkají na další přihlášení.
    func leaveLostAccount() {
        guard hasLostSession else { return }
        setLoggedIn(false)
        authError = ServerError.signedOut.message
    }

    /// Web oznámil, že telefon odhlásil. Oznámení mohlo přijít pozdě, rozhoduje proto server.
    /// Na odemčení se nečeká. Vrátí, jestli je telefon odhlášený.
    func leaveIfSignedOut() async -> Bool {
        if !hasLostSession { await server.verify() }
        leaveLostAccount()
        return !isLoggedIn
    }

    nonisolated static func isSignOut(_ userInfo: [AnyHashable: Any]) -> Bool { userInfo["type"] as? String == "signed_out" }

    func signInWithApple() async {
        await signIn(failure: "Přihlášení přes Apple se nepovedlo. Zkus to znovu.") {
            var identity = try await self.appleSignIn.signIn()
            if identity.givenName.isEmpty && identity.familyName.isEmpty {
                // Jméno z prvního přihlášení, kdyby tehdy nedorazilo na server.
                (identity.givenName, identity.familyName) = self.savedAppleName(for: identity.userID)
            } else {
                self.saveAppleName(identity)
            }
            return await self.connect { try await server.logIn(apple: identity) }
        }
    }

    func signInWithGoogle() async {
        await signIn(failure: "Přihlášení přes Google se nepovedlo. Zkus to znovu.") {
            let ticket = try await self.googleSignIn.signIn()
            return await self.connect { try await server.logIn(google: ticket) }
        }
    }

    private func signIn(failure: String, _ flow: () async throws -> String?) async {
        guard !isBusy else { return }
        isBusy = true
        authError = nil
        defer { isBusy = false }
        do {
            authError = try await flow()
        } catch SignInError.cancelled {
            return
        } catch let error as ServerError {
            authError = error.message
        } catch {
            authError = failure
        }
    }

    private struct AppleProfile: Codable {
        var name: String
    }

    private var appleProfiles: [String: AppleProfile] {
        defaults.data(forKey: appleProfilesKey)
            .flatMap { try? JSONDecoder().decode([String: AppleProfile].self, from: $0) } ?? [:]
    }

    private func savedAppleName(for id: String) -> (String, String) {
        guard let name = appleProfiles[id]?.name, name != "Uživatel" else { return ("", "") }
        let parts = name.split(separator: " ", maxSplits: 1).map(String.init)
        return (parts.first ?? "", parts.count > 1 ? parts[1] : "")
    }

    private func saveAppleName(_ identity: AppleIdentity) {
        var profiles = appleProfiles
        let name = [identity.givenName, identity.familyName].filter { !$0.isEmpty }.joined(separator: " ")
        profiles[identity.userID] = AppleProfile(name: name)
        if let data = try? JSONEncoder().encode(profiles) {
            defaults.set(data, forKey: appleProfilesKey)
        }
    }
}
