//
//  AppLock.swift
//  PlayStream
//

import Foundation
import LocalAuthentication

/// Whether this iPhone can ask for Face ID or its passcode at all.
struct AppLockAvailability: Equatable {
    var isAvailable: Bool
    /// Said plainly when it cannot, instead of silently letting the app open.
    var reason: String?
}

struct AppLockResult: Equatable {
    var isUnlocked: Bool
    var message: String?
}

protocol AppLockAuthenticating {
    /// Whether Face ID or the passcode can be used. It never asks for either.
    func availability() -> AppLockAvailability

    /// Asks for Face ID, falling back to the passcode as iOS allows.
    func authenticate(reason: String) async -> AppLockResult
}

/// Where the app stands when it opens.
enum AppLockGate {
    enum State: Equatable {
        case unlocked
        case locked
        /// The check did not succeed, and the dashboard stays covered.
        case failed(String)
    }

    /// A lock that is off opens straight away. A lock that is on but cannot be
    /// checked says why rather than silently opening.
    static func stateWhenOpening(
        isEnabled: Bool,
        isAvailable: Bool,
        unavailableReason: String?
    ) -> State {
        guard isEnabled else { return .unlocked }
        guard isAvailable else {
            return .failed(unavailableReason ?? "This iPhone cannot check Face ID or a passcode.")
        }
        return .locked
    }
}

/// Asks iOS for Face ID, or for the passcode when Face ID is not available or
/// not enrolled.
///
/// The app stores only whether the lock is on. The check itself happens inside
/// iOS, and nothing about the person's face or passcode reaches PlayStream.
struct BiometricAppLock: AppLockAuthenticating {
    private var policy: LAPolicy {
        // Face ID with the passcode as the fallback iOS offers.
        .deviceOwnerAuthentication
    }

    func availability() -> AppLockAvailability {
        var error: NSError?
        let context = LAContext()

        guard context.canEvaluatePolicy(policy, error: &error) else {
            return AppLockAvailability(
                isAvailable: false,
                reason: reason(for: error)
            )
        }
        return AppLockAvailability(isAvailable: true, reason: nil)
    }

    func authenticate(reason: String) async -> AppLockResult {
        var error: NSError?
        let context = LAContext()

        guard context.canEvaluatePolicy(policy, error: &error) else {
            return AppLockResult(
                isUnlocked: false,
                message: self.reason(for: error)
            )
        }

        do {
            let isUnlocked = try await context.evaluatePolicy(
                policy,
                localizedReason: reason
            )
            return AppLockResult(
                isUnlocked: isUnlocked,
                message: isUnlocked ? nil : "The check did not succeed."
            )
        } catch let authError as LAError {
            return AppLockResult(
                isUnlocked: false,
                message: message(for: authError)
            )
        } catch {
            return AppLockResult(
                isUnlocked: false,
                message: error.localizedDescription
            )
        }
    }

    // MARK: - What iOS said

    private func reason(for error: NSError?) -> String {
        guard let error, let code = LAError.Code(rawValue: error.code) else {
            return "This iPhone cannot check Face ID or a passcode."
        }

        switch code {
        case .passcodeNotSet:
            return "This iPhone has no passcode set, so the lock cannot protect the app. Set a passcode in Settings first."
        case .biometryNotEnrolled:
            return "Face ID is not set up on this iPhone, and there is no passcode to fall back on. Set one up in Settings first."
        case .biometryNotAvailable:
            return "Face ID is not available on this iPhone, and there is no passcode to fall back on."
        case .biometryLockout:
            return "Face ID is locked out until the passcode is used. Open the app to try again."
        default:
            return "This iPhone cannot check Face ID or a passcode right now."
        }
    }

    private func message(for error: LAError) -> String {
        switch error.code {
        case .userCancel, .systemCancel, .appCancel:
            return "The check was cancelled, so PlayStream stays locked."
        case .authenticationFailed:
            return "Face ID did not recognise you, so PlayStream stays locked."
        case .userFallback:
            return "Enter the passcode on this iPhone to unlock PlayStream."
        case .passcodeNotSet:
            return "This iPhone has no passcode set, so the lock cannot protect the app."
        case .biometryLockout:
            return "Face ID is locked out. Use the passcode when iOS offers it, then try again."
        case .biometryNotEnrolled, .biometryNotAvailable:
            return "Face ID cannot check you on this iPhone right now. Use the passcode when iOS offers it."
        default:
            return "The check did not succeed, so PlayStream stays locked."
        }
    }
}
