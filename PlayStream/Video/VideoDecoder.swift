//
//  VideoDecoder.swift
//  PlayStream
//

import CoreMedia
import Foundation
import VideoToolbox

/// Decodes H.264 and H.265 access units with a VideoToolbox session.
///
/// The session asks the platform for hardware decoding. A decoded frame leaves
/// the decoder as a `CVPixelBuffer` and is handed straight to the renderer, so
/// pixel data is never copied here: the only copy is the compressed access unit
/// VideoToolbox requires in a `CMBlockBuffer`.
final class VideoDecoder {
    struct DecodedFrame {
        var pixelBuffer: CVPixelBuffer
        var presentationTime: CMTime
        var isHDR: Bool
    }

    private var session: VTDecompressionSession?
    private var formatDescription: CMFormatDescription?
    private var configuration: VideoDecoderConfiguration?
    private(set) var lastDecodeTime: TimeInterval = 0
    /// Frames are decoded on the transport task while the player may close the
    /// decoder from the main thread. Recursive, because decoding configures.
    private let lock = NSRecursiveLock()

    deinit {
        invalidate()
    }

    /// Builds a format description from parameter sets (SPS/PPS, or VPS/SPS/PPS)
    /// and opens a decoder for them. Called whenever the parameter sets change.
    func configure(codec: VideoCodec, parameterSets: [Data]) throws {
        let newConfiguration = VideoDecoderConfiguration(codec: codec, parameterSets: parameterSets)
        guard newConfiguration != configuration || session == nil else { return }

        let description = try Self.makeFormatDescription(codec: codec, parameterSets: parameterSets)
        let newSession = try Self.makeSession(formatDescription: description)

        invalidate()
        formatDescription = description
        configuration = newConfiguration
        session = newSession
    }

    func decode(
        _ unit: VideoAccessUnit,
        units: [VideoNALUnit],
        codec: VideoCodec,
        onFrame: @escaping (DecodedFrame) -> Void
    ) throws {
        lock.lock()
        defer { lock.unlock() }

        let parameterSets = units.filter { $0.isParameterSet }.map { $0.data }
        if !parameterSets.isEmpty {
            try configure(codec: codec, parameterSets: parameterSets)
        }

        guard let session, let formatDescription else {
            throw StreamingError.videoDecoderFailed("No parameter sets arrived before the first frame.")
        }

        // Parameter sets live in the format description. A packet that carries
        // nothing else only configures the decoder.
        let payload = NALUnitParser.lengthPrefixed(units.filter { !$0.isParameterSet }.map { $0.data })
        guard !payload.isEmpty else { return }

        let sampleBuffer = try Self.makeSampleBuffer(
            payload: payload,
            formatDescription: formatDescription,
            presentationTime: unit.presentationTime
        )

        let started = Date()
        let status = VTDecompressionSessionDecodeFrame(
            session,
            sampleBuffer: sampleBuffer,
            flags: [],
            infoFlagsOut: nil
        ) { [weak self] status, _, imageBuffer, presentationTime, _ in
            guard status == noErr, let imageBuffer else { return }
            self?.lastDecodeTime = Date().timeIntervalSince(started)
            onFrame(
                DecodedFrame(
                    pixelBuffer: imageBuffer,
                    presentationTime: presentationTime,
                    isHDR: Self.isHDR(imageBuffer)
                )
            )
        }

        guard status == noErr else {
            throw StreamingError.videoDecoderFailed("The decoder rejected the frame (\(status)).")
        }
    }

    func invalidate() {
        lock.lock()
        defer { lock.unlock() }

        if let session {
            VTDecompressionSessionWaitForAsynchronousFrames(session)
            VTDecompressionSessionInvalidate(session)
        }
        session = nil
        formatDescription = nil
        configuration = nil
    }

    // MARK: - Format description

    static func makeFormatDescription(
        codec: VideoCodec,
        parameterSets: [Data]
    ) throws -> CMFormatDescription {
        guard !parameterSets.isEmpty else {
            throw StreamingError.unsupportedParameterSets("No parameter sets arrived.")
        }

        // Parameter sets are a few dozen bytes; they are copied once into a
        // stable allocation VideoToolbox can read while it builds the description.
        var storage: [UnsafeMutablePointer<UInt8>] = []
        var pointers: [UnsafePointer<UInt8>] = []
        var sizes: [Int] = []

        for data in parameterSets {
            let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: max(data.count, 1))
            data.copyBytes(to: buffer, count: data.count)
            storage.append(buffer)
            pointers.append(UnsafePointer(buffer))
            sizes.append(data.count)
        }
        defer { storage.forEach { $0.deallocate() } }

