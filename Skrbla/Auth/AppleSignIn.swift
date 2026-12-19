//
//  AppleSignIn.swift
//  Skrbla
//

import AuthenticationServices
import UIKit

struct AppleIdentity {
    var userID: String
    var email: String?
    var fullName: String?
}

enum AppleSignInError: Error {
    case cancelled
    case failed
}

@MainActor
final class AppleSignIn: NSObject, ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding {
    private var continuation: CheckedContinuation<AppleIdentity, Error>?
    private var controller: ASAuthorizationController?

    func signIn() async throws -> AppleIdentity {
        guard continuation == nil else { throw AppleSignInError.failed }
        return try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
            let request = ASAuthorizationAppleIDProvider().createRequest()
            request.requestedScopes = [.fullName, .email]
            let controller = ASAuthorizationController(authorizationRequests: [request])
            self.controller = controller
            controller.delegate = self
            controller.presentationContextProvider = self
            controller.performRequests()
        }
    }

    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let window = scenes
            .filter { $0.activationState == .foregroundActive }
            .flatMap(\.windows)
            .first(where: \.isKeyWindow)
        return window ?? ASPresentationAnchor()
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization) {
        guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential else {
            finish(.failure(AppleSignInError.failed))
            return
        }
        let name = [credential.fullName?.givenName, credential.fullName?.familyName]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        finish(.success(AppleIdentity(
            userID: credential.user,
            email: credential.email,
            fullName: name.isEmpty ? nil : name
        )))
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        if let failure = error as? ASAuthorizationError, failure.code == .canceled {
            finish(.failure(AppleSignInError.cancelled))
        } else {
            finish(.failure(AppleSignInError.failed))
        }
    }

    private func finish(_ result: Result<AppleIdentity, Error>) {
        continuation?.resume(with: result)
        continuation = nil
        controller = nil
    }
}
