//
//  GoogleSignIn.swift
//  Skrbla
//
//  Google účet ověří web Skrbly v okně prohlížeče. Aplikaci se vrátí jen krátkodobý lístek,
//  který server vymění za přihlášení tomu, kdo zná `verifier`.
//

import AuthenticationServices
import CryptoKit
import UIKit

struct GoogleTicket {
    var ticket: String
    var verifier: String
}

@MainActor
final class GoogleSignIn: NSObject, ASWebAuthenticationPresentationContextProviding {
    private static let callbackScheme = "com.hajecek.skrbla"
    private var session: ASWebAuthenticationSession?

    func signIn() async throws -> GoogleTicket {
        let verifier = SignInSecret.random()
        let url = ServerConfig.siteURL.appending(path: "auth/app")
            .appending(queryItems: [URLQueryItem(name: "challenge", value: SignInSecret.challenge(for: verifier))])
        defer { session = nil }
        let callback: URL = try await withCheckedThrowingContinuation { continuation in
            let session = ASWebAuthenticationSession(url: url, callback: .customScheme(Self.callbackScheme)) { @Sendable url, error in
                if let url {
                    continuation.resume(returning: url)
                } else if (error as? ASWebAuthenticationSessionError)?.code == .canceledLogin {
                    continuation.resume(throwing: SignInError.cancelled)
                } else {
                    continuation.resume(throwing: SignInError.failed)
                }
            }
            session.presentationContextProvider = self
            self.session = session
            guard session.canStart else { return continuation.resume(throwing: SignInError.failed) }
            session.start()
        }
        return GoogleTicket(ticket: try Self.ticket(from: callback), verifier: verifier)
    }

    nonisolated static func ticket(from callback: URL) throws -> String {
        let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
        if let ticket = items.first(where: { $0.name == "ticket" })?.value, !ticket.isEmpty { return ticket }
        if let message = items.first(where: { $0.name == "error" })?.value, !message.isEmpty {
            throw ServerError(status: 401, code: "oauth_failed", message: message)
        }
        throw SignInError.failed
    }

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        .signIn
    }
}

enum SignInError: Error {
    case cancelled
    case failed
}

/// Náhodné hodnoty, které přihlášení svážou s tímhle telefonem.
enum SignInSecret {
    static func random() -> String {
        base64URL(SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) })
    }

    static func challenge(for verifier: String) -> String {
        base64URL(Data(SHA256.hash(data: Data(verifier.utf8))))
    }

    static func hexHash(of value: String) -> String {
        SHA256.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    private static func base64URL(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

extension ASPresentationAnchor {
    /// Okno, nad kterým se ukáže přihlášení.
    @MainActor static var signIn: ASPresentationAnchor {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let window = scenes
            .filter { $0.activationState == .foregroundActive }
            .flatMap(\.windows)
            .first(where: \.isKeyWindow)
        return window ?? ASPresentationAnchor()
    }
}
