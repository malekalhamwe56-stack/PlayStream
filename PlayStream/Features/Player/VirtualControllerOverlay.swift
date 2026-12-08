//
//  VirtualControllerOverlay.swift
//  PlayStream
//

import SwiftUI
import UIKit

/// The on-screen pad, drawn over the video.
///
/// Each control is drawn from the saved layout and every finger is followed on its
/// own by a UIKit touch surface, so a stick and a button work at the same moment.
struct VirtualControllerOverlay: View {
    @ObservedObject var model: VirtualControllerViewModel
    /// Tapping the space between the controls does what a tap on the video does.
    var onBackgroundTap: () -> Void = {}

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size

            ZStack {
                ForEach(model.layout.frames()) { frame in
                    controlView(frame, size: size)
                }

                MultiTouchSurface(
                    hitsControl: { point in
                        VirtualControllerHitTester.control(at: point, in: model.layout) != nil
                    },
                    onTouches: { touches in
                        model.handle(touches)
                    },
                    onBackgroundTap: onBackgroundTap
                )
            }
            .opacity(model.layout.opacity)
        }
    }

    @ViewBuilder
    private func controlView(_ frame: VirtualControlFrame, size: CGSize) -> some View {
        let rect = frame.rect(in: size)
        let isPressed = pressed(frame.kind)

        switch frame.kind {
        case .leftStick:
            StickWell(title: "L", vector: model.input.leftStick)
                .frame(width: rect.width, height: rect.height)
                .position(x: rect.midX, y: rect.midY)
        case .rightStick:
            StickWell(title: "R", vector: model.input.rightStick)
                .frame(width: rect.width, height: rect.height)
                .position(x: rect.midX, y: rect.midY)
        case .dpad:
            DPadCluster(pressed: model.input.buttons)
                .frame(width: rect.width, height: rect.height)
                .position(x: rect.midX, y: rect.midY)
        case .touchpad:
            TouchpadStrip(contact: model.input.touchpad)
                .frame(width: rect.width, height: rect.height)
                .position(x: rect.midX, y: rect.midY)
        default:
            KeyCap(
                title: frame.kind.title,
                symbolName: frame.kind.symbolName,
                isPressed: isPressed
            )
            .frame(width: rect.width, height: rect.height)
            .position(x: rect.midX, y: rect.midY)
        }
    }

    private func pressed(_ kind: VirtualControlKind) -> Bool {
        switch kind {
        case .l2:
            return model.input.leftTrigger > 0
        case .r2:
            return model.input.rightTrigger > 0
        default:
            guard let button = kind.button else { return false }
            return model.input.buttons.contains(button)
        }
    }
}

// MARK: - Controls

private struct StickWell: View {
    var title: String
    var vector: CGPoint

    var body: some View {
        GeometryReader { proxy in
            let diameter = min(proxy.size.width, proxy.size.height)
            let radius = diameter / 2

            ZStack {
                Circle()
                    .fill(Color.white.opacity(0.08))
                Circle()
                    .strokeBorder(Color.white.opacity(0.35), lineWidth: 1.5)

                Circle()
                    .fill(Palette.accent.opacity(0.55))
                    .frame(width: diameter * 0.42, height: diameter * 0.42)
                    .overlay(Circle().strokeBorder(Palette.accentBright, lineWidth: 1.5))
                    .offset(
                        x: CGFloat(vector.x) * radius * 0.58,
                        y: CGFloat(vector.y) * radius * 0.58
                    )

                Text(title)
                    .font(.system(size: max(diameter * 0.14, 9), weight: .bold))
                    .foregroundStyle(Color.white.opacity(0.45))
                    .offset(y: radius * 0.72)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .accessibilityHidden(true)
    }
}

private struct DPadCluster: View {
    var pressed: Set<ControllerButton>

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let height = proxy.size.height
            let barWidth = width * 0.33

            ZStack {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.white.opacity(0.10))
                    .frame(width: barWidth, height: height)
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.white.opacity(0.10))
                    .frame(width: width, height: barWidth)

                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(pressed.contains(.up) ? Palette.accent.opacity(0.8) : Color.white.opacity(0.22))
                    .frame(width: barWidth, height: height * 0.33)
                    .offset(y: -height * 0.335)
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(pressed.contains(.down) ? Palette.accent.opacity(0.8) : Color.white.opacity(0.22))
                    .frame(width: barWidth, height: height * 0.33)
                    .offset(y: height * 0.335)
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(pressed.contains(.left) ? Palette.accent.opacity(0.8) : Color.white.opacity(0.22))
                    .frame(width: width * 0.33, height: barWidth)
                    .offset(x: -width * 0.335)
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(pressed.contains(.right) ? Palette.accent.opacity(0.8) : Color.white.opacity(0.22))
                    .frame(width: width * 0.33, height: barWidth)
                    .offset(x: width * 0.335)
            }
            .frame(width: width, height: height)
        }
        .accessibilityHidden(true)
    }
}

