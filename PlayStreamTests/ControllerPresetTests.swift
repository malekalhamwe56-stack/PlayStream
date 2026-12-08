//
//  ControllerPresetTests.swift
//  PlayStreamTests
//

import Foundation
import Testing
@testable import PlayStream

struct VirtualControllerPresetTests {
    private func makeDefaults() -> UserDefaults {
        UserDefaults(suiteName: "playstream.presets.\(UUID().uuidString)")!
    }

    /// A layout a person would have built: a control moved, another resized, the
    /// pad a little fainter and larger, and mirrored.
    private var customLayout: VirtualControllerLayout {
        var layout = VirtualControllerLayout.default
        layout.opacity = 0.4
        layout.scale = 1.2
        layout.isLeftHanded = true
        layout = layout.replacing(
            VirtualControlFrame(kind: .cross, x: 0.2, y: 0.3, width: 0.08, height: 0.1)
        )
        layout = layout.replacing(
            VirtualControlFrame(kind: .leftStick, x: 0.1, y: 0.5, width: 0.2, height: 0.3)
        )
        return layout
    }

    @Test func aFreshListSaysThereAreNoPresets() {
        let presets = VirtualControllerPresetStore(defaults: makeDefaults())

        #expect(presets.presets.isEmpty)
        #expect(VirtualControllerPreset.emptyNote == "No presets yet")
        #expect(VirtualControllerPreset.emptyMessage.contains("opacity"))
    }

    @Test func aSavedPresetKeepsTheLayoutUnderItsName() throws {
        let defaults = makeDefaults()
        let presets = VirtualControllerPresetStore(defaults: defaults)

        let saved = try #require(
            presets.add(name: "  Big buttons  ", layout: customLayout)
        )

        #expect(saved.name == "Big buttons")
        #expect(saved.layout == customLayout)

        let reloaded = VirtualControllerPresetStore(defaults: defaults)
        #expect(reloaded.presets.count == 1)
        #expect(reloaded.presets.first?.name == "Big buttons")
        #expect(reloaded.presets.first?.layout == customLayout)
    }

    @Test func aNameWithNothingInItSavesNothing() {
        let presets = VirtualControllerPresetStore(defaults: makeDefaults())

        #expect(presets.add(name: "   ", layout: customLayout) == nil)
        #expect(presets.add(name: "", layout: customLayout) == nil)
        #expect(presets.presets.isEmpty)
    }

    @Test func aNameAlreadyUsedReplacesThatPreset() throws {
        let presets = VirtualControllerPresetStore(defaults: makeDefaults())

        let first = try #require(presets.add(name: "Thumbs", layout: .default))
        var changed = customLayout
        changed.opacity = 0.9
        let second = try #require(presets.add(name: "thumbs", layout: changed))

        #expect(presets.presets.count == 1)
        #expect(second.id == first.id)
        #expect(presets.presets.first?.name == "thumbs")
        #expect(presets.presets.first?.layout == changed)
    }

    @Test func aPresetIsAppliedToAnotherConsole() throws {
        let layouts = VirtualControllerLayoutStore(defaults: makeDefaults())
        let presets = VirtualControllerPresetStore(defaults: makeDefaults())
        let firstConsole = UUID()
        let secondConsole = UUID()

        layouts.save(customLayout, for: firstConsole)
        let preset = try #require(presets.add(name: "Big buttons", layout: customLayout))

        layouts.apply(preset, to: secondConsole)

        #expect(layouts.layout(for: secondConsole) == customLayout)
        #expect(layouts.layout(for: firstConsole) == customLayout)
        #expect(preset.layout.frames() == customLayout.frames())
    }

    @Test func aPresetCarriesNothingAboutAConsole() throws {
        let consoleID = UUID()
        let preset = try #require(
            VirtualControllerPresetStore(defaults: makeDefaults())
                .add(name: "Big buttons", layout: customLayout)
        )

        let data = try JSONEncoder().encode(preset)
        let json = try #require(String(data: data, encoding: .utf8)).lowercased()

        #expect(json.contains("console") == false)
        #expect(json.contains(consoleID.uuidString.lowercased()) == false)
        #expect(json.contains("opacity"))
        #expect(json.contains("scale"))
        #expect(json.contains("lefthanded"))
        #expect(json.contains("controls"))
    }

    @Test func deletingAPresetLeavesTheConsoleLayoutAlone() throws {
        let defaults = makeDefaults()
        let layouts = VirtualControllerLayoutStore(defaults: defaults)
        let presets = VirtualControllerPresetStore(defaults: defaults)
        let consoleID = UUID()

        layouts.save(customLayout, for: consoleID)
        let preset = try #require(presets.add(name: "Big buttons", layout: .default))

        presets.delete(id: preset.id)

        #expect(presets.presets.isEmpty)
        #expect(VirtualControllerPresetStore(defaults: defaults).presets.isEmpty)
        #expect(layouts.layout(for: consoleID) == customLayout)
    }

    @Test func theRowSaysWhatThePresetHolds() {
        var layout = VirtualControllerLayout.default
        layout.opacity = 0.4
        layout.scale = 1.2
        layout.isLeftHanded = true

        let preset = VirtualControllerPreset(name: "Big buttons", layout: layout)

        #expect(preset.detailLabel == "40% opacity · 120% scale · left-handed")
    }
}
