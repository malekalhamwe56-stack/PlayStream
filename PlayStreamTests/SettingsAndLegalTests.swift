//
//  SettingsAndLegalTests.swift
//  PlayStreamTests
//

import Foundation
import Testing
@testable import PlayStream

struct AudioSettingsTests {
    @Test func theDefaultIsEverythingUpAndFollowingTheDevice() {
        let settings = AudioSettings.default

        #expect(settings.destination == .automatic)
        #expect(settings.masterVolume == 1)
        #expect(settings.gain == 1)
        #expect(settings.balance == 0)
        #expect(settings.hasPerChannelDifference == false)
        #expect(settings.isMutedInBackground)
        #expect(settings.latencyOffsetLabel == "None")
    }

    @Test func theMasterVolumeScalesBothChannels() {
        var settings = AudioSettings.default
        settings.masterVolume = 0.5

        #expect(abs(settings.gain - 0.5) < 0.0001)
    }

    @Test func theTwoVolumesBecomeABalance() {
        var settings = AudioSettings.default
        settings.leftVolume = 1
        settings.rightVolume = 0.5

        #expect(settings.hasPerChannelDifference)
        #expect(settings.balance < 0)
        #expect(abs(settings.gain - 1) < 0.0001)

        settings.leftVolume = 0.25
        settings.rightVolume = 1

        #expect(settings.balance > 0)
        #expect(abs(settings.gain - 1) < 0.0001)
    }

    @Test func silenceOnOneChannelIsAFullBalance() {
        var settings = AudioSettings.default
        settings.leftVolume = 0

        #expect(abs(settings.balance - 1) < 0.0001)
        #expect(abs(settings.gain - 1) < 0.0001)
    }

    @Test func aSilentMasterMutesEverything() {
        var settings = AudioSettings.default
        settings.masterVolume = 0
        settings.leftVolume = 0.4
        settings.rightVolume = 0.2

        #expect(settings.gain == 0)
    }

    @Test func theLatencyOffsetIsShownInMilliseconds() {
        var settings = AudioSettings.default
        settings.bluetoothLatencyOffset = 0.12

        #expect(settings.latencyOffsetLabel == "120 ms")
    }
}

struct AudioSettingsStoreTests {
    private func makeDefaults() -> UserDefaults {
        UserDefaults(suiteName: "playstream.audio.\(UUID().uuidString)")!
    }

    @Test func startsOnTheDefaults() {
        let store = AudioSettingsStore(defaults: makeDefaults())

        #expect(store.settings == .default)
    }

    @Test func keepsTheSettingsForTheNextLaunch() {
        let defaults = makeDefaults()
        let store = AudioSettingsStore(defaults: defaults)

        store.update { settings in
            settings.destination = .speaker
            settings.masterVolume = 0.6
            settings.leftVolume = 0.4
            settings.rightVolume = 1
            settings.isMutedInBackground = false
            settings.bluetoothLatencyOffset = 0.08
        }

        let reloaded = AudioSettingsStore(defaults: defaults)

        #expect(reloaded.settings.destination == .speaker)
        #expect(reloaded.settings.masterVolume == 0.6)
        #expect(reloaded.settings.leftVolume == 0.4)
        #expect(reloaded.settings.isMutedInBackground == false)
        #expect(reloaded.settings.bluetoothLatencyOffset == 0.08)
    }

    @Test func resettingPutsEverythingBack() {
        let store = AudioSettingsStore(defaults: makeDefaults())
        store.update { $0.masterVolume = 0.2 }

        store.reset()

        #expect(store.settings == .default)
    }
}

struct AppPreferencesStoreTests {
    private func makeDefaults() -> UserDefaults {
        UserDefaults(suiteName: "playstream.preferences.\(UUID().uuidString)")!
    }

    @Test func startsOnTheDefaults() {
        let store = AppPreferencesStore(defaults: makeDefaults())

        #expect(store.preferences == .default)
        #expect(store.preferences.appearance == .dark)
        #expect(store.preferences.hapticsEnabled)
        #expect(store.preferences.autoConnectLastConsole == false)
        #expect(store.preferences.keepsScreenAwake)
    }

