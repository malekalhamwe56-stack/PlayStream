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
        console: ConsoleProfile,
        onProgress: @escaping (PairingProgress) -> Void
    ) async throws -> PairingCredential

    /// True when the handshake needs the account ID and the console's code.
    var requiresInput: Bool { get }

    func pair(
        console: ConsoleProfile,
        input: PairingInput?,
        onProgress: @escaping (PairingProgress) -> Void
    ) async throws -> PairingCredential
}

/// An engine that needs nothing typed only has to implement the short form.
extension PairingEngineProviding {
    var requiresInput: Bool { false }

    func pair(
        console: ConsoleProfile,
        input: PairingInput?,
        onProgress: @escaping (PairingProgress) -> Void
    ) async throws -> PairingCredential {
        try await pair(console: console, onProgress: onProgress)
    }
}

/// The engine this build ships with: none.
struct UnavailablePairingEngine: PairingEngineProviding {
    var capability: PairingCapability { .unavailable }

    func steps(for console: ConsoleProfile) -> [PairingStep] {
        []
    }

    func pair(
        console: ConsoleProfile,
        onProgress: @escaping (PairingProgress) -> Void
    ) async throws -> PairingCredential {
        throw PairingError.engineUnavailable(
            "No console engine is linked into this build, so the registration handshake cannot run. Nothing was sent to \(console.name)."
        )
    }
}
