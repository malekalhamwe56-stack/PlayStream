//
//  DeepLink.swift
//  PlayStream
//

import Foundation

/// The links the app answers to from its widget.
enum DeepLink: Equatable {
    /// A tap on the widget's status opens PlayStream on that console.
    case consoleDetails(UUID)

    static let scheme = "playstream"
    static let host = "console"

    /// playstream://console/<uuid>
    static func parse(_ url: URL) -> DeepLink? {
        guard url.scheme?.lowercased() == scheme,
              url.host?.lowercased() == host
        else {
            return nil
        }

        guard let identifier = url.pathComponents.last(where: { !$0.isEmpty && $0 != "/" }),
              let consoleID = UUID(uuidString: identifier)
        else {
            return nil
        }
        return .consoleDetails(consoleID)
    }

    static func url(for consoleID: UUID) -> URL? {
        URL(string: "\(scheme)://\(host)/\(consoleID.uuidString)")
    }
}

extension Notification.Name {
    /// Posted after a widget tap, so the dashboard can open that console.
    static let openConsoleDetails = Notification.Name("playstream.openConsoleDetails")
}
