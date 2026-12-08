//
//  AppLockTests.swift
//  PlayStreamTests
//

import Foundation
import Testing
@testable import PlayStream

struct AppLockGateTests {
    @Test func aLockThatIsOffOpensStraightAway() {
        let state = AppLockGate.stateWhenOpening(
            isEnabled: false,
            isAvailable: false,
            unavailableReason: "Face ID is not set up on this iPhone."
        )

        #expect(state == .unlocked)
    }

    @Test func aLockThatIsOnAsksBeforeShowingTheDashboard() {
        let state = AppLockGate.stateWhenOpening(
            isEnabled: true,
            isAvailable: true,
            unavailableReason: nil
        )

        #expect(state == .locked)
    }

    @Test func aLockThatCannotBeCheckedStaysClosedAndSaysWhy() {
        let reason = "This iPhone has no passcode set, so the lock cannot protect the app."
        let state = AppLockGate.stateWhenOpening(
            isEnabled: true,
            isAvailable: false,
            unavailableReason: reason
        )

        #expect(state == .failed(reason))
    }

    @Test func aLockWithoutAReasonStillSaysSomething() {
        let state = AppLockGate.stateWhenOpening(
            isEnabled: true,
            isAvailable: false,
            unavailableReason: nil
        )

        guard case .failed(let message) = state else {
            Issue.record("Expected the gate to stay closed")
            return
        }
        #expect(message.isEmpty == false)
        #expect(message.contains("Face ID"))
    }
}

struct AppLockPreferenceTests {
    private func makeDefaults() -> UserDefaults {
        UserDefaults(suiteName: "playstream.applock.\(UUID().uuidString)")!
    }

    @Test func theLockIsOffUntilItIsTurnedOn() {
        let store = AppPreferencesStore(defaults: makeDefaults())

        #expect(store.preferences.isLockEnabled == false)
    }

    @Test func theLockChoiceIsKeptForTheNextLaunch() {
        let defaults = makeDefaults()
        let store = AppPreferencesStore(defaults: defaults)

        store.update { $0.isLockEnabled = true }

        let reloaded = AppPreferencesStore(defaults: defaults)
        #expect(reloaded.preferences.isLockEnabled)
    }

    @Test func resettingTurnsTheLockOffAgain() {
        let store = AppPreferencesStore(defaults: makeDefaults())
        store.update { $0.isLockEnabled = true }

        store.reset()

        #expect(store.preferences.isLockEnabled == false)
    }

    @Test func theLockNoteSaysWhatIsAndIsNotStored() {
        let note = AppPreferences.lockNote

        #expect(note.contains("Face ID"))
        #expect(note.contains("passcode"))
        #expect(note.contains("no Face ID data ever reaches the app"))
    }
}
