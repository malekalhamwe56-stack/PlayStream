//
//  AudioSettings.swift
//  PlayStream
//

import Foundation

enum AudioOutputDestination: String, Codable, CaseIterable, Identifiable {
    case automatic
    case speaker
    case airPlay

    var id: String { rawValue }

    var title: String {
        switch self {
        case .automatic: return "Automatic"
        case .speaker: return "Speaker"
        case .airPlay: return "AirPlay"
        }
    }

    var explanation: String {
        switch self {
        case .automatic:
            return "iOS picks the audio route: headphones when they are plugged in or paired, otherwise the speaker."
        case .speaker:
            return "PlayStream asks for this iPhone's loudspeaker, which iOS honours while nothing else is connected."
        case .airPlay:
            return "PlayStream lets the audio go to an AirPlay device. The picture stays on this iPhone, and AirPlay adds its own delay."
        }
    }
}

/// How the console's sound is played.
///
/// The volume is applied on the audio player: the master volume scales both
/// channels, and the left and right volumes are turned into a balance, which is
/// what the audio engine exposes for a stereo stream. The Bluetooth offset
/// shifts the audio clock so a delayed route stays in step with the picture.
struct AudioSettings: Codable, Equatable {
    static let minimumVolume: Double = 0
    static let maximumVolume: Double = 1

    static let minimumLatencyOffset: Double = -0.2
    static let maximumLatencyOffset: Double = 0.5

    var destination: AudioOutputDestination = .automatic
    var masterVolume: Double = 1
    var leftVolume: Double = 1
    var rightVolume: Double = 1
    var isMutedInBackground: Bool = true
    /// Seconds of delay to add to the audio clock, for a route that arrives
    /// later than it was scheduled.
    var bluetoothLatencyOffset: Double = 0

    static let `default` = AudioSettings()

    /// -1 is entirely left, 1 is entirely right, 0 is even.
    var balance: Float {
        let left = max(min(leftVolume, 1), 0)
        let right = max(min(rightVolume, 1), 0)
        guard left > 0 || right > 0 else { return 0 }
        return Float((right - left) / max(left, right))
    }

    /// What the player's volume is set to: the stronger channel, scaled by the
    /// master volume.
    var gain: Float {
        let master = max(min(masterVolume, 1), 0)
        let left = max(min(leftVolume, 1), 0)
        let right = max(min(rightVolume, 1), 0)
        return Float(master * max(left, right))
    }

    var hasPerChannelDifference: Bool {
        abs(leftVolume - rightVolume) > 0.001
    }

    var latencyOffsetLabel: String {
        let milliseconds = Int((bluetoothLatencyOffset * 1000).rounded())
        return milliseconds == 0 ? "None" : "\(milliseconds) ms"
    }
}
