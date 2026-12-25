//
//  ServerSessionTests.swift
//  SkrblaTests
//

import Foundation
import Testing
@testable import Skrbla

/// Vypršelé přihlášení. Platí i pro odhlášení, jinak by se o něm server nedozvěděl.
@MainActor
struct ServerSessionTests {
    @Test func expiredLoginIsRenewedAndTheCallRepeated() async throws {
        var used: [String] = []
        let answer = try await ServerSession.renewing("starý") { token in
            used.append(token)
            if token == "starý" { throw ServerError.signedOut }
            return "hotovo"
        } renew: {
            "čerstvý"
        }
        #expect(answer == "hotovo")
        #expect(used == ["starý", "čerstvý"])
    }

    /// Když server odmítne i čerstvé přihlášení, dál se nezkouší.
    @Test func loginIsRenewedOnlyOnce() async {
        var used: [String] = []
        await #expect(throws: ServerError.signedOut) {
            try await ServerSession.renewing("starý") { token in
                used.append(token)
                throw ServerError.signedOut
            } renew: {
                "čerstvý"
            }
        }
        #expect(used == ["starý", "čerstvý"])
    }

    @Test func otherFailuresDoNotRenewTheLogin() async {
        var renewals = 0
        await #expect(throws: ServerError.offline) {
            try await ServerSession.renewing("platný") { _ in
                throw ServerError.offline
            } renew: {
                renewals += 1
                return "čerstvý"
            }
        }
        #expect(renewals == 0)
    }
}
