//
//  OwnerCheck.swift
//  Skrbla
//
//  Ověření majitele uvnitř odemčené aplikace, než třeba pustí někoho na web.
//

import UIKit

@MainActor @Observable
final class OwnerCheck {
    static let shared = OwnerCheck()

    /// Kdo aplikaci právě odemkl, neověřuje se hned podruhé.
    private static let validity: TimeInterval = 60

    /// Výzva Face ID přepne aplikaci na inactive. Kryt obsahu by přes ni jen problikl.
    private(set) var isRunning = false
    @ObservationIgnored private var verifiedAt: Date?

    func passed(at date: Date = .now) { verifiedAt = date }

    func forget() { verifiedAt = nil }

    func isFresh(at date: Date = .now) -> Bool {
        guard let verifiedAt else { return false }
        return (0..<Self.validity).contains(date.timeIntervalSince(verifiedAt))
    }

    /// `false` = nepoznali jsme ho, nebo si to rozmyslel.
    func confirm() async -> Bool {
        if isFresh() { return true }
        guard !isRunning else { return false }
        isRunning = true
        defer { isRunning = false }
        let reason = "Potvrď, že jsi to ty."
        var outcome = await DeviceUnlock.authenticate(with: DeviceUnlock.currentMethod(), reason: reason)
        if outcome == .wantsPasscode { outcome = await DeviceUnlock.authenticate(with: .passcode, reason: reason) }
        // Po ověření zůstane aplikace ještě chvíli inactive.
        for _ in 0..<40 where UIApplication.shared.applicationState == .inactive {
            try? await Task.sleep(for: .milliseconds(25))
        }
        guard outcome == .success else { return false }
        passed()
        return true
    }
}
