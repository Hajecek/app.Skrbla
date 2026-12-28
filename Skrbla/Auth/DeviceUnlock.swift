//
//  DeviceUnlock.swift
//  Skrbla
//
//  Ověření majitele zařízení pro zámek aplikace: Face ID, Touch ID nebo kód.
//

import LocalAuthentication

enum DeviceUnlock {
    /// Čím se dá zařízení právě teď odemknout.
    enum Method: Equatable {
        case faceID, touchID, opticID
        /// Biometrie chybí nebo je zablokovaná, zbývá kód zařízení.
        case passcode
        /// Zařízení nemá ani kód, není čím ověřovat.
        case none

        var isBiometric: Bool { self == .faceID || self == .touchID || self == .opticID }

        var name: String {
            switch self {
            case .faceID: "Face ID"
            case .touchID: "Touch ID"
            case .opticID: "Optic ID"
            case .passcode, .none: "kód"
            }
        }

        var symbol: String {
            switch self {
            case .faceID: "faceid"
            case .touchID: "touchid"
            case .opticID: "opticid"
            case .passcode, .none: "lock.open"
            }
        }
    }

    enum Outcome: Equatable {
        case success
        /// Uživatel dialog zavřel, není co hlásit.
        case cancelled
        /// Dialog zavřel systém, třeba protože aplikace ještě nebyla v popředí.
        case interrupted
        /// V dialogu biometrie zvolil kód.
        case wantsPasscode
        case failed(String)
    }

    static func currentMethod() -> Method {
        let context = LAContext()
        if context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil) {
            switch context.biometryType {
            case .faceID: return .faceID
            case .touchID: return .touchID
            case .opticID: return .opticID
            default: break
            }
        }
        return context.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) ? .passcode : .none
    }

    static func authenticate(with method: Method, reason: String = "Odemkněte Skrblu.") async -> Outcome {
        guard method != .none else { return .success }
        let context = LAContext()
        context.localizedFallbackTitle = "Použít kód"
        context.localizedCancelTitle = "Zrušit"
        let policy: LAPolicy = method.isBiometric ? .deviceOwnerAuthenticationWithBiometrics : .deviceOwnerAuthentication
        do {
            let ok = try await context.evaluatePolicy(policy, localizedReason: reason)
            return ok ? .success : .failed("Ověření se nepovedlo. Zkuste to znovu.")
        } catch let error as LAError {
            switch error.code {
            case .userCancel:
                return .cancelled
            case .systemCancel, .appCancel, .notInteractive:
                return .interrupted
            case .userFallback:
                return .wantsPasscode
            case .biometryLockout:
                return .failed("\(method.name) je zablokované. Odemkněte kódem zařízení.")
            case .authenticationFailed:
                return .failed("\(method.name) vás nepoznalo. Zkuste to znovu.")
            default:
                return .failed("Ověření se nepovedlo. Zkuste to znovu.")
            }
        } catch {
            return .failed("Ověření se nepovedlo. Zkuste to znovu.")
        }
    }
}
