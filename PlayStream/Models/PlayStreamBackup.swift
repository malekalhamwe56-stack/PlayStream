//
//  PlayStreamBackup.swift
//  PlayStream
//

import Foundation

/// Everything PlayStream keeps that is not a secret.
///
/// The pairing key, the account registration and every other Keychain item are
/// deliberately absent: a backup file can be shared, so it carries only what a
/// person could read themselves.
struct PlayStreamBackup: Codable, Equatable {
    static let currentVersion = 1

    var version: Int = PlayStreamBackup.currentVersion
    var exportedAt: Date = Date()
    var consoles: [ConsoleProfile] = []
    var sessions: [SessionRecord] = []
    var streamQuality: StreamQualityBackup = StreamQualityBackup()
    var audio: AudioSettings = .default
    var preferences: AppPreferences = .default
    var controller: ControllerSettings = .default
    var virtualLayouts: [UUID: VirtualControllerLayout] = [:]

    struct StreamQualityBackup: Codable, Equatable {
        var global: StreamQualitySettings = StreamQualityOptions.unavailable.recommended
        var consoles: [UUID: StreamQualitySettings] = [:]
    }

    enum BackupError: LocalizedError, Equatable {
        case unreadable
        case newerVersion(Int)
        case tooLarge

        var errorDescription: String? {
            switch self {
            case .unreadable:
                return "That file is not a PlayStream backup."
            case .newerVersion(let version):
                return "That backup was written by a newer PlayStream (version \(version)), so this build cannot read it."
            case .tooLarge:
                return "That file is too large to be a PlayStream backup."
            }
        }
    }

    /// What the screen counts before anything is imported.
    struct Plan: Equatable {
        var backup: PlayStreamBackup
        var consolesToAdd: [ConsoleProfile]
        var sessionsToAdd: [SessionRecord]
        /// Consoles in the file that are already saved here, matched by address.
        var consolesAlreadySaved: Int

        var summary: String {
            let consoles = Self.phrase(consolesToAdd.count, "console")
            let sessions = Self.phrase(sessionsToAdd.count, "session")
            return "\(consoles) and \(sessions) will be added."
        }

        private static func phrase(_ count: Int, _ noun: String) -> String {
            switch count {
            case 0: return "No \(noun)s"
            case 1: return "One \(noun)"
            default: return "\(count) \(noun)s"
            }
        }
    }

    // MARK: - Files

    static func encode(_ backup: PlayStreamBackup) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(backup)
    }

    static func decode(_ data: Data) throws -> PlayStreamBackup {
        guard data.count <= 5 * 1024 * 1024 else { throw BackupError.tooLarge }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let backup = try? decoder.decode(PlayStreamBackup.self, from: data) else {
            throw BackupError.unreadable
        }
        guard backup.version <= currentVersion else {
            throw BackupError.newerVersion(backup.version)
        }
        return backup
    }

    /// The name the file is given when it is exported.
    static func fileName(at date: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        return "PlayStream-\(formatter.string(from: date)).json"
    }
}
