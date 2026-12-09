//
//  FrameRenderer.swift
//  PlayStream
//

import AVFoundation
import CoreMedia
import QuartzCore
import UIKit

/// Shows decoded frames in an `AVSampleBufferDisplayLayer`.
///
/// The decoder's pixel buffer is wrapped in a sample buffer and handed to the
/// system's own video layer, which does the colour conversion, the HDR handling
/// and the letterboxing on the GPU, and puts each frame on screen only once it
/// is ready. An earlier version drew with Core Image into a `CAMetalLayer` and
/// presented the drawable before the GPU had finished writing it, which showed
/// a solid, wrongly coloured picture.
final class FrameRenderer {
    let displayLayer = AVSampleBufferDisplayLayer()

    init() {
        displayLayer.videoGravity = .resizeAspect
        displayLayer.backgroundColor = UIColor.black.cgColor
        displayLayer.isOpaque = true
    }

    /// Sizes the layer for a view of this size. Called from the host view's
    /// layout, so the picture always matches what is on screen.
    func layout(in size: CGSize, scale: CGFloat) {
        guard size.width > 0, size.height > 0, scale > 0 else { return }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        displayLayer.frame = CGRect(origin: .zero, size: size)
        displayLayer.contentsScale = scale
        CATransaction.commit()
    }

    /// Shows one frame as soon as the layer can take it. `isHDR` is carried by
    /// the buffer's own colour attachments, which the layer reads itself.
    func present(_ buffer: CVPixelBuffer, isHDR: Bool) {
        guard CVPixelBufferGetWidth(buffer) > 0, CVPixelBufferGetHeight(buffer) > 0 else { return }

        var description: CMVideoFormatDescription?
        let descriptionStatus = CMVideoFormatDescriptionCreateForImageBuffer(
            allocator: kCFAllocatorDefault,
            imageBuffer: buffer,
            formatDescriptionOut: &description
        )
        guard descriptionStatus == noErr, let description else { return }

        var timing = CMSampleTimingInfo(
            duration: .invalid,
            presentationTimeStamp: CMClockGetTime(CMClockGetHostTimeClock()),
            decodeTimeStamp: .invalid
        )
        var sample: CMSampleBuffer?
        let sampleStatus = CMSampleBufferCreateReadyWithImageBuffer(
            allocator: kCFAllocatorDefault,
            imageBuffer: buffer,
            formatDescription: description,
            sampleTiming: &timing,
            sampleBufferOut: &sample
        )
        guard sampleStatus == noErr, let sample else { return }

        // The player paces frames itself, so the layer must not wait for a clock.
        if let attachments = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: true),
           CFArrayGetCount(attachments) > 0 {
            let first = unsafeBitCast(CFArrayGetValueAtIndex(attachments, 0), to: CFMutableDictionary.self)
            CFDictionarySetValue(
                first,
                Unmanaged.passUnretained(kCMSampleAttachmentKey_DisplayImmediately).toOpaque(),
                Unmanaged.passUnretained(kCFBooleanTrue).toOpaque()
            )
        }

        let renderer = displayLayer.sampleBufferRenderer
        if renderer.status == .failed {
            renderer.flush()
        }
        renderer.enqueue(sample)
    }
}
