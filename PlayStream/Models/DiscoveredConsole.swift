//
//  DiscoveredConsole.swift
//  PlayStream
//

import Foundation

/// A console that answered on the local network. It only exists because a packet
/// arrived from it; nothing here is created speculatively.
struct DiscoveredConsole: Identifiable, Equatable {
    var host: String
    var remotePlayPort: UInt16
    var model: ConsoleModel
    /// The friendly name from the console's DIAL device description, when it answered one.
    var reportedName: String?
    var server: String?
    var locationURL: URL?
    var lastSeen: Date

    var id: String { host }

    var displayName: String {
        if let reportedName, !reportedName.isEmpty {
            return reportedName
        }
        return model.displayName
    }

    var subtitle: String {
        "\(model.shortName) · \(host)"
    }

    var lastSeenLabel: String {
        "Last seen \(Self.relativeFormatter.localizedString(for: lastSeen, relativeTo: Date()).lowercased())"
    }

    mutating func apply(_ description: DIALDeviceDescription) {
        if let friendlyName = description.friendlyName, !friendlyName.isEmpty {
            reportedName = friendlyName
        }
        let describedModel = description.model
        if describedModel != .unknown {
            model = describedModel
        }
    }

    private static let relativeFormatter: RelativeDateTimeFormatter = {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .full
        return formatter
    }()
}