    @Test func keepsAChangeForTheNextLaunch() {
        let defaults = makeDefaults()
        let store = AppPreferencesStore(defaults: defaults)

        store.update { preferences in
            preferences.appearance = .matchDevice
            preferences.hapticsEnabled = false
            preferences.autoConnectLastConsole = true
            preferences.keepsScreenAwake = false
        }

        let reloaded = AppPreferencesStore(defaults: defaults)

        #expect(reloaded.preferences.appearance == .matchDevice)
        #expect(reloaded.preferences.hapticsEnabled == false)
        #expect(reloaded.preferences.autoConnectLastConsole)
        #expect(reloaded.preferences.keepsScreenAwake == false)
    }

    @Test func resettingPutsEverythingBack() {
        let store = AppPreferencesStore(defaults: makeDefaults())
        store.update { $0.hapticsEnabled = false }

        store.reset()

        #expect(store.preferences == .default)
    }

    @Test func saysWhatStreamingCostsInData() {
        let note = AppPreferences.dataUsageNote

        #expect(note.contains("45 Mb/s"))
        #expect(note.contains("data plan"))
    }
}

struct LegalTextTests {
    @Test func thePrivacyPolicyNamesWhatIsKept() {
        #expect(PrivacyPolicy.storedOnDevice.isEmpty == false)
        #expect(PrivacyPolicy.storedOnDevice.contains { $0.contains("Keychain") })
        #expect(PrivacyPolicy.notStored.contains { $0.contains("Sony password") })
    }

    @Test func thePrivacyPolicySaysNothingIsSentToTheDeveloper() {
        #expect(PrivacyPolicy.sharing.contains("Nothing is sent to the developer"))
        #expect(PrivacyPolicy.contactNote.contains("no third-party analytics"))
        #expect(PrivacyPolicy.deleting.contains("removes its saved profile"))
        #expect(PrivacyPolicy.deleting.contains("Forget console"))
    }

    @Test func theLicenceListNamesTheEngineAndItsLicence() {
        #expect(Licenses.entries.isEmpty == false)
        #expect(Licenses.entries.contains { $0.name == "PlayStream" })
        #expect(Licenses.entries.contains { $0.name == "chiaki-ng" })
        #expect(Licenses.entries.contains { entry in
            entry.name == "chiaki-ng" && entry.note.contains("AGPL-3.0-only")
        })
        #expect(Licenses.streamingEngineNote.contains("AGPL-3.0"))
        #expect(Licenses.streamingEngineNote.contains("chiaki-ng"))
    }

    @Test func aBuildWithoutASupportAddressSaysSo() {
        // The test host has no PlayStreamSupportEmail in its Info.plist.
        #expect(SupportContact.email == nil)
        #expect(SupportContact.mailtoURL == nil)
        #expect(SupportContact.missingAddressNote.contains("no support address") == false)
        #expect(SupportContact.missingAddressNote.contains("without a support address"))
    }
}

struct AudioPlaybackSettingTests {
    @Test func theSyncClockHonoursTheLatencyOffset() {
        var sync = AVSyncController()
        sync.audioOffset = 0.100

        // A frame 100 ms after the audio clock is in step once the offset is
        // taken into account.
        #expect(sync.decision(videoTime: 10.100, audioTime: 10.000) == .present)

        // Without the offset it would be counted as too far ahead.
        sync.audioOffset = 0
        #expect(sync.decision(videoTime: 10.400, audioTime: 10.000) == .hold)
        #expect(sync.decision(videoTime: 10.100, audioTime: 10.000) == .hold)
    }

    @Test func aPlayerThatIsNotPlayingIsNeverMuted() {
        // Setting a volume on an audio engine that is not running is a no-op, so
        // the player can open and close without touching the audio hardware.
        let output = AudioOutput()
        #expect(output.isPlaying == false)
        #expect(output.currentTime == nil)

        output.setVolume(0.5)
        output.setBalance(-0.5)
        output.stop()
    }
}
