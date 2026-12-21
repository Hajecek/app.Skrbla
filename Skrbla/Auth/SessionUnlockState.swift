//
//  SessionUnlockState.swift
//  Skrbla
//

import Foundation
import SwiftUI

final class SessionUnlockState: ObservableObject {
    @Published private(set) var isUnlocked: Bool = false
    /// Obsah se smí ukázat až po ověření. Po odhlášení není co chránit, takže další přihlášení
    /// nenarazí na zámek ani na okamžik, než se zavolá `unlock()`.
    @Published private(set) var needsVerification: Bool = true

    func unlock() {
        needsVerification = false
        isUnlocked = true
    }

    func lock(needsVerification: Bool) {
        self.needsVerification = needsVerification
        isUnlocked = false
    }
}

private struct SessionUnlockedKey: EnvironmentKey {
    static let defaultValue: Bool = true
}

/// Přes obsah je ještě úvodní obrazovka nebo zámek.
private struct LaunchCoverShownKey: EnvironmentKey {
    static let defaultValue: Bool = false
}

extension EnvironmentValues {
    var launchCoverShown: Bool {
        get { self[LaunchCoverShownKey.self] }
        set { self[LaunchCoverShownKey.self] = newValue }
    }

    var sessionUnlocked: Bool {
        get { self[SessionUnlockedKey.self] }
        set { self[SessionUnlockedKey.self] = newValue }
    }
}
