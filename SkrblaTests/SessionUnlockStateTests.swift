//
//  SessionUnlockStateTests.swift
//  SkrblaTests
//

import Testing
@testable import Skrbla

struct SessionUnlockStateTests {

    @Test func coldStartNeedsVerification() {
        let state = SessionUnlockState()
        #expect(state.needsVerification)
        #expect(!state.isUnlocked)
    }

    /// Mezi přihlášením a `unlock()` se obrazovka stihne překreslit, zámek v ní být nesmí.
    @Test func signedOutSessionNeedsNoVerification() {
        let state = SessionUnlockState()
        state.unlock()
        state.lock(needsVerification: false)
        #expect(!state.needsVerification)
        #expect(!state.isUnlocked)
    }

    @Test func returnFromBackgroundNeedsVerificationUntilUnlocked() {
        let state = SessionUnlockState()
        state.unlock()
        state.lock(needsVerification: true)
        #expect(state.needsVerification)
        state.unlock()
        #expect(!state.needsVerification)
        #expect(state.isUnlocked)
    }
}
