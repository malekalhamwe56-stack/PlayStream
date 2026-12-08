//
//  PairingCredential.swift
//  PlayStream
//

import Foundation

/// What a completed pairing leaves behind: the registration key the console
/// issued and the account data the engine needs to use it. It is only ever
/// created by an engine that performed a real handshake, and it is only ever
/// written to the Keychain.
struct PairingCredential: Codable, Equatable {
    /// Opaque bytes issued by the console. Never printed, never logged.
    var registrationKey: Data
    var accountIdentifier: String?
    var accountOnlineName: String?
    var consoleHost: String
    var issuedAt: Date
    /// Set when the engine knows the registration expires; the console then
    /// has to be paired again and no credential can be reused.
    var expiresAt: Date?

    func isExpired(at date: Date = Date()) -> Bool {
        guard let expiresAt else { return false }
        return expiresAt <= date
    }

    var redactedSummary: String {
        "Registration for \(consoleHost), issued \(Self.formatter.string(from: issuedAt))"
    }

    private static let formatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }()
}

extension PairingCredential: CustomStringConvertible {
    /// The registration key and account identifiers are deliberately left out so
    /// an accidental interpolation never prints a secret.
    var description: String {
        redactedSummary
    }
}
