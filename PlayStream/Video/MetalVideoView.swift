//
//  MetalVideoView.swift
//  PlayStream
//

import SwiftUI
import UIKit

/// Hosts the renderer's `CAMetalLayer` and keeps it sized to the view.
struct MetalVideoView: UIViewRepresentable {
    let renderer: FrameRenderer

    func makeUIView(context: Context) -> MetalHostView {
        let view = MetalHostView()
        view.backgroundColor = .black
        view.renderer = renderer
        view.layer.addSublayer(renderer.metalLayer)
        return view
    }

    func updateUIView(_ uiView: MetalHostView, context: Context) {
        uiView.renderer = renderer
        uiView.setNeedsLayout()
    }

    static func dismantleUIView(_ uiView: MetalHostView, coordinator: ()) {
        uiView.layer.sublayers?.forEach { $0.removeFromSuperlayer() }
    }
}

final class MetalHostView: UIView {
    var renderer: FrameRenderer?

    override func layoutSubviews() {
        super.layoutSubviews()
        let scale = window?.screen.scale ?? traitCollection.displayScale
        renderer?.layout(in: bounds.size, scale: scale > 0 ? scale : 2)
    }
}
