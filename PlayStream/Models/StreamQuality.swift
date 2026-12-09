//
//  StreamQuality.swift
//  PlayStream
//

import Foundation

enum BitrateMode: String, Codable, CaseIterable, Identifiable {
    case automatic
    case manual

    var id: String { rawValue }

    var title: String {
        switch self {
        case .automatic: return "Automatic"
        case .manual: return "Manual"
        }
    }
}

/// The quality a stream is asked for. It is offered only for the options the
/// linked engine reports, so nothing here is a promise the engine cannot keep.
struct StreamQualitySettings: Codable, Equatable {
    var resolution: StreamResolution
    var frameRate: StreamFrameRate
    var bitrateMode: BitrateMode
    /// Used when the mode is manual, in megabits per second.
    var manualBitrateMbps: Int
    var isHDR: Bool
    var usesHardwareDecoding: Bool
    /// Keeps a short buffer of the picture so a burst of lost packets is ridden
    /// out instead of freezing the screen. It costs a little latency.
    var networkSmoothing: Bool = true

    var bitrateLabel: String {
        switch bitrateMode {
        case .automatic: return "Automatic"
        case .manual: return "\(manualBitrateMbps) Mb/s"
        }
    }

    /// Settings saved before smoothing had a switch keep the engine's own default,
    /// so an older stored choice still loads rather than being thrown away.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        resolution = try container.decode(StreamResolution.self, forKey: .resolution)
        frameRate = try container.decode(StreamFrameRate.self, forKey: .frameRate)
        bitrateMode = try container.decode(BitrateMode.self, forKey: .bitrateMode)
        manualBitrateMbps = try container.decode(Int.self, forKey: .manualBitrateMbps)
        isHDR = try container.decode(Bool.self, forKey: .isHDR)
        usesHardwareDecoding = try container.decode(Bool.self, forKey: .usesHardwareDecoding)
        networkSmoothing = try container.decodeIfPresent(Bool.self, forKey: .networkSmoothing) ?? true
    }

    init(
        resolution: StreamResolution,
        frameRate: StreamFrameRate,
        bitrateMode: BitrateMode,
        manualBitrateMbps: Int,
        isHDR: Bool,
        usesHardwareDecoding: Bool,
        networkSmoothing: Bool = true
    ) {
        self.resolution = resolution
        self.frameRate = frameRate
        self.bitrateMode = bitrateMode
        self.manualBitrateMbps = manualBitrateMbps
        self.isHDR = isHDR
        self.usesHardwareDecoding = usesHardwareDecoding
        self.networkSmoothing = networkSmoothing
    }
}

/// What the linked engine says it can do. A build with no engine reports no
/// option at all, and every list here stays empty.
struct StreamQualityOptions: Equatable {
    var supportedResolutions: [StreamResolution]
    var supportedFrameRates: [StreamFrameRate]
    /// The bitrates the engine accepts, in megabits per second. Nil when the
    /// engine has no adjustable bitrate.
    var bitrateRange: ClosedRange<Int>?
    var supportsHDR: Bool
    var supportsHardwareDecodingToggle: Bool
    /// Whether the engine can keep a short buffer of the picture and ride out a
    /// burst of lost packets.
    var supportsNetworkSmoothing: Bool = false
    var recommended: StreamQualitySettings
    var headline: String
    var summary: String
    /// What is missing and why, in words a person can act on. The screen shows
    /// this instead of a control that would do nothing.
    var hiddenNotes: [String]

    var hasAnyOption: Bool {
        !supportedResolutions.isEmpty
            || !supportedFrameRates.isEmpty
            || bitrateRange != nil
            || supportsHDR
            || supportsHardwareDecodingToggle
            || supportsNetworkSmoothing
    }

    func isSupported(_ resolution: StreamResolution) -> Bool {
        supportedResolutions.contains(resolution)
    }

    func isSupported(_ frameRate: StreamFrameRate) -> Bool {
        supportedFrameRates.contains(frameRate)
    }

