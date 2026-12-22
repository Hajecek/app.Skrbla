//
//  AppleSignIn.swift
//  Skrbla
//

import AuthenticationServices
import UIKit

struct AppleIdentity {
    var userID: String
    /// Token pro server, podepsaný Applem.
    var token: String
    var nonce: String
    /// Jméno Apple pošle jen při úplně prvním přihlášení.
    var givenName: String
    var familyName: String
}

@MainActor
final class AppleSignIn: NSObject, ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding {
    private var continuation: CheckedContinuation<AppleIdentity, Error>?
    private var controller: ASAuthorizationController?
    private var nonce = ""

    func signIn() async throws -> AppleIdentity {
        guard continuation == nil else { throw SignInError.failed }
        nonce = SignInSecret.random()
        return try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
            let request = ASAuthorizationAppleIDProvider().createRequest()
            request.requestedScopes = [.fullName, .email]
            request.nonce = SignInSecret.hexHash(of: nonce)
            let controller = ASAuthorizationController(authorizationRequests: [request])
            self.controller = controller
            controller.delegate = self
            controller.presentationContextProvider = self
            controller.performRequests()
        }
    }

    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        .signIn
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization) {
        guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
              let token = credential.identityToken.flatMap({ String(data: $0, encoding: .utf8) }) else {
            finish(.failure(SignInError.failed))
            return
        }
        finish(.success(AppleIdentity(
            userID: credential.user,
            token: token,
            nonce: nonce,
            givenName: credential.fullName?.givenName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
            familyName: credential.fullName?.familyName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        )))
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        if let failure = error as? ASAuthorizationError, failure.code == .canceled {
            finish(.failure(SignInError.cancelled))
        } else {
            finish(.failure(SignInError.failed))
        }
    }

    private func finish(_ result: Result<AppleIdentity, Error>) {
        continuation?.resume(with: result)
        continuation = nil
        controller = nil
    }
}
