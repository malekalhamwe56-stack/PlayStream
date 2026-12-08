//
//  AudioSettingsStore.swift
//  PlayStream
//

import Combine
import Foundation

/// Keeps the audio settings, in UserDefaults. The values are applied by the
/// audio output and the audio clock; nothing here is a secret.
final class AudioSettingsStore: ObservableObject {
    @Published private(set) var settings: AudioSettings

    private let defaults: UserDefaults
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    private static let key = "playstream.audioSettings"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.key),
           let stored = try? decoder.decode(AudioSettings.self, from: data) {
            settings = stored
        } else {
            settings = .default
        }
    }

    func update(_ change: (inout AudioSettings) -> Void) {
        var updated = settings
        change(&updated)
        settings = updated
        persist()
    }

    func reset() {
        settings = .default
        persist()
    }

    func restore(_ settings: AudioSettings) {
        self.settings = settings
        persist()
    }

    private func persist() {
        guard let data = try? encoder.encode(settings) else { return }
        defaults.set(data, forKey: Self.key)
    }
}
