//
//  SignInTests.swift
//  SkrblaTests
//

import AuthenticationServices
import Foundation
import Testing
@testable import Skrbla

struct SignInTests {
    /// Příklad z RFC 7636, stejný výpočet dělá server.
    @Test func challengeMatchesPKCE() {
        #expect(SignInSecret.challenge(for: "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk") == "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM")
        #expect(SignInSecret.hexHash(of: "abc") == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
        #expect(SignInSecret.random().count == 43)
        #expect(SignInSecret.random() != SignInSecret.random())
    }

    /// Vlastní schéma si může zaregistrovat i cizí aplikace, doménu ne.
    @Test func googleReturnsOnlyThroughOurDomain() {
        let callback = GoogleSignIn.callback(for: URL(string: "https://skrbla.cz/")!)
        #expect(callback.matchesURL(URL(string: "https://skrbla.cz/auth/app-return?ticket=1.2.a_b.c")!))
        #expect(!callback.matchesURL(URL(string: "com.hajecek.skrbla://auth?ticket=1.2.a_b.c")!))
        #expect(!callback.matchesURL(URL(string: "https://zlo.test/auth/app-return?ticket=1.2.a_b.c")!))
        #expect(!callback.matchesURL(URL(string: "https://skrbla.cz/auth/oauth?ticket=1.2.a_b.c")!))
    }

    /// Místní server bez HTTPS doménu ověřit neumí.
    @Test func localServerKeepsCustomScheme() {
        let callback = GoogleSignIn.callback(for: URL(string: "http://localhost/skrbla/")!)
        #expect(callback.matchesURL(URL(string: "com.hajecek.skrbla://auth?ticket=1.2.a_b.c")!))
    }

    /// Když iOS doménu neověří, hlásí to jako zrušení, jen k němu přidá důvod. Mlčet se u toho nesmí.
    @Test func tellsRefusalFromCancel() {
        let refused = [NSLocalizedFailureReasonErrorKey: "Application is not associated with domain skrbla.cz."]
        #expect(GoogleSignIn.reason(for: ASWebAuthenticationSessionError(.canceledLogin)) == .cancelled)
        #expect(GoogleSignIn.reason(for: ASWebAuthenticationSessionError(.canceledLogin, userInfo: refused)) == .failed)
        #expect(GoogleSignIn.reason(for: URLError(.timedOut)) == .failed)
        #expect(GoogleSignIn.reason(for: nil) == .failed)
    }

    @Test func readsTicketFromCallback() throws {
        #expect(try GoogleSignIn.ticket(from: URL(string: "https://skrbla.cz/auth/app-return?ticket=1.2.a_b.c")!) == "1.2.a_b.c")
    }

    @Test func showsServerMessage() {
        #expect(throws: ServerError(status: 401, code: "oauth_failed", message: "Účet není aktivní.")) {
            try GoogleSignIn.ticket(from: URL(string: "https://skrbla.cz/auth/app-return?error=%C3%9A%C4%8Det%20nen%C3%AD%20aktivn%C3%AD.")!)
        }
        #expect(throws: SignInError.failed) {
            try GoogleSignIn.ticket(from: URL(string: "https://skrbla.cz/auth/app-return")!)
        }
    }
}
