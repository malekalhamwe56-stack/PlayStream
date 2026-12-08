//
//  AudioDecoder.swift
//  PlayStream
//

import AVFoundation
import Foundation

/// Turns the console's audio packets into buffers `AudioOutput` can play.
///
/// Linear PCM is copied into a float buffer. AAC is decoded by `AVAudioConverter`,
/// the platform's own decoder; it needs the stream's decoder configuration to
/// build a source format, so a stream that arrives without one is reported
/// instead of being played as noise.
final class AudioDecoder {
    private var converter: AVAudioConverter?
    private var outputFormat: AVAudioFormat?
    private var sourceFormat: AudioStreamFormat?

    func prepare(_ streamFormat: AudioStreamFormat) throws -> AudioOutput.PlaybackFormat {
        guard streamFormat.isValid else {
            throw StreamingError.audioDecoderFailed("The stream's audio format is not usable.")
        }

        guard let output = AVAudioFormat(
            commonFormat: .pcmFormatFloat32,
            sampleRate: streamFormat.sampleRate,
            channels: AVAudioChannelCount(streamFormat.channelCount),
            interleaved: false
        ) else {
            throw StreamingError.audioDecoderFailed("This device does not support the stream's audio format.")
        }

        switch streamFormat.codec {
        case .pcm16:
            converter = nil

        case .aacLC:
            guard let configuration = streamFormat.decoderConfiguration else {
                throw StreamingError.audioDecoderFailed(
                    "The console's AAC audio arrived without the decoder configuration it needs."
                )
            }
            var description = AudioStreamBasicDescription(
                mSampleRate: streamFormat.sampleRate,
                mFormatID: kAudioFormatMPEG4AAC,
                mFormatFlags: 0,
                mBytesPerPacket: 0,
                mFramesPerPacket: 1024,
                mBytesPerFrame: 0,
                mChannelsPerFrame: streamFormat.channelCount,
                mBitsPerChannel: 0,
                mReserved: 0
            )
            guard let source = AVAudioFormat(streamDescription: &description) else {
                throw StreamingError.audioDecoderFailed("The AAC decoder configuration could not be read.")
            }
            // The console's own configuration is the cookie the decoder needs, so
            // the AAC stream is read exactly as it was sent.
            source.magicCookie = configuration
            guard let newConverter = AVAudioConverter(from: source, to: output) else {
                throw StreamingError.audioDecoderFailed("No AAC decoder is available for this stream.")
            }
            converter = newConverter
        }

        sourceFormat = streamFormat
        outputFormat = output
        return AudioOutput.PlaybackFormat(
            sampleRate: streamFormat.sampleRate,
            channelCount: streamFormat.channelCount
        )
    }

    func decode(_ unit: AudioAccessUnit) throws -> AVAudioPCMBuffer? {
        guard let format = outputFormat, let sourceFormat else {
            throw StreamingError.audioDecoderFailed("The audio decoder has no format yet.")
        }

        if let converter {
            return try decodeCompressed(unit, with: converter, output: format)
        }

        guard sourceFormat.codec == .pcm16 else { return nil }
        return Self.decodePCM16(unit.data, format: format, channels: sourceFormat.channelCount)
    }

    func invalidate() {
        converter = nil
        sourceFormat = nil
        outputFormat = nil
    }

    // MARK: - Internals

    private func decodeCompressed(
        _ unit: AudioAccessUnit,
        with converter: AVAudioConverter,
        output format: AVAudioFormat
    ) throws -> AVAudioPCMBuffer? {
        let compressed = AVAudioCompressedBuffer(
            format: converter.inputFormat,
            packetCapacity: 1,
            maximumPacketSize: max(unit.data.count, 1)
        )
        unit.data.withUnsafeBytes { raw in
            guard let base = raw.baseAddress else { return }
            compressed.data.copyMemory(from: base, byteCount: unit.data.count)
        }
        compressed.byteLength = UInt32(unit.data.count)
        compressed.packetCount = 1

        let capacity = AVAudioFrameCount(max(format.sampleRate / 20, 1024))
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity) else {
            throw StreamingError.audioDecoderFailed("The audio buffer could not be created.")
        }

        var supplied = false
        var conversionError: NSError?
        converter.convert(to: buffer, error: &conversionError) { _, status in
            if supplied {
                status.pointee = .noDataNow
                return nil
            }
            supplied = true
            status.pointee = .haveData
            return compressed
        }

        if let conversionError {
            throw StreamingError.audioDecoderFailed(conversionError.localizedDescription)
        }
        return buffer.frameLength > 0 ? buffer : nil
    }

    /// Copies interleaved signed 16-bit samples into a playable float buffer.
    static func decodePCM16(
        _ data: Data,
        format: AVAudioFormat,
        channels: UInt32
    ) -> AVAudioPCMBuffer? {
        let channelCount = Int(channels)
        guard channelCount > 0 else { return nil }

        let frameCount = data.count / MemoryLayout<Int16>.size / channelCount
        guard frameCount > 0,
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frameCount)),
              let destination = buffer.floatChannelData
        else {
            return nil
        }

        data.withUnsafeBytes { raw in
            let samples = raw.bindMemory(to: Int16.self)
            for frame in 0..<frameCount {
                for channel in 0..<channelCount {
                    let index = frame * channelCount + channel
                    guard index < samples.count else { continue }
                    destination[channel][frame] = Float(Int16(littleEndian: samples[index])) / 32_768
                }
            }
        }

        buffer.frameLength = AVAudioFrameCount(frameCount)
        return buffer
    }
}
