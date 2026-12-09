//
//  StreamQualityTests.swift
//  PlayStreamTests
//

import Foundation
import Testing
@testable import PlayStream

struct StreamQualityOptionsTests {
    @Test func aBuildWithNoEngineOffersNoOption() {
        let options = StreamQualityOptions.unavailable

        #expect(options.hasAnyOption == false)
        #expect(options.supportedResolutions.isEmpty)
        #expect(options.supportedFrameRates.isEmpty)
        #expect(options.bitrateRange == nil)
        #expect(options.supportsHDR == false)
        #expect(options.supportsHardwareDecodingToggle == false)
        #expect(options.supportsNetworkSmoothing == false)
        #expect(options.hiddenNotes.count == 6)
        // The switch that would do nothing is named, not offered.
        #expect(options.hiddenNotes.contains { $0.contains("Packet-loss smoothing") })
    }

    @Test func anEngineThatCapsAt1440pDoesNotOffer4K() {
        let options = StreamQualityOptions.available(
            resolution: .qhd1440,
            frameRate: .fps60,
            bitrateRange: 6...40,
            supportsHDR: true,
            engineName: "Test engine"
        )

        #expect(options.supportedResolutions.contains(.hd1080))
        #expect(options.supportedResolutions.contains(.qhd1440))
        #expect(options.supportedResolutions.contains(.uhd2160) == false)
        #expect(options.isSupported(.uhd2160) == false)
    }

    @Test func anEngineThatCapsAt60DoesNotOffer120() {
        let options = StreamQualityOptions.available(
            resolution: .hd1080,
            frameRate: .fps60,
            bitrateRange: 6...40,
            supportsHDR: false,
            engineName: "Test engine"
        )

        #expect(options.supportedFrameRates == [.fps30, .fps60])
        #expect(options.isSupported(StreamFrameRate.fps120) == false)
        #expect(options.supportsHDR == false)
    }

    @Test func everyChoiceHasAOneLineCost() {
        for resolution in StreamResolution.allCases {
            #expect(StreamQualityCost.resolution(resolution).isEmpty == false)
        }
        for frameRate in StreamFrameRate.allCases {
            #expect(StreamQualityCost.frameRate(frameRate).isEmpty == false)
        }
        #expect(StreamQualityCost.bitrate(mode: .automatic, manual: 20).isEmpty == false)
        #expect(StreamQualityCost.bitrate(mode: .manual, manual: 20).contains("20"))
        #expect(StreamQualityCost.hdr(true).isEmpty == false)
        #expect(StreamQualityCost.hardwareDecoding(false).isEmpty == false)
    }

    @Test func theSmoothingLineSaysWhatItCostsAndWhatItGains() {
        let on = StreamQualityCost.networkSmoothing(true)
        let off = StreamQualityCost.networkSmoothing(false)

        #expect(on.contains("buffer"))
        #expect(on.contains("latency"))
        #expect(off.contains("latency"))
        #expect(on != off)
    }

    @Test func anEngineThatSmoothsReportsTheSwitch() {
        let options = StreamQualityOptions.available(
            resolution: .hd1080,
            frameRate: .fps60,
            bitrateRange: 5...50,
            supportsHDR: true,
            supportsNetworkSmoothing: true,
            engineName: "Test engine"
        )

        #expect(options.supportsNetworkSmoothing)
        #expect(options.recommended.networkSmoothing)
        #expect(options.hiddenNotes.isEmpty)
    }
}

struct StreamQualityStoreTests {
    private func makeDefaults() -> UserDefaults {
        UserDefaults(suiteName: "playstream.quality.\(UUID().uuidString)")!
    }

    private var recommended: StreamQualitySettings {
        StreamQualityOptions.unavailable.recommended
    }

    @Test func startsOnTheRecommendedSettings() {
        let store = StreamQualityStore(defaults: makeDefaults(), recommended: recommended)

        #expect(store.globalSettings == recommended)
        #expect(store.consoleSettings.isEmpty)
        #expect(store.settings(for: UUID()) == recommended)
    }

    @Test func aConsoleWithoutItsOwnSettingsFollowsTheDefault() {
        let store = StreamQualityStore(defaults: makeDefaults(), recommended: recommended)
        let consoleID = UUID()

        store.update({ $0.resolution = .hd720 }, for: nil)

        #expect(store.settings(for: consoleID).resolution == .hd720)
        #expect(store.isOverridden(for: consoleID) == false)
    }

