//
//  PairingCredentialStore.swift
//  PlayStream
//

import Foundation

protocol PairingCredentialStoring {
    func save(_ credential: PairingCredential, for consoleID: UUID) throws
    func credential(for consoleID: UUID) throws -> PairingCredential?
    func deleteCredential(for consoleID: UUID) throws
    func deleteAll() throws
}

/// Keeps a console's registration in the Keychain, one JSON item per console.
/// The item is encrypted by the system and nothing is written anywhere else, so
/// a console's entry can be deleted with the console itself.
struct KeychainPairingCredentialStore: PairingCredentialStoring {
    private let secrets: SecretStoring
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init(secrets: SecretStoring = KeychainSecretStore()) {
        self.secrets = secrets
        encoder.dateEncodingStrategy = .iso8601
        decoder.dateDecodingStrategy = .iso8601
    }

    func save(_ credential: PairingCredential, for consoleID: UUID) throws {
        do {
            let data = try encoder.encode(credential)
            try secrets.set(data, for: Self.key(for: consoleID))

            var identifiers = knownConsoleIDs()
            if !identifiers.contains(consoleID) {
                identifiers.append(consoleID)
                try storeKnownConsoleIDs(identifiers)
            }
        } catch let error as KeychainError {
            throw PairingError.keychainUnavailable(error.localizedDescription)
        } catch {
            throw PairingError.keychainUnavailable(error.localizedDescription)
        }
    }

    func credential(for consoleID: UUID) throws -> PairingCredential? {
        let data: Data?
        do {
            data = try secrets.data(for: Self.key(for: consoleID))
        } catch let error as KeychainError {
            throw PairingError.keychainUnavailable(error.localizedDescription)
        } catch {
            throw PairingError.keychainUnavailable(error.localizedDescription)
        }

        guard let data else { return nil }
        return try? decoder.decode(PairingCredential.self, from: data)
    }

    func deleteCredential(for consoleID: UUID) throws {
        do {
            try secrets.delete(Self.key(for: consoleID))
            let remaining = knownConsoleIDs().filter { $0 != consoleID }
            try storeKnownConsoleIDs(remaining)
        } catch let error as KeychainError {
            throw PairingError.keychainUnavailable(error.localizedDescription)
        } catch {
            throw PairingError.keychainUnavailable(error.localizedDescription)
        }
    }

    func deleteAll() throws {
        for consoleID in knownConsoleIDs() {
            try deleteCredential(for: consoleID)
        }
        do {
            try secrets.delete(Self.knownIDsKey)
        } catch let error as KeychainError {
            throw PairingError.keychainUnavailable(error.localizedDescription)
        } catch {
            throw PairingError.keychainUnavailable(error.localizedDescription)
        }
    }

    // MARK: - Internals

    private static let knownIDsKey = "known.consoles"

    private static func key(for consoleID: UUID) -> String {
        "console.\(consoleID.uuidString)"
    }

    private func knownConsoleIDs() -> [UUID] {
        guard let data = try? secrets.data(for: Self.knownIDsKey) else { return [] }
        return (try? decoder.decode([UUID].self, from: data)) ?? []
    }

    private func storeKnownConsoleIDs(_ identifiers: [UUID]) throws {
        if identifiers.isEmpty {
            try secrets.delete(Self.knownIDsKey)
            return
        }
        let data = try encoder.encode(identifiers)
        try secrets.set(data, for: Self.knownIDsKey)
    }
}
