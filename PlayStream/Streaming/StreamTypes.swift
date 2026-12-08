//
//  StreamTypes.swift
//  PlayStream
//

import CoreMedia
import Foundation

enum VideoCodec: Equatable {
    case h264
    case h265

    var displayName: String {
        switch self {
        case .h264: return "H.264"
        case .h265: return "H.265"
        }
    }
}

enum VideoFraming: Equatable {
    /// NAL units separated by 00 00 01 / 00 00 00 01 start codes.
    case annexB
    /// NAL units prefixed with a four-byte big-endian length, as VideoToolbox expects.
    case lengthPrefixed
}

struct VideoAccessUnit: Equatable {
    var data: Data
    var presentationTime: CMTime
}

struct AudioStreamFormat: Equatable {
    enum Codec: Equatable {
        case pcm16
        case aacLC
    }

    var codec: Codec
    var sampleRate: Double
    var channelCount: UInt32
    /// The decoder configuration a compressed codec needs (the AudioSpecificConfig
    /// a console sends once). Nil for linear PCM, which needs none.
    var decoderConfiguration: Data?

    var isValid: Bool {
        sampleRate >= 8_000 && sampleRate <= 192_000
            && channelCount > 0 && channelCount <= 8
    }

    var displayName: String {
        let kilohertz = Int((sampleRate / 1000).rounded())
        switch codec {
        case .pcm16: return "PCM \(kilohertz) kHz"
        case .aacLC: return "AAC \(kilohertz) kHz"
        }
    }
}

struct AudioAccessUnit: Equatable {
    var data: Data
    var presentationTime: CMTime
    var format: AudioStreamFormat
}

/// The network figures a transport reports while a stream runs.
struct StreamStatistics: Equatable {
    var jitter: TimeInterval
    var roundTripTime: TimeInterval
}

enum StreamSample {
    case video(VideoAccessUnit)
    case audio(AudioAccessUnit)
    case statistics(StreamStatistics)
    /// Rumble and trigger feedback the console sent for the pad.
    case haptics(HapticFeedback)
    /// The transport lost the console and is trying to resume it. The count is
    /// the attempt the transport is on, not a number the player makes up.
    case interrupted(attempt: Int)
    case ended(String)
}

/// What the player screen shows. Every case is set by a real event: the engine's
/// capability, a sample arriving, a sample stopping or an error.
enum PlayerPhase: Equatable {
    case unavailable(StreamingCapability)
    case connecting
    case playing
    case paused
    case reconnecting(attempt: Int)
    /// The console stayed unreachable past the timeout, so the player asks
    /// whether to keep trying or to end the session.
    case needsDecision(String)
    case ended(String)
    case failed(String)
}

struct StreamSessionDescriptor: Equatable {
    var videoCodec: VideoCodec
    var videoFraming: VideoFraming
    var audioFormat: AudioStreamFormat
    /// False for a live stream whose video and audio share no clock: each frame
    /// is then shown as it arrives.
    var syncsVideoToAudio: Bool = true
}

struct StreamSession {
    var descriptor: StreamSessionDescriptor
    var samples: AsyncThrowingStream<StreamSample, Error>
}

/// What this build can do about streaming. It is reported by the engine, never
/// guessed by a screen, and a build without an engine says so plainly.
struct StreamingCapability: Equatable {
    enum Status: Equatable {
        case available
        case unavailable
    }

    var status: Status
    var headline: String
    var summary: String
    var reasons: [String]

    var isAvailable: Bool {
        status == .available
    }

    static let unavailable = StreamingCapability(
        status: .unavailable,
        headline: "No stream can start in this build",
        summary: "The player opens the stream a console engine hands it. This build was made without the engine library, so nothing carries the console's video, audio or controller input.",
        reasons: [
            "The engine is chiaki-ng, the open-source PlayStation Remote Play implementation. It is built for iOS separately from this Xcode project and linked in as a library.",
            "This build was made without that library, so there is nothing for the player to open a stream with.",
            "The player below is real: it decodes and draws H.264/H.265 and plays audio. It stays black until an engine feeds it frames."
        ]
    )

    static func available(engineName: String) -> StreamingCapability {
        StreamingCapability(
            status: .available,
            headline: "Streaming is available",
            summary: "\(engineName) is linked into this build and carries the console's video, audio and statistics.",
            reasons: []
        )
    }
}

enum StreamingError: LocalizedError, Equatable {
    case engineUnavailable(String)
    case transportFailed(String)
    case videoDecoderFailed(String)
    case audioDecoderFailed(String)
    case unsupportedParameterSets(String)
    case ended(String)

    var errorDescription: String? {
        switch self {
        case .engineUnavailable(let detail): return detail
        case .transportFailed(let detail): return detail
        case .videoDecoderFailed(let detail): return "The video could not be decoded: \(detail)"
        case .audioDecoderFailed(let detail): return "The audio could not be decoded: \(detail)"
        case .unsupportedParameterSets(let detail): return "The stream's video format could not be read: \(detail)"
        case .ended(let detail): return detail
        }
    }
}

/// The seam a console engine sits behind.
///
/// The app never invents a transport: it asks the engine whether it can stream and
/// which quality options it honours, and only an engine that says yes is asked to
/// open a session.
protocol StreamEngineProviding {
    var capability: StreamingCapability { get }

    /// What this engine will actually honour. A build with no engine reports no
    /// option, so the settings screen offers none.
    var qualityOptions: StreamQualityOptions { get }

    func start(console: ConsoleProfile, quality: StreamQualitySettings) async throws -> StreamSession

    /// Ends the running session, if there is one.
    func stop()

    /// The shortest time worth waiting for this engine to open a session.
    var minimumConnectTimeout: TimeInterval { get }

    /// Asks a console in rest mode to wake up. False when nothing was sent.
    func wake(console: ConsoleProfile) -> Bool
}

extension StreamEngineProviding {
    func stop() {}

    var minimumConnectTimeout: TimeInterval { 0 }

    func wake(console: ConsoleProfile) -> Bool { false }
}

/// The engine this build ships with: none.
struct UnavailableStreamEngine: StreamEngineProviding {
    var capability: StreamingCapability { .unavailable }

    var qualityOptions: StreamQualityOptions { .unavailable }

    func start(
        console: ConsoleProfile,
        quality: StreamQualitySettings
    ) async throws -> StreamSession {
        throw StreamingError.engineUnavailable(
            "No transport is linked into this build, so \(console.name) cannot send video or audio. Nothing was requested from the console."
        )
    }
}
