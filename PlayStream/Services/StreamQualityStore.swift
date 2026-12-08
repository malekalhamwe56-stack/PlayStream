//
//  StreamQualityStore.swift
//  PlayStream
//

import Combine
import Foundation

/// Keeps the stream quality each console uses, with a global default behind it.
///
/// A console's own settings win; the global default applies to a console that has
/// none and to the next console saved. Nothing here is a secret, so it is kept in
/// UserDefaults rather than the Keychain.
final class StreamQualityStore: ObservableObject {
    @Published private(set) var globalSettings: StreamQualitySettings
    @Published private(set) var consoleSettings: [UUID: StreamQualitySettings]

    private let defaults: UserDefaults
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    private static let key = "playstream.streamQuality"

    private struct Snapshot: Codable {
        var global: StreamQualitySettings
        var consoles: [UUID: StreamQualitySettings]
    }

    init(defaults: UserDefaults = .standard, recommended: StreamQualitySettings = StreamQualityOptions.unavailable.recommended) {
        self.defaults = defaults

        if let data = defaults.data(forKey: Self.key),
           let snapshot = try? decoder.decode(Snapshot.self, from: data) {
            globalSettings = snapshot.global
            consoleSettings = snapshot.consoles
        } else {
            globalSettings = recommended
            consoleSettings = [:]
        }
    }

    /// The settings a stream for this console would use. A console without its
    /// own entry follows the global default.
    func settings(for consoleID: UUID?) -> StreamQualitySettings {
        guard let consoleID, let stored = consoleSettings[consoleID] else {
            return globalSettings
        }
        return stored
    }

    func isOverridden(for consoleID: UUID?) -> Bool {
        guard let consoleID else { return false }
        return consoleSettings[consoleID] != nil
    }

    /// Edits the global default, or one console's own settings.
    func update(_ change: (inout StreamQualitySettings) -> Void, for consoleID: UUID?) {
        if let consoleID {
            var settings = consoleSettings[consoleID] ?? globalSettings
            change(&settings)
            consoleSettings[consoleID] = settings
        } else {
            var settings = globalSettings
            change(&settings)
            globalSettings = settings
        }
        persist()
    }

    /// Puts the settings back on what the engine recommends. A console goes back
    /// to following the global default; the default itself is only reset when the
    /// default is what is being edited.
    func resetToRecommended(for consoleID: UUID?, options: StreamQualityOptions) {
        if let consoleID {
            consoleSettings[consoleID] = nil
        } else {
            globalSettings = options.recommended
        }
        persist()
    }

    func forget(consoleID: UUID) {
        guard consoleSettings[consoleID] != nil else { return }
        consoleSettings[consoleID] = nil
        persist()
    }

    /// Puts back the settings a backup carried.
    func restore(global: StreamQualitySettings, consoles: [UUID: StreamQualitySettings]) {
        globalSettings = global
        consoleSettings = consoles
        persist()
    }

    private func persist() {
        let snapshot = Snapshot(global: globalSettings, consoles: consoleSettings)
        guard let data = try? encoder.encode(snapshot) else { return }
        defaults.set(data, forKey: Self.key)
    }
}
