//
//  StreamPreferences.swift
//  PlayStream
//

import Foundation

/// The stream resolution the user picked. Only the options the linked engine
/// reports are offered by the streaming settings screen.
enum StreamResolution: String, Codable, CaseIterable, Identifiable {
    case hd720
    case hd1080
    case qhd1440
    case uhd2160

    var id: String { rawValue }

    var label: String {
        switch self {
        case .hd720: return "720p"
        case .hd1080: return "1080p"
        case .qhd1440: return "1440p"
        case .uhd2160: return "4K"
        }
    }

    static let `default` = StreamResolution.hd1080

    /// The picture height, which is what the resolution is compared by.
    var height: Int {
        switch self {
        case .hd720: return 720
        case .hd1080: return 1080
        case .qhd1440: return 1440
        case .uhd2160: return 2160
        }
    }
}

/// The frame rate the user picked.
enum StreamFrameRate: Int, Codable, CaseIterable, Identifiable {
    case fps30 = 30
    case fps60 = 60
    case fps120 = 120

    var id: Int { rawValue }

    var label: String { "\(rawValue)" }

    static let `default` = StreamFrameRate.fps60
}
