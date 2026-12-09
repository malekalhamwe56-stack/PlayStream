//
//  PSNAccount.swift
//  PlayStream
//

import Foundation

/// The PlayStation Network account chiaki-ng's registration handshake needs.
///
/// Sony gives the account a numeric user id; the handshake sends that number as
/// the eight bytes its base64 form decodes to, so both are kept here and nothing
/// else: no password, no Sony token and no e-mail address.
struct PSNAccount: Codable, Equatable {
    /// Sony's own id for the account, in decimal, exactly as the sign-in returned it.
    var userID: String
    var signedInAt: Date
    /// The online name Sony answered with, when it sent one.
    var onlineName: String?

    /// The eight bytes the handshake sends, or nil when the id is not a number.
    var identifierBytes: Data? {
        guard let value = UInt64(userID) else { return nil }
        var little = value.littleEndian
        return withUnsafeBytes(of: &little) { Data($0) }
    }

    /// Those same eight bytes in base64, the form chiaki-ng prints.
    var accountIdentifier: String? {
        identifierBytes?.base64EncodedString()
    }

    /// What the screens show: the end of the identifier only, so the whole of it
    /// is never on screen.
    var maskedIdentifier: String {
        guard let identifier = accountIdentifier else {
            return "Identifier in the Keychain"
        }
        let unpadded = identifier.replacingOccurrences(of: "=", with: "")
        guard unpadded.count > 4 else { return "Identifier in the Keychain" }
        return "•••• \(unpadded.suffix(4))"
    }
}

enum PSNSignInError: LocalizedError, Equatable {
    /// Sony's answer, in the words the screen shows.
    case signInFailed(String)
    case rejected(String)
    case noCodeInLink
    case noAccountIdentifier
    case keychainUnavailable(String)
    case cancelled

    var errorDescription: String? {
        switch self {
        case .signInFailed(let detail):
            return "The sign-in did not finish: \(detail)"
        case .rejected(let detail):
            return "Sony did not complete the sign-in: \(detail)"
        case .noCodeInLink:
            return "That address has no sign-in code in it. Copy the address of the page Sony's sign-in ends on, then paste it here."
        case .noAccountIdentifier:
            return "Sony's answer carried no usable account identifier, so nothing was stored."
        case .keychainUnavailable(let detail):
            return "The account identifier could not be kept in the Keychain: \(detail)"
        case .cancelled:
            return "The sign-in was cancelled, so nothing was stored."
        }
    }
}

/// Where the account identifier is kept. The Keychain writes it with the same
/// protection as a console's registration key, so no backup carries it and
/// nothing else on the iPhone can read it.
protocol PSNAccountStoring {
    func account() throws -> PSNAccount?
    func save(_ account: PSNAccount) throws
    func delete() throws
}

struct KeychainPSNAccountStore: PSNAccountStoring {
    /// A service of its own, so the account identifier and a console's
    /// registration key are two separate items.
    static let service = "app.playstream.psn"

    private static let key = "psn.account"

    private let secrets: SecretStoring
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init(secrets: SecretStoring = KeychainSecretStore(service: KeychainPSNAccountStore.service)) {
        self.secrets = secrets
        encoder.dateEncodingStrategy = .iso8601
        decoder.dateDecodingStrategy = .iso8601
    }

    func account() throws -> PSNAccount? {
        let data: Data?
        do {
            data = try secrets.data(for: Self.key)
        } catch let error as KeychainError {
            throw PSNSignInError.keychainUnavailable(error.localizedDescription)
        } catch {
            throw PSNSignInError.keychainUnavailable(error.localizedDescription)
        }

        guard let data else { return nil }
        return try? decoder.decode(PSNAccount.self, from: data)
    }

    func save(_ account: PSNAccount) throws {
        do {
            try secrets.set(encoder.encode(account), for: Self.key)
        } catch let error as KeychainError {
            throw PSNSignInError.keychainUnavailable(error.localizedDescription)
        } catch {
            throw PSNSignInError.keychainUnavailable(error.localizedDescription)
        }
    }

    func delete() throws {
        do {
            try secrets.delete(Self.key)
        } catch let error as KeychainError {
            throw PSNSignInError.keychainUnavailable(error.localizedDescription)
        } catch {
            throw PSNSignInError.keychainUnavailable(error.localizedDescription)
        }
    }
}
