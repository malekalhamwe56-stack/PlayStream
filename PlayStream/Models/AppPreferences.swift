//
//  AppPreferences.swift
//  PlayStream
//

import Foundation

enum AppearanceMode: String, Codable, CaseIterable, Identifiable {
    case dark
    case matchDevice

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dark: return "Dark"
        case .matchDevice: return "Match device"
        }
    }

    var explanation: String {
        switch self {
        case .dark:
            return "PlayStream is designed dark, and this keeps it dark whatever the iPhone is set to."
        case .matchDevice:
            return "The app follows the iPhone's light or dark setting. Its surfaces stay dark in either case, because the video is what matters."
        }
    }
}

/// The app's own preferences. Nothing here is a secret.
struct AppPreferences: Codable, Equatable {
    var appearance: AppearanceMode = .dark
    var hapticsEnabled: Bool = true
    var autoConnectLastConsole: Bool = false
    var keepsScreenAwake: Bool = true
    /// Whether PlayStream asks for Face ID or the passcode when it opens. Only
    /// this on-or-off choice is stored: the check happens inside iOS.
    var isLockEnabled: Bool = false

    static let `default` = AppPreferences()

    /// Shown under the preferences, so the cost of streaming is not a surprise.
    static let dataUsageNote = "Streaming uses your network's data. 1080p at 60 fps is about 10 Mb/s, and 4K about 45 Mb/s, which is roughly 4.5 GB an hour at 1080p. On a mobile connection that comes out of your data plan."

    static let lockNote = "PlayStream asks for Face ID, or for your passcode when iOS offers it, each time the app opens. Only this on or off choice is stored: no Face ID data ever reaches the app."
}