        var description: CMFormatDescription?
        let status: OSStatus = pointers.withUnsafeMutableBufferPointer { pointerBuffer in
            sizes.withUnsafeMutableBufferPointer { sizeBuffer in
                switch codec {
                case .h264:
                    return CMVideoFormatDescriptionCreateFromH264ParameterSets(
                        allocator: kCFAllocatorDefault,
                        parameterSetCount: pointerBuffer.count,
                        parameterSetPointers: pointerBuffer.baseAddress!,
                        parameterSetSizes: sizeBuffer.baseAddress!,
                        nalUnitHeaderLength: 4,
                        formatDescriptionOut: &description
                    )
                case .h265:
                    return CMVideoFormatDescriptionCreateFromHEVCParameterSets(
                        allocator: kCFAllocatorDefault,
                        parameterSetCount: pointerBuffer.count,
                        parameterSetPointers: pointerBuffer.baseAddress!,
                        parameterSetSizes: sizeBuffer.baseAddress!,
                        nalUnitHeaderLength: 4,
                        extensions: nil,
                        formatDescriptionOut: &description
                    )
                }
            }
        }

        guard status == noErr, let description else {
            throw StreamingError.unsupportedParameterSets(
                "The \(codec.displayName) parameter sets were rejected (\(status))."
            )
        }
        return description
    }

    private static func makeSession(
        formatDescription: CMFormatDescription
    ) throws -> VTDecompressionSession {
        let specification: [CFString: Any] = [
            kVTVideoDecoderSpecification_EnableHardwareAcceleratedVideoDecoder: true
        ]
        let attributes: [CFString: Any] = [
            kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
            kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary,
            kCVPixelBufferMetalCompatibilityKey: true
        ]

        var session: VTDecompressionSession?
        let status = VTDecompressionSessionCreate(
            allocator: kCFAllocatorDefault,
            formatDescription: formatDescription,
            decoderSpecification: specification as CFDictionary,
            imageBufferAttributes: attributes as CFDictionary,
            outputCallback: nil,
            decompressionSessionOut: &session
        )

        guard status == noErr, let session else {
            throw StreamingError.videoDecoderFailed(
                "No decoder could be opened for this stream (\(status))."
            )
        }
        return session
    }

    // MARK: - Sample construction

    private static func makeSampleBuffer(
        payload: Data,
        formatDescription: CMFormatDescription,
        presentationTime: CMTime
    ) throws -> CMSampleBuffer {
        var blockBuffer: CMBlockBuffer?
        let createStatus = CMBlockBufferCreateWithMemoryBlock(
            allocator: kCFAllocatorDefault,
            memoryBlock: nil,
            blockLength: payload.count,
            blockAllocator: kCFAllocatorDefault,
            customBlockSource: nil,
            offsetToData: 0,
            dataLength: payload.count,
            flags: 0,
            blockBufferOut: &blockBuffer
        )
        guard createStatus == kCMBlockBufferNoErr, let blockBuffer else {
            throw StreamingError.videoDecoderFailed("The frame buffer could not be created (\(createStatus)).")
        }

        let copyStatus: OSStatus = payload.withUnsafeBytes { raw in
            guard let base = raw.baseAddress else { return OSStatus(-1) }
            return CMBlockBufferReplaceDataBytes(
                with: base,
                blockBuffer: blockBuffer,
                offsetIntoDestination: 0,
                dataLength: payload.count
            )
        }
        guard copyStatus == kCMBlockBufferNoErr else {
            throw StreamingError.videoDecoderFailed("The frame data could not be placed (\(copyStatus)).")
        }

        var timing = CMSampleTimingInfo(
            duration: .invalid,
            presentationTimeStamp: presentationTime,
            decodeTimeStamp: .invalid
        )
        var sampleSize = payload.count
        var sampleBuffer: CMSampleBuffer?
        let status = CMSampleBufferCreateReady(
            allocator: kCFAllocatorDefault,
            dataBuffer: blockBuffer,
            formatDescription: formatDescription,
            sampleCount: 1,
            sampleTimingEntryCount: 1,
            sampleTimingArray: &timing,
            sampleSizeEntryCount: 1,
            sampleSizeArray: &sampleSize,
            sampleBufferOut: &sampleBuffer
        )
        guard status == noErr, let sampleBuffer else {
            throw StreamingError.videoDecoderFailed("The frame could not be wrapped for decoding (\(status)).")
        }
        return sampleBuffer
    }

    /// True when the decoder produced an HDR buffer rather than SDR.
    static func isHDR(_ buffer: CVPixelBuffer) -> Bool {
        guard let transfer = CVBufferCopyAttachment(
            buffer,
            kCVImageBufferTransferFunctionKey,
            nil
        ) as? String else {
            return false
        }
        return transfer == (kCVImageBufferTransferFunction_SMPTE_ST_2084_PQ as String)
            || transfer == (kCVImageBufferTransferFunction_ITU_R_2100_HLG as String)
    }
}

private struct VideoDecoderConfiguration: Equatable {
    var codec: VideoCodec
    var parameterSets: [Data]
}
