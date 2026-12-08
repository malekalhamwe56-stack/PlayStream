//
//  OrientationTests.swift
//  PlayStreamTests
//

import Foundation
import Testing
import UIKit
@testable import PlayStream

struct OrientationPolicyTests {
    @Test func theAppIsPortraitUntilThePlayerOpens() {
        let policy = OrientationPolicy.shared
        let wasAllowed = policy.allowsLandscape
        defer { policy.setAllowsLandscape(wasAllowed) }

        policy.setAllowsLandscape(false)
        #expect(policy.mask == .portrait)

        policy.setAllowsLandscape(true)
        #expect(policy.mask == .allButUpsideDown)
    }

    @Test func theAppNeverTurnsUpsideDown() {
        let policy = OrientationPolicy.shared
        let wasAllowed = policy.allowsLandscape
        defer { policy.setAllowsLandscape(wasAllowed) }

        policy.setAllowsLandscape(true)

        #expect(policy.mask.contains(.landscapeLeft))
        #expect(policy.mask.contains(.landscapeRight))
        #expect(policy.mask.contains(.portraitUpsideDown) == false)
    }

    @Test func theAppDelegateAsksThePolicy() {
        let policy = OrientationPolicy.shared
        let wasAllowed = policy.allowsLandscape
        defer { policy.setAllowsLandscape(wasAllowed) }

        let delegate = AppDelegate()

        policy.setAllowsLandscape(false)
        #expect(delegate.application(UIApplication.shared, supportedInterfaceOrientationsFor: nil) == .portrait)

        policy.setAllowsLandscape(true)
        #expect(delegate.application(UIApplication.shared, supportedInterfaceOrientationsFor: nil) == .allButUpsideDown)
    }
}

struct LandscapeHintTests {
    private func makeDefaults() -> UserDefaults {
        UserDefaults(suiteName: "playstream.landscape.\(UUID().uuidString)")!
    }

    @Test func theHintIsShownOnceAndThenRemembered() {
        let defaults = makeDefaults()
        let store = LandscapeHintStore(defaults: defaults)

        #expect(store.hasBeenShown == false)

        store.markShown()

        #expect(store.hasBeenShown)
        #expect(LandscapeHintStore(defaults: defaults).hasBeenShown)
    }

    @Test func thePlayerShowsTheHintOnItsFirstOpen() {
        let settings = AudioSettingsStore(defaults: UserDefaults(suiteName: "playstream.audio.\(UUID().uuidString)")!)
        let preferences = AppPreferencesStore(defaults: UserDefaults(suiteName: "playstream.preferences.\(UUID().uuidString)")!)

        let model = PlayerViewModel(
            console: ConsoleProfile(name: "Living room", model: .playStation5, host: "192.168.1.42"),
            transport: UnavailableStreamEngine(),
            sessions: SessionStore(fileURL: FileManager.default.temporaryDirectory
                .appendingPathComponent("PlayStreamTests", isDirectory: true)
                .appendingPathComponent(UUID().uuidString, isDirectory: true)
                .appendingPathComponent("sessions.json")),
            controllers: ControllerManager(
                settingsStore: ControllerSettingsStore(defaults: UserDefaults(suiteName: "playstream.controller.\(UUID().uuidString)")!),
                transport: UnavailableInputTransport(),
                appPreferences: preferences
            ),
            virtualLayouts: VirtualControllerLayoutStore(defaults: UserDefaults(suiteName: "playstream.virtual.\(UUID().uuidString)")!),
            streamQuality: StreamQualityStore(
                defaults: UserDefaults(suiteName: "playstream.quality.\(UUID().uuidString)")!,
                recommended: StreamQualityOptions.unavailable.recommended
            ),
            audioSettings: settings,
            appPreferences: preferences,
            landscapeHints: LandscapeHintStore(defaults: UserDefaults(suiteName: "playstream.landscape.\(UUID().uuidString)")!)
        )

        #expect(model.isShowingLandscapeHint)

        model.dismissLandscapeHint()

        #expect(model.isShowingLandscapeHint == false)
    }

    @Test func thePlayerThatHasAlreadyToldSomeoneDoesNotRepeatIt() {
        let defaults = UserDefaults(suiteName: "playstream.landscape.\(UUID().uuidString)")!
        LandscapeHintStore(defaults: defaults).markShown()

        let model = PlayerViewModel(
            console: ConsoleProfile(name: "Living room", model: .playStation5, host: "192.168.1.42"),
            transport: UnavailableStreamEngine(),
            sessions: nil,
            landscapeHints: LandscapeHintStore(defaults: defaults)
        )

        #expect(model.isShowingLandscapeHint == false)
    }
}
