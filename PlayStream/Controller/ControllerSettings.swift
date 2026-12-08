//
//  ControllerSettings.swift
//  PlayStream
//

import Combine
import CoreGraphics
import Foundation

/// The user's stick and button preferences. They are applied by
/// `ControllerInputMapper` before an input leaves the app.
struct ControllerSettings: Codable, Equatable {
    static let minimumDeadZone: Double = 0
    static let maximumDeadZone: Double = 0.4
    static let minimumSensitivity: Double = 0.5
    static let maximumSensitivity: Double = 2.0

    var deadZone: Double = 0.12
    var sensitivity: Double = 1.0
    var invertVertical: Bool = false
    /// Physical button to the button it sends. A missing entry sends the button
    /// itself, so the table starts empty and stays as small as the user makes it.
    var mapping: [ControllerButton: ControllerButton] = [:]

    static let `default` = ControllerSettings()

    /// Applies the dead zone radially, then sensitivity, then the vertical
    /// inversion. The direction of the stick is preserved, so a small push still
    /// points where the stick points.
    func transform(_ point: CGPoint) -> CGPoint {
        let magnitude = min(hypot(point.x, point.y), 1)
        let zone = min(max(deadZone, Self.minimumDeadZone), Self.maximumDeadZone)
        guard magnitude > zone, magnitude > 0 else { return .zero }

        let scaled = ((magnitude - zone) / (1 - zone)) * sensitivity
        let limited = min(max(scaled, 0), 1)
        let unitX = point.x / magnitude
        let unitY = point.y / magnitude

        return CGPoint(
            x: unitX * limited,
            y: (invertVertical ? -unitY : unitY) * limited
        )
    }

    func remapped(_ button: ControllerButton) -> ControllerButton {
        mapping[button] ?? button
    }

    var hasRemapping: Bool {
        !mapping.isEmpty
    }

    mutating func reset() {
        self = ControllerSettings()
    }
}

/// Persists the controller preferences in UserDefaults. Nothing here is a secret,
/// so it does not belong in the Keychain.
final class ControllerSettingsStore: ObservableObject {
    @Published private(set) var settings: ControllerSettings

    private let defaults: UserDefaults
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    private static let key = "playstream.controller.settings"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.key),
           let stored = try? decoder.decode(ControllerSettings.self, from: data) {
            settings = stored
        } else {
            settings = .default
        }
    }

    func update(_ change: (inout ControllerSettings) -> Void) {
        var updated = settings
        change(&updated)
        settings = updated
        persist()
    }

    func setMapping(_ physical: ControllerButton, to output: ControllerButton) {
        update { settings in
            if physical == output {
                settings.mapping[physical] = nil
            } else {
                settings.mapping[physical] = output
            }
        }
    }

    func reset() {
        settings = .default
        persist()
    }

    func restore(_ settings: ControllerSettings) {
        self.settings = settings
        persist()
    }

    private func persist() {
        guard let data = try? encoder.encode(settings) else { return }
        defaults.set(data, forKey: Self.key)
    }
}
