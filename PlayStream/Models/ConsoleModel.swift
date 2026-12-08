//
//  ConsoleModel.swift
//  PlayStream
//

import Foundation

/// The console families PlayStream can show. Nothing is claimed about a console
/// until it has actually been identified on the network.
enum ConsoleModel: String, Codable, CaseIterable, Identifiable {
    case playStation5
    case playStation4
    case unknown

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .playStation5: return "PlayStation 5"
        case .playStation4: return "PlayStation 4"
        case .unknown: return "PlayStation console"
        }
    }

    var shortName: String {
        switch self {
        case .playStation5: return "PS5"
        case .playStation4: return "PS4"
        case .unknown: return "Console"
        }
    }

    /// Infers the model from any text a console or a description server reports:
    /// a DIAL device description, an SSDP server header or a name typed by a person.
    static func infer(from text: String) -> ConsoleModel {
        let value = text.lowercased()
        if value.contains("playstation 5") || value.contains("playstation5") || value.contains("ps5") {
            return .playStation5
        }
        if value.contains("playstation 4") || value.contains("playstation4") || value.contains("ps4") {
            return .playStation4
        }
        return .unknown
    }
}
