//
//  ConsoleProfile.swift
//  PlayStream
//

import Foundation

/// A console the user saved. It is stored on disk, never in iCloud, and holds no
/// account data: pairing credentials belong to a later milestone and to the Keychain.
struct ConsoleProfile: Identifiable, Codable, Hashable {
    /// The port Remote Play listens on for a console on the local network.
    static let defaultRemotePlayPort: UInt16 = 9295

    var id: UUID
    var name: String
    var model: ConsoleModel
    var host: String
    var remotePlayPort: UInt16
    var savedAt: Date
    /// Set only when a streaming session has actually been started. Probing a
    /// console is not a session, so this stays empty until streaming exists.
    var lastConnectedAt: Date?

    init(
        id: UUID = UUID(),
        name: String,
        model: ConsoleModel,
        host: String,
        remotePlayPort: UInt16 = ConsoleProfile.defaultRemotePlayPort,
        savedAt: Date = Date(),
        lastConnectedAt: Date? = nil
    ) {
        self.id = id
        self.name = name
        self.model = model
        self.host = host
        self.remotePlayPort = remotePlayPort
        self.savedAt = savedAt
        self.lastConnectedAt = lastConnectedAt
    }

    var addressLabel: String {
        "\(host):\(remotePlayPort)"
    }

    var lastConnectedLabel: String {
        guard let lastConnectedAt else { return "No session yet" }
        return Self.dateFormatter.string(from: lastConnectedAt)
    }

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }()
}