    @Test func aConsoleKeepsItsOwnSettings() {
        let store = StreamQualityStore(defaults: makeDefaults(), recommended: recommended)
        let livingRoom = UUID()
        let bedroom = UUID()

        store.update({ $0.resolution = .uhd2160 }, for: livingRoom)
        store.update({ $0.resolution = .hd720 }, for: nil)

        #expect(store.settings(for: livingRoom).resolution == .uhd2160)
        #expect(store.settings(for: bedroom).resolution == .hd720)
        #expect(store.isOverridden(for: livingRoom))
    }

    @Test func keepsTheSettingsForTheNextLaunch() {
        let defaults = makeDefaults()
        let store = StreamQualityStore(defaults: defaults, recommended: recommended)
        let consoleID = UUID()

        store.update({ settings in
            settings.resolution = .qhd1440
            settings.frameRate = .fps120
            settings.bitrateMode = .manual
            settings.manualBitrateMbps = 28
            settings.isHDR = true
            settings.usesHardwareDecoding = false
        }, for: consoleID)

        let reloaded = StreamQualityStore(defaults: defaults, recommended: recommended)
        let stored = reloaded.settings(for: consoleID)

        #expect(stored.resolution == .qhd1440)
        #expect(stored.frameRate == .fps120)
        #expect(stored.bitrateMode == .manual)
        #expect(stored.manualBitrateMbps == 28)
        #expect(stored.isHDR)
        #expect(stored.usesHardwareDecoding == false)
        #expect(stored.bitrateLabel == "28 Mb/s")
    }

    @Test func resettingAConsolePutsItBackOnTheDefault() {
        let store = StreamQualityStore(defaults: makeDefaults(), recommended: recommended)
        let consoleID = UUID()

        store.update({ $0.resolution = .uhd2160 }, for: consoleID)
        store.resetToRecommended(for: consoleID, options: .unavailable)

        #expect(store.settings(for: consoleID) == recommended)
        #expect(store.isOverridden(for: consoleID) == false)
    }

    @Test func resettingTheDefaultRestoresWhatTheEngineRecommends() {
        let store = StreamQualityStore(defaults: makeDefaults(), recommended: recommended)

        store.update({ $0.frameRate = .fps30 }, for: nil)
        store.resetToRecommended(for: nil, options: .unavailable)

        #expect(store.globalSettings == recommended)
    }

    @Test func forgettingAConsoleDropsItsSettings() {
        let store = StreamQualityStore(defaults: makeDefaults(), recommended: recommended)
        let consoleID = UUID()

        store.update({ $0.resolution = .uhd2160 }, for: consoleID)
        store.forget(consoleID: consoleID)

        #expect(store.consoleSettings[consoleID] == nil)
        #expect(store.settings(for: consoleID) == store.globalSettings)
    }

    @Test func theSmoothingSwitchIsKeptForEachConsole() {
        let defaults = makeDefaults()
        let store = StreamQualityStore(defaults: defaults, recommended: recommended)
        let livingRoom = UUID()
        let bedroom = UUID()

        store.update({ $0.networkSmoothing = false }, for: livingRoom)

        #expect(store.settings(for: livingRoom).networkSmoothing == false)
        // The console without its own entry follows the default, which still smooths.
        #expect(store.settings(for: bedroom).networkSmoothing)

        let reloaded = StreamQualityStore(defaults: defaults, recommended: recommended)
        #expect(reloaded.settings(for: livingRoom).networkSmoothing == false)
    }

    @Test func settingsSavedBeforeTheSwitchKeepSmoothingOn() {
        let defaults = makeDefaults()
        // A snapshot written before the switch existed: the smoothing key is absent.
        let old = """
        {"global":{"resolution":"hd1080","frameRate":"fps60","bitrateMode":"automatic",\
        "manualBitrateMbps":20,"isHDR":false,"usesHardwareDecoding":true},"consoles":[]}
        """
        defaults.set(Data(old.utf8), forKey: "playstream.streamQuality")

        let store = StreamQualityStore(defaults: defaults, recommended: recommended)

        #expect(store.globalSettings.resolution == .hd1080)
        #expect(store.globalSettings.networkSmoothing)
    }
}
