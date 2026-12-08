//
//  ConsolePairingService.swift
//  PlayStream
//

import Combine
import Foundation

/// What the app knows about a console's pairing, read from the Keychain: it is
/// never assumed, so a console shows as paired only when a registration exists.
enum ConsolePairingState: Equatable {
    case unpaired
    case paired(expiresAt: Date?)
    case expired(pairedAt: Date)
    case unreadable(String)

    var isPaired: Bool {
        if case .paired = self { return true }
        return false
    }

    var needsPairing: Bool {
        switch self {
        case .unpaired, .expired: return true
        case .paired, .unreadable: return false
        }
    }
}

final class ConsolePairingService: ObservableObject {
    @Published private(set) var states: [UUID: ConsolePairingState] = [:]
    /// A Keychain problem, in words the user can act on.
    @Published private(set) var lastFailure: String?

    let capability: PairingCapability

    private let credentials: PairingCredentialStoring

    init(
        credentials: PairingCredentialStoring = KeychainPairingCredentialStore(),
        engine: PairingEngineProviding
    ) {
        self.credentials = credentials
        capability = engine.capability
    }

    func state(for consoleID: UUID) -> ConsolePairingState {
        states[consoleID] ?? .unpaired
    }

    /// Reads the console's registration from the Keychain and records what it is:
    /// paired, expired, unpaired or unreadable.
    func refresh(consoleID: UUID) {
        do {
            guard let credential = try credentials.credential(for: consoleID) else {
                states[consoleID] = .unpaired
                return
            }
            if credential.isExpired() {
                states[consoleID] = .expired(pairedAt: credential.issuedAt)
            } else {
                states[consoleID] = .paired(expiresAt: credential.expiresAt)
            }
        } catch {
            let message = (error as? LocalizedError)?.errorDescription
                ?? "The saved pairing could not be read from the Keychain."
            lastFailure = message
            states[consoleID] = .unreadable(message)
        }
    }

    /// Writes a credential the engine actually obtained. A credential is never
    /// created here, so nothing can be stored without a completed handshake.
    func store(_ credential: PairingCredential, for consoleID: UUID) throws {
        do {
            try credentials.save(credential, for: consoleID)
            lastFailure = nil
            refresh(consoleID: consoleID)
        } catch {
            let message = (error as? LocalizedError)?.errorDescription
                ?? "The pairing data could not be written to the Keychain."
            lastFailure = message
            throw error
        }
    }

    /// Deletes the console's registration and returns it to unpaired.
    func forget(consoleID: UUID) {
        do {
            try credentials.deleteCredential(for: consoleID)
            lastFailure = nil
            states[consoleID] = .unpaired
        } catch {
            let message = (error as? LocalizedError)?.errorDescription
                ?? "The saved pairing could not be deleted from the Keychain."
            lastFailure = message
            states[consoleID] = .unreadable(message)
        }
    }

    func clearFailure() {
        lastFailure = nil
    }
}
