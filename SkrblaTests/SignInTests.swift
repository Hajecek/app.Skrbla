//
//  SignInTests.swift
//  SkrblaTests
//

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

    @Test func readsTicketFromCallback() throws {
        #expect(try GoogleSignIn.ticket(from: URL(string: "com.hajecek.skrbla://auth?ticket=1.2.a_b.c")!) == "1.2.a_b.c")
    }

    @Test func showsServerMessage() {
        #expect(throws: ServerError(status: 401, code: "oauth_failed", message: "Účet není aktivní.")) {
            try GoogleSignIn.ticket(from: URL(string: "com.hajecek.skrbla://auth?error=%C3%9A%C4%8Det%20nen%C3%AD%20aktivn%C3%AD.")!)
        }
        #expect(throws: SignInError.failed) {
            try GoogleSignIn.ticket(from: URL(string: "com.hajecek.skrbla://auth")!)
        }
    }
}