    /// The settings this engine reports, which the player's own capability frame
    /// also describes: no engine, so no option is offered.
    static let unavailable = StreamQualityOptions(
        supportedResolutions: [],
        supportedFrameRates: [],
        bitrateRange: nil,
        supportsHDR: false,
        supportsHardwareDecodingToggle: false,
        recommended: StreamQualitySettings(
            resolution: .hd1080,
            frameRate: .fps60,
            bitrateMode: .automatic,
            manualBitrateMbps: 20,
            isHDR: false,
            usesHardwareDecoding: true
        ),
        headline: "This build reports no stream quality options",
        summary: "Resolution, frame rate, bitrate, HDR and hardware decoding are set by the console engine. This build links no engine, so it reports nothing it would honour.",
        hiddenNotes: [
            "Resolution is not offered: no engine reported which resolutions it accepts.",
            "Frame rate is not offered: no engine reported which rates it accepts.",
            "Bitrate is not offered: no engine reported a bitrate range.",
            "HDR is not offered: no engine reported HDR support.",
            "Hardware decoding is not offered: no engine reported a decoder to switch.",
            "Packet-loss smoothing is not offered: no engine is linked to buffer the picture, so the switch would do nothing."
        ]
    )

    static func available(
        resolution: StreamResolution,
        frameRate: StreamFrameRate,
        bitrateRange: ClosedRange<Int>,
        supportsHDR: Bool,
        supportsNetworkSmoothing: Bool = true,
        engineName: String
    ) -> StreamQualityOptions {
        StreamQualityOptions(
            supportedResolutions: StreamResolution.allCases.filter { $0.height <= resolution.height },
            supportedFrameRates: StreamFrameRate.allCases.filter { $0.rawValue <= frameRate.rawValue },
            bitrateRange: bitrateRange,
            supportsHDR: supportsHDR,
            supportsHardwareDecodingToggle: true,
            supportsNetworkSmoothing: supportsNetworkSmoothing,
            recommended: StreamQualitySettings(
                resolution: resolution,
                frameRate: frameRate,
                bitrateMode: .automatic,
                manualBitrateMbps: bitrateRange.lowerBound,
                isHDR: supportsHDR,
                usesHardwareDecoding: true,
                networkSmoothing: supportsNetworkSmoothing
            ),
            headline: "\(engineName) reports these options",
            summary: "Only the options \(engineName) accepts are shown here.",
            hiddenNotes: []
        )
    }
}

/// The one line the settings screen puts under each control: what the choice
/// costs in bandwidth and latency.
enum StreamQualityCost {
    static func resolution(_ resolution: StreamResolution) -> String {
        switch resolution {
        case .hd720:
            return "720p is the lightest picture: about 4 Mb/s, and the least work to decode."
        case .hd1080:
            return "1080p is the usual balance: about 10 Mb/s, with a little more decode work."
        case .qhd1440:
            return "1440p needs about 20 Mb/s and a little more bandwidth than 1080p."
        case .uhd2160:
            return "4K needs about 45 Mb/s or more, and the most decoding work of all."
        }
    }

    static func frameRate(_ frameRate: StreamFrameRate) -> String {
        switch frameRate {
        case .fps30:
            return "30 fps sends half the frames of 60 fps, so it is easier on the network and the battery."
        case .fps60:
            return "60 fps is the smoothest rate a home network usually carries without dropping frames."
        case .fps120:
            return "120 fps doubles the frames again: it needs a fast link and more power."
        }
    }

    static func bitrate(mode: BitrateMode, manual: Int) -> String {
        switch mode {
        case .automatic:
            return "The engine picks the bitrate from what the link is carrying."
        case .manual:
            return "\(manual) Mb/s is fixed: raise it for a sharper picture, lower it if the stream stutters."
        }
    }

    static func hdr(_ isOn: Bool) -> String {
        isOn
            ? "HDR carries more colour and brightness, at a few more megabits per second."
            : "Without HDR the stream uses the standard colour range."
    }

    static func hardwareDecoding(_ isOn: Bool) -> String {
        isOn
            ? "Hardware decoding is done by the video chip, which is faster and uses less power."
            : "Software decoding is slower and warmer, and may drop frames."
    }

    static func networkSmoothing(_ isOn: Bool) -> String {
        isOn
            ? "A lost burst of packets is ridden out from a short buffer instead of freezing the picture: it costs up to a few hundredths of a second of extra latency."
            : "The picture is shown the moment it arrives: the least latency, but one lost packet can freeze the screen until the console sends a fresh frame."
    }
}
