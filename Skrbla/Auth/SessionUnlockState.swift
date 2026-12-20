//
//  SessionUnlockState.swift
//  Skrbla
//

import Foundation
import SwiftUI

final class SessionUnlockState: ObservableObject {
    @Published private(set) var isUnlocked: Bool = false

    func unlock() {
        isUnlocked = true
    }

    func lock() {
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
