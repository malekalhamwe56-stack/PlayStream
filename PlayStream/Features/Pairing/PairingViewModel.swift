//
//  PairingViewModel.swift
//  PlayStream
//

import Combine
import Foundation

final class PairingViewModel: ObservableObject {
    enum Phase: Equatable {
        case unavailable
        case ready
        case running
        case finished
        case failed(String)
    }

    let consoleID: UUID
    let capability: PairingCapability

    @Published private(set) var console: ConsoleProfile?
    @Published private(set) var phase: Phase = .ready
    @Published private(set) var stepStates: [PairingStepState] = []
    @Published private(set) var pairingState: ConsolePairingState = .unpaired
    @Published private(set) var isRunning = false
    /// What the person types, for an engine that needs it. Neither is saved
    /// until a registration succeeds, and the code is never saved.
    @Published var accountText = ""
    @Published var pinText = ""

    private let pairing: ConsolePairingService
    private let engine: PairingEngineProviding

    init(
        consoleID: UUID,
        consoleStore: ConsoleStore = AppServices.live.consoles,
        pairing: ConsolePairingService = AppServices.live.pairing,
        engine: PairingEngineProviding = AppServices.live.pairingEngine
    ) {
        self.consoleID = consoleID
        self.pairing = pairing
        self.engine = engine
        capability = engine.capability

        let profile = consoleStore.profile(withID: consoleID)
        console = profile

        pairing.refresh(consoleID: consoleID)
        pairingState = pairing.state(for: consoleID)

        if let profile {
            stepStates = engine.steps(for: profile).map { PairingStepState(step: $0) }
        }

        phase = capability.isAvailable ? .ready : .unavailable
    }

    var isAvailable: Bool {
        capability.isAvailable
    }

    var requiresInput: Bool {
        engine.requiresInput
    }

    private var input: PairingInput? {
        PairingInput(accountText: accountText, pinText: pinText)
    }

    /// Whether the button can start a handshake with what has been typed.
    var canStart: Bool {
        isAvailable && !isRunning && (!requiresInput || input != nil)
    }

    var credentialSummary: String? {
        switch pairingState {
        case .paired:
            return "This console has a registration saved in the Keychain."
        case .expired:
            return "The saved pairing has expired. Pair this console again to use it."
        case .unreadable:
            return "The saved pairing could not be read from the Keychain."
        case .unpaired:
            return nil
        }
    }

    /// Runs the engine's handshake. With no engine this never starts: the phase
    /// stays `unavailable` and nothing is reported as a step.
    @MainActor
    func start() async {
        guard capability.isAvailable, let console, !isRunning else { return }
        let input = self.input
        if engine.requiresInput, input == nil { return }

        isRunning = true
        defer { isRunning = false }

        phase = .running
        stepStates = stepStates.map { PairingStepState(step: $0.step) }

        do {
            let credential = try await engine.pair(console: console, input: input) { [weak self] progress in
                // An engine reports on the main queue so the steps update in order.
                self?.stepStates = progress.stepStates
            }
            try pairing.store(credential, for: consoleID)
            pinText = ""
            pairingState = pairing.state(for: consoleID)
            phase = .finished
        } catch {
            let message = (error as? LocalizedError)?.errorDescription
                ?? error.localizedDescription
            if let index = stepStates.firstIndex(where: { $0.status == .running }) {
                stepStates[index].status = .failed(message)
            }
            phase = .failed(message)
        }
    }

    func forget() {
        pairing.forget(consoleID: consoleID)
        pairingState = pairing.state(for: consoleID)
        if !isRunning {
            phase = capability.isAvailable ? .ready : .unavailable
        }
    }
}
