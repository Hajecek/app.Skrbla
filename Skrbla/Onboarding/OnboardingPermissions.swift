//
//  OnboardingPermissions.swift
//  Skrbla
//
//  Oprávnění, o která si aplikace řekne v úvodu. Dotaz vždycky ukazuje systém.
//

import AVFoundation
import LocalAuthentication
import Speech
import UserNotifications

enum OnboardingPermission: CaseIterable {
    case camera, notifications
    /// Mikrofon a přepis řeči, SAI potřebuje obojí.
    case voice
    case faceID
}

enum PermissionState: Equatable {
    /// Systém se ještě neptal, okno se ukáže.
    case unknown
    case granted
    /// Zakázané. Vrátit to jde jen v Nastavení, systém se podruhé nezeptá.
    case denied
    /// Zařízení to neumí nebo o tom rozhoduje někdo jiný.
    case unavailable
}

enum PermissionAnswer: Equatable {
    case granted, denied
    /// Okno se zavřelo bez odpovědi, jde to zkusit znovu.
    case dismissed
    /// Ověření obličeje nevyšlo.
    case failed
}

/// Kdo zná stav oprávnění a umí o ně požádat. Testy si dosadí vlastní.
struct PermissionDesk {
    var state: @MainActor (OnboardingPermission) async -> PermissionState
    var ask: @MainActor (OnboardingPermission) async -> PermissionAnswer
    /// Čím se aplikace odemyká.
    var method: @MainActor () -> DeviceUnlock.Method = { DeviceUnlock.currentMethod() }
}

extension PermissionDesk {
    /// Na nic se neptá, než obrazovka dosadí skutečná oprávnění.
    static let closed = PermissionDesk(state: { _ in .unavailable }, ask: { _ in .denied }, method: { .none })

    /// Skutečná oprávnění telefonu.
    static func live(_ appDelegate: AppDelegate) -> PermissionDesk {
        PermissionDesk(state: { permission in
            let state = await currentState(permission)
            // Vypnuté přepínačem v Nastavení Skrbly: systém je povoluje, ale nic nepřijde.
            guard permission == .notifications, state == .granted else { return state }
            return appDelegate.wantsNotifications ? .granted : .unavailable
        }) { permission in
            switch permission {
            case .camera:
                return await AVCaptureDevice.requestAccess(for: .video) ? .granted : .denied
            case .notifications:
                return await appDelegate.setNotifications(true) == .on ? .granted : .denied
            case .voice:
                return await VoiceRecorder.requestAccess() == nil ? .granted : .denied
            case .faceID:
                return await recognizeOwner()
            }
        }
    }

    @MainActor
    private static func currentState(_ permission: OnboardingPermission) async -> PermissionState {
        switch permission {
        case .camera:
            switch AVCaptureDevice.authorizationStatus(for: .video) {
            case .notDetermined: return .unknown
            case .authorized: return .granted
            case .denied: return .denied
            default: return .unavailable
            }
        case .notifications:
            switch await UNUserNotificationCenter.current().notificationSettings().authorizationStatus {
            case .notDetermined: return .unknown
            case .denied: return .denied
            default: return .granted
            }
        case .voice:
            let speech = SFSpeechRecognizer.authorizationStatus(), microphone = AVAudioApplication.shared.recordPermission
            if speech == .denied || microphone == .denied { return .denied }
            if speech == .restricted { return .unavailable }
            return VoiceRecorder.isAuthorized ? .granted : .unknown
        case .faceID:
            // Jestli už Skrbla Face ID smí používat, systém předem neřekne.
            guard !DeviceUnlock.currentMethod().isBiometric else { return .unknown }
            let context = LAContext()
            var error: NSError?
            context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error)
            let isForbidden = error?.code == LAError.biometryNotAvailable.rawValue && context.biometryType != .none
            return isForbidden ? .denied : .unavailable
        }
    }

    @MainActor
    private static func recognizeOwner() async -> PermissionAnswer {
        switch await DeviceUnlock.authenticate(with: DeviceUnlock.currentMethod()) {
        case .success: return .granted
        case .cancelled, .interrupted: return .dismissed
        case .wantsPasscode: return await DeviceUnlock.authenticate(with: .passcode) == .success ? .granted : .dismissed
        // Po zákazu v systémovém okně biometrie z nabídky zmizí.
        case .failed: return DeviceUnlock.currentMethod().isBiometric ? .failed : .denied
        }
    }
}
