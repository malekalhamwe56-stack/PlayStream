//
//  VirtualControllerPreset.swift
//  PlayStream
//

import Combine
import Foundation

/// A layout saved under a name, so it can be used on another console.
///
/// It holds where each control sits, the pad's opacity, its scale and whether it
/// is mirrored for a left-handed player. Nothing about a console is part of it, so
/// it can be applied to whichever console is being played.
struct VirtualControllerPreset: Identifiable, Codable, Equatable {
    var id: UUID
    var name: String
    var layout: VirtualControllerLayout
    var savedAt: Date

    init(
        id: UUID = UUID(),
        name: String,
        layout: VirtualControllerLayout,
        savedAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.layout = layout
        self.savedAt = savedAt
    }

    /// "70% opacity · 100% scale · right-handed"
    var detailLabel: String {
        let handedness = layout.isLeftHanded ? "left-handed" : "right-handed"
        let opacity = Int((layout.opacity * 100).rounded())
        let scale = Int((layout.scale * 100).rounded())
        return "\(opacity)% opacity · \(scale)% scale · \(handedness)"
    }

    /// Shown in the list instead of a preset that was never saved.
    static let emptyNote = "No presets yet"
    static let emptyMessage = "A preset is the layout you have built here: where each control sits, the opacity, the scale and the handedness. Save one to use it on another console."

    /// Said where a preset is named, so what a preset does and does not hold is
    /// never a surprise.
    static let nameNote = "A preset holds only where the controls sit, the opacity, the scale and the handedness. Nothing about a console is saved with it."
}

/// Saves the named presets. Nothing here is a secret, so it stays in
/// UserDefaults rather than the Keychain.
final class VirtualControllerPresetStore: ObservableObject {
    @Published private(set) var presets: [VirtualControllerPreset]

    private let defaults: UserDefaults
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    private static let key = "playstream.virtualController.presets"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.key),
           let stored = try? decoder.decode([VirtualControllerPreset].self, from: data) {
            presets = stored
        } else {
            presets = []
        }
    }

    /// Saves a layout under a name. A name with nothing in it saves nothing, and
    /// a name already used replaces that preset rather than adding a second one
    /// with the same name.
    @discardableResult
    func add(name: String, layout: VirtualControllerLayout) -> VirtualControllerPreset? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        if let index = presets.firstIndex(where: { $0.name.caseInsensitiveCompare(trimmed) == .orderedSame }) {
            var updated = presets[index]
            updated.name = trimmed
            updated.layout = layout
            updated.savedAt = Date()
            presets[index] = updated
            persist()
            return updated
        }

        let preset = VirtualControllerPreset(name: trimmed, layout: layout)
        presets.insert(preset, at: 0)
        persist()
        return preset
    }

    func delete(id: UUID) {
        presets.removeAll { $0.id == id }
        persist()
    }

    func preset(withID id: UUID) -> VirtualControllerPreset? {
        presets.first { $0.id == id }
    }

    func removeAll() {
        presets = []
        persist()
    }

    private func persist() {
        guard let data = try? encoder.encode(presets) else { return }
        defaults.set(data, forKey: Self.key)
    }
}
