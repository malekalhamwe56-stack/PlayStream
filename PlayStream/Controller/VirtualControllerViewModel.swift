//
//  VirtualControllerViewModel.swift
//  PlayStream
//

import Combine
import CoreGraphics
import Foundation
import UIKit

/// The on-screen pad: its layout, what it currently reports, and the editor's
/// changes.
///
/// Input is produced by `VirtualControllerInputModel` (one touch per control) and
/// handed to `ControllerManager.send`, which is the same path a physical pad's
/// input takes.
final class VirtualControllerViewModel: ObservableObject {
    let consoleID: UUID

    @Published private(set) var layout: VirtualControllerLayout
    @Published private(set) var input: ControllerInput = ControllerInput()
    @Published private(set) var isEditing = false

    private let store: VirtualControllerLayoutStore
    private let presets: VirtualControllerPresetStore
    private let controllers: ControllerManager
    private let appPreferences: AppPreferencesStore
    private let engine = VirtualControllerInputModel()
    private let pressFeedback = UIImpactFeedbackGenerator(style: .light)
    private var cancellables: Set<AnyCancellable> = []

    init(
        consoleID: UUID,
        store: VirtualControllerLayoutStore = AppServices.live.virtualLayouts,
        presets: VirtualControllerPresetStore = AppServices.live.virtualPresets,
        controllers: ControllerManager = AppServices.live.controllers,
        appPreferences: AppPreferencesStore = AppServices.live.appPreferences
    ) {
        self.consoleID = consoleID
        self.store = store
        self.presets = presets
        self.controllers = controllers
        self.appPreferences = appPreferences
        layout = store.layout(for: consoleID)

        engine.onChange = { [weak self] input in
            self?.input = input
            self?.send(input)
        }
        pressFeedback.prepare()

        presets.objectWillChange
            .sink { [weak self] _ in
                self?.objectWillChange.send()
            }
            .store(in: &cancellables)
    }

    var isInputDelivered: Bool {
        controllers.isTransportAvailable
    }

    // MARK: - Touches

    func handle(_ touches: [VirtualControllerTouch]) {
        guard !isEditing else { return }

        for touch in touches {
            engine.apply(touch, in: layout)
            if touch.phase == .began, let kind = controlKind(at: touch.point) {
                if kind.isButton || kind.isTrigger || kind == .dpad {
                    if appPreferences.preferences.hapticsEnabled {
                        pressFeedback.impactOccurred(intensity: 0.6)
                    }
                }
            }
            if touch.phase == .ended {
                pressFeedback.prepare()
            }
        }
    }

    private func controlKind(at point: CGPoint) -> VirtualControlKind? {
        VirtualControllerHitTester.control(at: point, in: layout)
    }

    private func send(_ input: ControllerInput) {
        controllers.send(input)
    }

    // MARK: - Editing

    func beginEditing() {
        engine.clear()
        isEditing = true
    }

    func endEditing() {
        isEditing = false
        store.save(layout, for: consoleID)
    }

    func move(_ kind: VirtualControlKind, toOrigin origin: CGPoint) {
        guard let frame = layout.frame(for: kind) else { return }
        var updated = frame
        updated.x = Double(origin.x)
        updated.y = Double(origin.y)
        updated.constrain()
        layout = layout.replacing(updated)
    }

    func resize(_ kind: VirtualControlKind, to size: CGSize) {
        guard let frame = layout.frame(for: kind) else { return }
        var updated = frame
        updated.width = Double(size.width)
        updated.height = Double(size.height)
        updated.constrain()
        layout = layout.replacing(updated)
    }

    func setOpacity(_ value: Double) {
        var layout = self.layout
        layout.opacity = min(max(value, VirtualControllerLayout.minimumOpacity), VirtualControllerLayout.maximumOpacity)
        self.layout = layout
    }

    func setScale(_ value: Double) {
        var layout = self.layout
        layout.scale = min(max(value, VirtualControllerLayout.minimumScale), VirtualControllerLayout.maximumScale)
        self.layout = layout
    }

    func setLeftHanded(_ isLeftHanded: Bool) {
        layout = layout.restored(isLeftHanded: isLeftHanded)
        store.save(layout, for: consoleID)
    }

    // MARK: - Presets

    /// The presets that were saved, the newest first.
    var savedPresets: [VirtualControllerPreset] {
        presets.presets
    }

    /// Saves the layout as it stands under a name, so it can be put on another
    /// console. A name with nothing in it saves nothing.
    @discardableResult
    func savePreset(named name: String) -> VirtualControllerPreset? {
        presets.add(name: name, layout: layout)
    }

    /// Puts a preset's positions, opacity, scale and handedness on this console.
    func apply(_ preset: VirtualControllerPreset) {
        layout = preset.layout
        store.apply(preset, to: consoleID)
    }

    func deletePreset(id: UUID) {
        presets.delete(id: id)
    }

    func save() {
        store.save(layout, for: consoleID)
    }

    /// Puts every control back where it starts, keeping opacity and scale.
    func reset(frames: [VirtualControlFrame]) {
        layout = layout.restored(isLeftHanded: layout.isLeftHanded)
        if !frames.isEmpty {
            layout.controls = frames
        }
    }
}
