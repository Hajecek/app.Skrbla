//
//  AuthState.swift
//  Skrbla
//
//  Globální stav přihlášení. E-mail se ověřuje na serveru, Apple, Google a host jsou zatím jen v telefonu.
//

import Combine
import FirebaseAuth
import FirebaseCore
import Foundation

@MainActor
final class AuthState: ObservableObject {
    private let loggedInKey = "Skrbla.isLoggedIn"
    private let userKey = "Skrbla.currentUser"
    private let appleProfilesKey = "Skrbla.appleProfiles"
    private static let guestEmail = "host@skrbla.local"
    private let appleSignIn = AppleSignIn()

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
            } else if currentUser?.email == Self.guestEmail {
                // Host dostane jméno a e-mail účtu, jeho data v telefonu zůstanou.
                updateProfile(name: account.displayName, email: account.email)
            }
            return nil
        } catch {
            return error.localizedDescription
        }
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
        guard !isBusy else { return }
        isBusy = true
        authError = nil
        defer { isBusy = false }
        do {
            let identity = try await appleSignIn.signIn()
            let saved = appleProfile(for: identity.userID)
            let email = (identity.email ?? saved?.email)?
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased()
            let resolvedEmail = (email?.isEmpty == false) ? email! : "\(identity.userID)@appleid.skrbla"
            let givenName = identity.fullName ?? saved?.name
            let name = (givenName?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false)
                ? givenName!.trimmingCharacters(in: .whitespacesAndNewlines)
                : "Uživatel"
            saveAppleProfile(id: identity.userID, name: name, email: resolvedEmail)
            setLoggedIn(true, user: LocalUser(name: name, email: resolvedEmail))
        } catch AppleSignInError.cancelled {
            return
        } catch {
            authError = "Přihlášení přes Apple se nepovedlo. Zkus to znovu."
        }
    }

    func signInWithGoogle() async {
        guard !isBusy else { return }
        isBusy = true
        authError = nil
        defer { isBusy = false }
        guard FirebaseApp.app() != nil else {
            authError = "Google přihlášení teď není dostupné."
            return
        }
        do {
            let provider = OAuthProvider(providerID: .google)
            provider.scopes = ["email", "profile"]
            let result = try await Auth.auth().signIn(with: provider, uiDelegate: nil)
            let profile = result.user
            let email = (profile.email ?? "\(profile.uid)@google.skrbla")
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased()
            let display = profile.displayName?.trimmingCharacters(in: .whitespacesAndNewlines)
            let name = (display?.isEmpty == false)
                ? display!
                : (email.split(separator: "@").first.map(String.init) ?? "Uživatel")
            setLoggedIn(true, user: LocalUser(name: name, email: email))
        } catch {
            if Self.isGoogleCancellation(error) { return }
            authError = Self.googleMessage(error)
        }
    }

    private struct AppleProfile: Codable {
        var name: String
        var email: String
    }

    private func appleProfile(for id: String) -> AppleProfile? {
        guard let data = UserDefaults.standard.data(forKey: appleProfilesKey),
              let map = try? JSONDecoder().decode([String: AppleProfile].self, from: data) else { return nil }
        return map[id]
    }

    private func saveAppleProfile(id: String, name: String, email: String) {
        var map: [String: AppleProfile] = [:]
        if let data = UserDefaults.standard.data(forKey: appleProfilesKey),
           let stored = try? JSONDecoder().decode([String: AppleProfile].self, from: data) {
            map = stored
        }
        map[id] = AppleProfile(name: name, email: email)
        if let data = try? JSONEncoder().encode(map) {
            UserDefaults.standard.set(data, forKey: appleProfilesKey)
        }
    }

    private static func isGoogleCancellation(_ error: Error) -> Bool {
        let ns = error as NSError
        guard ns.domain == AuthErrors.domain else { return false }
        return AuthErrorCode(rawValue: ns.code) == .webContextCancelled
    }

    private static func googleMessage(_ error: Error) -> String {
        let ns = error as NSError
        guard ns.domain == AuthErrors.domain, let code = AuthErrorCode(rawValue: ns.code) else {
            return "Přihlášení přes Google se nepovedlo. Zkus to znovu."
        }
        switch code {
        case .networkError, .webNetworkRequestFailed:
            return "Zkontroluj připojení a zkus to znovu."
        case .operationNotAllowed:
            return "Google přihlášení zatím není v projektu zapnuté."
        case .webContextCancelled:
            return ""
        default:
            return "Přihlášení přes Google se nepovedlo. Zkus to znovu."
        }
    }
}
