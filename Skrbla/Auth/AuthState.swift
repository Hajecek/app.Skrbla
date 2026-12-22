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
    private let loggedInKey = "Skrbla.isLoggedIn"
    private let userKey = "Skrbla.currentUser"
    private let appleProfilesKey = "Skrbla.appleProfiles"
    private static let guestEmail = "host@skrbla.local"
    private let appleSignIn = AppleSignIn()
    private let googleSignIn = GoogleSignIn()

    @Published var isBusy = false
    @Published var authError: String?

    @Published private(set) var isLoggedIn: Bool {
        didSet {
            UserDefaults.standard.set(isLoggedIn, forKey: loggedInKey)
            if !isLoggedIn {
                currentUser = nil
            }
        }
    }

    @Published private(set) var currentUser: LocalUser? {
        didSet {
            if let user = currentUser, let data = try? JSONEncoder().encode(user) {
                UserDefaults.standard.set(data, forKey: userKey)
            } else {
                UserDefaults.standard.removeObject(forKey: userKey)
            }
        }
    }

    init() {
        self.isLoggedIn = UserDefaults.standard.bool(forKey: loggedInKey)
        if let data = UserDefaults.standard.data(forKey: userKey),
           let user = try? JSONDecoder().decode(LocalUser.self, from: data) {
            self.currentUser = user
        } else {
            self.currentUser = nil
        }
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
        await connect { try await ServerSession.shared.logIn(email: email, password: password) }
    }

    func register(firstName: String, lastName: String, email: String, password: String) async -> String? {
        await connect {
            try await ServerSession.shared.register(firstName: firstName, lastName: lastName, email: email, password: password)
        }
    }

    private func connect(_ request: () async throws -> ServerUser) async -> String? {
        do {
            let account = try await request()
            if !isLoggedIn {
                setLoggedIn(true, user: LocalUser(name: account.displayName, email: account.email))
            } else if Self.isPlaceholder(currentUser?.email) {
                // Kdo zatím nemá skutečný e-mail, dostane jméno a e-mail účtu. Jeho data v telefonu zůstanou.
                updateProfile(name: account.displayName, email: account.email)
            }
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    private static func isPlaceholder(_ email: String?) -> Bool {
        guard let email else { return false }
        return email == guestEmail || email.hasSuffix("@appleid.skrbla") || email.hasSuffix("@google.skrbla")
    }

    func continueAsGuest() {
        let user = LocalUser(name: "Host", email: Self.guestEmail)
        setLoggedIn(true, user: user)
    }

    func updateProfile(name: String, email: String) {
        guard var user = currentUser else { return }
        user.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        user.email = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let old = currentUser?.email { DashboardStore.rename(from: old, to: user.email) }
        currentUser = user
    }

    func logOut() {
        ServerSession.shared.logOut()
        setLoggedIn(false)
        authError = nil
    }

    func signInWithApple() async {
        await signIn(failure: "Přihlášení přes Apple se nepovedlo. Zkus to znovu.") {
            var identity = try await self.appleSignIn.signIn()
            if identity.givenName.isEmpty && identity.familyName.isEmpty {
                // Jméno z prvního přihlášení, kdyby tehdy nedorazilo na server.
                (identity.givenName, identity.familyName) = self.savedAppleName(for: identity.userID)
            } else {
                self.saveAppleName(identity)
            }
            return await self.connect { try await ServerSession.shared.logIn(apple: identity) }
        }
    }

    func signInWithGoogle() async {
        await signIn(failure: "Přihlášení přes Google se nepovedlo. Zkus to znovu.") {
            let ticket = try await self.googleSignIn.signIn()
            return await self.connect { try await ServerSession.shared.logIn(google: ticket) }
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
        UserDefaults.standard.data(forKey: appleProfilesKey)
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
            UserDefaults.standard.set(data, forKey: appleProfilesKey)
        }
    }
}
