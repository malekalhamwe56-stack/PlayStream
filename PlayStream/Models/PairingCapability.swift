//
//  PairingCapability.swift
//  PlayStream
//

import Foundation

/// What this build can actually do about pairing. It is reported by the engine,
/// never guessed by a screen, and a build without an engine says so plainly.
struct PairingCapability: Equatable {
    enum Status: Equatable {
        case available
        case unavailable
    }

    var status: Status
    var headline: String
    var summary: String
    var reasons: [String]

    var isAvailable: Bool {
        status == .available
    }

    /// The honest state of this build: the engine can run the handshake, and the
    /// account identifier it needs comes from the PlayStation Network sign-in.
    static let unavailable = PairingCapability(
        status: .unavailable,
        headline: "Pairing is not available in this build",
        summary: "Pairing a console needs a console engine to run the registration the console expects. This build cannot run it yet, so it cannot pair.",
        reasons: [
            "A PlayStation console has never documented how a new client registers: the handshake is a console-specific exchange that Sony has not published.",
            "The engine that can run it, chiaki-ng, is not linked into this build, so there is nothing to send the console's registration request with.",
            "So no registration step ran, nothing was sent to your console, and nothing on it was changed."
        ]
    )

    static func available(engineName: String) -> PairingCapability {
        PairingCapability(
            status: .available,
            headline: "Pairing is available",
            summary: "\(engineName) is linked into this build and runs the console's registration handshake.",
            reasons: []
        )
    }
}

enum PairingError: LocalizedError, Equatable {
    case engineUnavailable(String)
    case consoleUnreachable(String)
    case registrationRejected(String)
    case credentialsExpired
    case keychainUnavailable(String)
    case cancelled
    case signInRequired
    case invalidCode

    var errorDescription: String? {
        switch self {
        case .engineUnavailable(let detail):
            return detail
        case .consoleUnreachable(let detail):
            return detail
        case .registrationRejected(let detail):
            return "The console rejected the registration: \(detail)"
        case .credentialsExpired:
            return "The saved pairing has expired. Pair this console again."
        case .keychainUnavailable(let detail):
            return "The pairing data could not be written to the Keychain: \(detail)"
        case .cancelled:
            return "Pairing was cancelled."
        case .signInRequired:
            return "No PlayStation Network account is signed in on this iPhone, so the console has nothing to register against. Sign in under Settings › PlayStation Network, then pair again."
        case .invalidCode:
            return "The code has to be the eight digits the console shows while it waits to be linked."
        }
    }
}
