//
//  PreferencesStore.swift
//  PlayStream
//

import Combine
import Foundation

/// Small user preferences, kept in UserDefaults. Stream quality lives in
/// `StreamQualityStore`, and nothing secret belongs here: credentials are for the
/// Keychain.
final class PreferencesStore: ObservableObject {
    @Published var hasCompletedOnboarding: Bool {
        didSet { defaults.set(hasCompletedOnboarding, forKey: Keys.onboarding) }
    }

    private let defaults: UserDefaults

    private enum Keys {
        static let onboarding = "playstream.preferences.onboardingCompleted"
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        hasCompletedOnboarding = defaults.bool(forKey: Keys.onboarding)
    }
}
