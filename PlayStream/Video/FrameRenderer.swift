//
//  FrameRenderer.swift
//  PlayStream
//

import CoreImage
import QuartzCore
import UIKit

/// Draws decoded frames into a `CAMetalLayer`.
///
/// The pixel buffer is handed to a `CIContext` that shares the layer's Metal
/// device, so the frame is drawn by the GPU straight from the decoder's IOSurface
/// and never round-tripped through a bitmap. The layer is letterboxed by the
/// renderer itself so the video keeps its aspect ratio.
final class FrameRenderer {
    let metalLayer = CAMetalLayer()

    private let context: CIContext
    private var drawableSize: CGSize = .zero
    private var lastSize: CGSize = .zero
    private var lastScale: CGFloat = 0

    init() {
        let device = MTLCreateSystemDefaultDevice()
        context = device.map { CIContext(mtlDevice: $0) } ?? CIContext()

        metalLayer.device = device
        metalLayer.pixelFormat = .bgra8Unorm
        metalLayer.framebufferOnly = true
        metalLayer.isOpaque = true
        metalLayer.backgroundColor = UIColor.black.cgColor
    }

    /// Sizes the layer for a view of this size. Called from the host view's
    /// layout, so the drawable always matches what is on screen.
    func layout(in size: CGSize, scale: CGFloat) {
        guard size.width > 0, size.height > 0, scale > 0 else { return }
        guard size != lastSize || scale != lastScale else { return }

        lastSize = size
        lastScale = scale
        drawableSize = CGSize(width: size.width * scale, height: size.height * scale)
        metalLayer.frame = CGRect(origin: .zero, size: size)
        metalLayer.drawableSize = drawableSize
    }

    /// Draws one frame, fitted inside the drawable with black around it.
    func present(_ buffer: CVPixelBuffer, isHDR: Bool) {
        let width = CVPixelBufferGetWidth(buffer)
        let height = CVPixelBufferGetHeight(buffer)
        guard width > 0, height > 0, drawableSize.width > 0, drawableSize.height > 0 else { return }

        metalLayer.wantsExtendedDynamicRangeContent = isHDR
        metalLayer.colorspace = isHDR
            ? CGColorSpace(name: CGColorSpace.itur_2100_PQ)
            : CGColorSpaceCreateDeviceRGB()

        guard let drawable = metalLayer.nextDrawable() else { return }

        let scale = min(
            drawableSize.width / CGFloat(width),
            drawableSize.height / CGFloat(height)
        )
        let fitted = CGSize(width: CGFloat(width) * scale, height: CGFloat(height) * scale)
        let originX = (drawableSize.width - fitted.width) / 2
        let originY = (drawableSize.height - fitted.height) / 2

        let image = CIImage(cvPixelBuffer: buffer)
            .transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            .transformed(by: CGAffineTransform(translationX: originX, y: originY))

        context.render(
            image,
            to: drawable.texture,
            commandBuffer: nil,
            bounds: CGRect(origin: .zero, size: drawableSize),
            colorSpace: metalLayer.colorspace ?? CGColorSpaceCreateDeviceRGB()
        )
        drawable.present()
    }
}