private struct TouchpadStrip: View {
    var contact: TouchpadContact?

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.white.opacity(0.10))
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.30), lineWidth: 1)

                if let contact, contact.isTouching {
                    Circle()
                        .fill(Palette.accent.opacity(0.85))
                        .frame(width: 10, height: 10)
                        .offset(
                            x: CGFloat(contact.x) * proxy.size.width - 5,
                            y: CGFloat(contact.y) * proxy.size.height - 5
                        )
                }
            }
        }
        .accessibilityHidden(true)
    }
}

private struct KeyCap: View {
    var title: String
    var symbolName: String?
    var isPressed: Bool

    var body: some View {
        GeometryReader { proxy in
            let diameter = min(proxy.size.width, proxy.size.height)

            ZStack {
                Capsule(style: .continuous)
                    .fill(isPressed ? Palette.accent.opacity(0.75) : Color.white.opacity(0.12))
                Capsule(style: .continuous)
                    .strokeBorder(Color.white.opacity(0.32), lineWidth: 1)

                if let symbolName {
                    Image(systemName: symbolName)
                        .font(.system(size: diameter * 0.34, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.85))
                } else {
                    Text(title)
                        .font(.system(size: max(diameter * 0.3, 8), weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.85))
                        .minimumScaleFactor(0.5)
                        .lineLimit(1)
                }
            }
        }
        .accessibilityLabel(title)
    }
}

// MARK: - Multi-touch

/// Reports every finger on its own, which a SwiftUI gesture cannot do.
struct MultiTouchSurface: UIViewRepresentable {
    var hitsControl: (CGPoint) -> Bool
    var onTouches: ([VirtualControllerTouch]) -> Void
    var onBackgroundTap: () -> Void

    func makeUIView(context: Context) -> MultiTouchSurfaceView {
        let view = MultiTouchSurfaceView()
        view.hitsControl = hitsControl
        view.onTouches = onTouches
        view.onBackgroundTap = onBackgroundTap
        return view
    }

    func updateUIView(_ uiView: MultiTouchSurfaceView, context: Context) {
        uiView.hitsControl = hitsControl
        uiView.onTouches = onTouches
        uiView.onBackgroundTap = onBackgroundTap
    }
}

final class MultiTouchSurfaceView: UIView {
    var hitsControl: ((CGPoint) -> Bool)?
    var onTouches: (([VirtualControllerTouch]) -> Void)?
    var onBackgroundTap: (() -> Void)?

    private var identifiers: [ObjectIdentifier: Int] = [:]
    private var nextIdentifier = 1

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        backgroundColor = .clear
        isOpaque = false
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        isMultipleTouchEnabled = true
        backgroundColor = .clear
        isOpaque = false
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        report(touches, phase: .began)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        report(touches, phase: .moved)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        report(touches, phase: .ended)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        report(touches, phase: .ended)
    }

    private func report(_ touches: Set<UITouch>, phase: VirtualControllerTouch.Phase) {
        guard bounds.width > 0, bounds.height > 0 else { return }

        var events: [VirtualControllerTouch] = []
        var missedEveryControl = true

        for touch in touches {
            let identifier = identifier(for: touch)
            let location = touch.location(in: self)
            let point = CGPoint(
                x: location.x / bounds.width,
                y: location.y / bounds.height
            )

            if hitsControl?(point) == false {
                if phase == .ended {
                    identifiers[ObjectIdentifier(touch)] = nil
                }
                continue
            }

            missedEveryControl = false
            events.append(
                VirtualControllerTouch(identifier: identifier, phase: phase, point: point)
            )
            if phase == .ended {
                identifiers[ObjectIdentifier(touch)] = nil
            }
        }

        if !events.isEmpty {
            onTouches?(events)
        }

        // A tap that misses every control behaves like a tap on the video, so the
        // player's controls can still be brought back.
        if phase == .began, missedEveryControl, touches.count > 0 {
            onBackgroundTap?()
        }
    }

    private func identifier(for touch: UITouch) -> Int {
        let key = ObjectIdentifier(touch)
        if let existing = identifiers[key] {
            return existing
        }
        let identifier = nextIdentifier
        nextIdentifier += 1
        identifiers[key] = identifier
        return identifier
    }
}
