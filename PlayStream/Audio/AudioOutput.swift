//
//  AudioOutput.swift
//  PlayStream
//

import AVFoundation
import Foundation

/// Plays the console's audio through `AVAudioEngine`.
///
/// The session asks for a short I/O buffer, the mixer feeds the output node
/// directly, and the player node's clock is the clock the engine syncs video
/// against. Nothing is played until the transport delivers audio, so a stream
/// without sound stays silent rather than generating a tone.
final class AudioOutput {
    struct PlaybackFormat: Equatable {
        var sampleRate: Double
        var channelCount: UInt32
    }

    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private var isRunning = false
    private var playbackFormat: PlaybackFormat?

    init() {
        engine.attach(player)
    }

    /// The audio clock in seconds, or nil when nothing is playing. It is derived
    /// from the render time of the buffer actually being heard.
    var currentTime: TimeInterval? {
        guard isRunning, player.isPlaying else { return nil }
        guard let nodeTime = player.lastRenderTime,
              let playerTime = player.playerTime(forNodeTime: nodeTime),
              playerTime.sampleRate > 0
        else {
            return nil
        }
        return Double(playerTime.sampleTime) / playerTime.sampleRate
    }

    var isPlaying: Bool {
        isRunning
    }

    func start(format: PlaybackFormat) throws {
        guard format.channelCount > 0, format.sampleRate > 0 else {
            throw StreamingError.audioDecoderFailed("The audio format the console reported is not usable.")
        }

        let audioSession = AVAudioSession.sharedInstance()
        try audioSession.setCategory(.playback, mode: .default, options: [.allowBluetoothA2DP])
        try audioSession.setPreferredIOBufferDuration(0.005)
        try audioSession.setActive(true)

        guard let audioFormat = AVAudioFormat(
            commonFormat: .pcmFormatFloat32,
            sampleRate: format.sampleRate,
            channels: AVAudioChannelCount(format.channelCount),
            interleaved: false
        ) else {
            throw StreamingError.audioDecoderFailed("This device does not support the stream's audio format.")
        }

        engine.connect(player, to: engine.mainMixerNode, format: audioFormat)
        engine.prepare()
        try engine.start()
        player.play()

        playbackFormat = format
        isRunning = true
    }

    func play(_ buffer: AVAudioPCMBuffer) {
        guard isRunning else { return }
        player.scheduleBuffer(buffer, completionHandler: nil)
    }

    func setVolume(_ volume: Float) {
        guard isRunning else { return }
        engine.mainMixerNode.outputVolume = max(0, min(volume, 1))
    }

    /// The balance the audio player applies, which is where a stereo stream's
    /// two volumes end up.
    func setBalance(_ balance: Float) {
        guard isRunning else { return }
        player.pan = max(-1, min(balance, 1))
    }

    /// Asks iOS for the route the user picked. iOS decides the route that is
    /// actually used, so this is a request rather than a switch.
    func apply(destination: AudioOutputDestination) {
        let audioSession = AVAudioSession.sharedInstance()

        switch destination {
        case .automatic:
            try? audioSession.setCategory(
                .playback,
                mode: .default,
                options: [.allowBluetoothA2DP, .allowAirPlay]
            )
            try? audioSession.overrideOutputAudioPort(.none)
        case .speaker:
            try? audioSession.setCategory(.playback, mode: .default, options: [])
            try? audioSession.overrideOutputAudioPort(.speaker)
        case .airPlay:
            try? audioSession.setCategory(.playback, mode: .default, options: [.allowAirPlay])
            try? audioSession.overrideOutputAudioPort(.none)
        }
    }

    /// What iOS is playing through now, read from the session rather than assumed.
    var outputName: String {
        let outputs = AVAudioSession.sharedInstance().currentRoute.outputs
        guard let first = outputs.first else { return "Nothing" }
        return first.portName
    }

    func stop() {
        player.stop()
        if engine.isRunning {
            engine.stop()
        }
        engine.disconnectNodeOutput(player)
        isRunning = false
        playbackFormat = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
    }
}
