//
//  LoginProtectionTests.swift
//  SkrblaTests
//

import Testing
@testable import Skrbla

/// Potvrzování v telefonu jde přepnout jen s heslem.
@MainActor
final class LoginProtectionTests {
    private var sent: [(method: String, password: String?)] = []
    private var isOwner = true
    private var problem: ServerError?

    private lazy var protection = LoginProtection(
        send: { [unowned self] method, body in
            sent.append((method, body["password"]))
            if let problem { throw problem }
            return method == "POST" ? "K7QM-3XWA-9TRB" : nil
        },
        isOwner: { [unowned self] in isOwner }
    )

    @Test func passwordGoesWithEveryChange() async {
        await protection.apply(.on, password: "tajne")
        #expect(protection.isOn)
        #expect(protection.recoveryCode == "K7QM-3XWA-9TRB")
        await protection.apply(.newCode, password: "tajne")
        #expect(protection.isOn)
        await protection.apply(.off, password: "tajne")
        #expect(!protection.isOn)
        #expect(protection.recoveryCode == nil)
        #expect(sent.map(\.method) == ["POST", "POST", "DELETE"])
        #expect(sent.map(\.password) == ["tajne", "tajne", "tajne"])
    }

    @Test func wrongPasswordChangesNothingAndSaysWhy() async {
        problem = ServerError(status: 422, code: "wrong_password", message: "Současné heslo nesedí.")
        await protection.apply(.on, password: "hadam")
        #expect(!protection.isOn)
        #expect(protection.recoveryCode == nil)
        #expect(protection.failure == "Současné heslo nesedí.")
    }

    @Test func emptyPasswordIsNotSent() async {
        await protection.apply(.on, password: "")
        #expect(sent.isEmpty)
        #expect(!protection.isOn)
        #expect(protection.failure != nil)
    }

    @Test func strangerWithTheirHandsOnThePhoneSwitchesNothing() async {
        isOwner = false
        await protection.apply(.off, password: "tajne")
        #expect(sent.isEmpty)
        #expect(protection.failure == nil)
    }
}
