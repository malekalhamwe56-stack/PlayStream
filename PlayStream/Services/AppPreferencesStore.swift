//
//  AppPreferencesStore.swift
//  PlayStream
//

import Combine
import Foundation

final class AppPreferencesStore: ObservableObject {
    @Published private(set) var preferences: AppPreferences

    private let defaults: UserDefaults
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    private static let key = "playstream.appPreferences"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.key),
           let stored = try? decoder.decode(AppPreferences.self, from: data) {
            preferences = stored
        } else {
            preferences = .default
        }
    }

    func update(_ change: (inout AppPreferences) -> Void) {
        var updated = preferences
        change(&updated)
        preferences = updated
        persist()
    }

    func reset() {
        preferences = .default
        persist()
    }

    func restore(_ preferences: AppPreferences) {
        self.preferences = preferences
        persist()
    }

    private func persist() {
        guard let data = try? encoder.encode(preferences) else { return }
        defaults.set(data, forKey: Self.key)
    }
}
