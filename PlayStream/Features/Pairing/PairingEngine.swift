//
//  PairingEngine.swift
//  PlayStream
//

import Foundation

struct PairingStep: Identifiable, Equatable {
    let id: String
    let title: String

    init(id: String, title: String) {
        self.id = id
        self.title = title
    }
}

enum PairingStepStatus: Equatable {
    case pending
    case running
    case succeeded
    case failed(String)
    case skipped(String)
}

struct PairingStepState: Identifiable, Equatable {
    let step: PairingStep
    var status: PairingStepStatus = .pending

    var id: String { step.id }
}

struct PairingProgress: Equatable {
    var stepStates: [PairingStepState]
}

/// What a handshake needs before it starts: the eight digits the console shows
/// and the account identifier Sony's sign-in left in the Keychain.
struct PairingRequest: Equatable {
    var console: ConsoleProfile
    /// The eight digits the console displays while it waits to be linked.
    var code: String
    /// Nil until a PlayStation Network account is signed in on this iPhone.
    var account: PSNAccount?

    /// The digits as the handshake takes them, and nil unless there are exactly
    /// eight of them, so a half-typed code is never sent.
    var pin: UInt32? {
        guard code.count == 8,
              code.allSatisfy({ $0.isNumber }),
              let value = UInt32(code)
        else {
            return nil
        }
        return value
    }
}

/// The seam a console engine sits behind.
///
/// The app never performs a registration itself: it asks the engine for its
/// capability, for the steps it will report, and then for the credential. An
/// engine with no capability reports no steps, so the app has nothing to draw
/// and nothing to pretend.
protocol PairingEngineProviding {
    var capability: PairingCapability { get }

    func steps(for console: ConsoleProfile) -> [PairingStep]

    func pair(
        _ request: PairingRequest,
        onProgress: @escaping (PairingProgress) -> Void
    ) async throws -> PairingCredential
}

/// The engine this build ships with: none.
struct UnavailablePairingEngine: PairingEngineProviding {
    var capability: PairingCapability { .unavailable }

    func steps(for console: ConsoleProfile) -> [PairingStep] {
        []
    }

    func pair(
        _ request: PairingRequest,
        onProgress: @escaping (PairingProgress) -> Void
    ) async throws -> PairingCredential {
        throw PairingError.engineUnavailable(
            "No console engine is linked into this build, so the registration handshake cannot run. Nothing was sent to \(request.console.name)."
        )
    }
}
