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
    /// The eight digits the console shows while it waits to be linked.
    @Published var code: String = ""
    /// Set when a sign-in is open, so the sheet can show it.
    @Published var showingSignIn = false

    private let pairing: ConsolePairingService
    private let engine: PairingEngineProviding
    private let psn: PSNAccountService
    private var cancellables: Set<AnyCancellable> = []

    init(
        consoleID: UUID,
        consoleStore: ConsoleStore = AppServices.live.consoles,
        pairing: ConsolePairingService = AppServices.live.pairing,
        engine: PairingEngineProviding = AppServices.live.pairingEngine,
        psn: PSNAccountService = AppServices.live.psn
    ) {
        self.consoleID = consoleID
        self.pairing = pairing
        self.engine = engine
        self.psn = psn
        capability = engine.capability

        let profile = consoleStore.profile(withID: consoleID)
        console = profile

        pairing.refresh(consoleID: consoleID)
        pairingState = pairing.state(for: consoleID)

        if let profile {
            stepStates = engine.steps(for: profile).map { PairingStepState(step: $0) }
        }

        phase = capability.isAvailable ? .ready : .unavailable

        // The sheet follows the sign-in: an account signed in while it is open is
        // the one the handshake will use.
        psn.objectWillChange
            .sink { [weak self] _ in
                self?.objectWillChange.send()
            }
            .store(in: &cancellables)
    }

    var isAvailable: Bool {
        capability.isAvailable
    }

    var isSignedIn: Bool {
        psn.account != nil
    }

    var accountSummary: String {
        psn.summary
    }

    /// A pairing can only start with an account and eight digits: neither is
    /// guessed, and a half-typed code is never sent.
    var canStart: Bool {
        isAvailable && isSignedIn && isCodeComplete
    }

    var isCodeComplete: Bool {
        code.count == 8 && code.allSatisfy { $0.isNumber }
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

    /// Runs the engine's handshake with the account signed in and the digits the
    /// console shows. With no engine this never starts: the phase stays
    /// `unavailable` and nothing is reported as a step.
    func start() async {
        guard capability.isAvailable, let console, !isRunning else { return }

        let request = PairingRequest(console: console, code: code, account: psn.account)

        guard request.account != nil else {
            phase = .failed(PairingError.signInRequired.errorDescription ?? "Sign in first.")
            return
        }

        guard request.pin != nil else {
            phase = .failed(PairingError.invalidCode.errorDescription ?? "The code is not eight digits.")
            return
        }

        isRunning = true
        defer { isRunning = false }

        phase = .running
        stepStates = stepStates.map { PairingStepState(step: $0.step) }

        do {
            let credential = try await engine.pair(request) { [weak self] progress in
                // An engine reports on the main queue so the steps update in order.
                self?.stepStates = progress.stepStates
            }
            try pairing.store(credential, for: consoleID)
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
