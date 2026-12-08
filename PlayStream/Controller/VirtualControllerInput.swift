//
//  VirtualControllerInput.swift
//  PlayStream
//

import CoreGraphics
import Foundation

/// A touch the on-screen pad reports, in normalised coordinates (0...1).
struct VirtualControllerTouch: Equatable {
    enum Phase: Equatable {
        case began
        case moved
        case ended
    }

    var identifier: Int
    var phase: Phase
    /// Where the finger is now, in the pad's own 0...1 space.
    var point: CGPoint
}

enum VirtualControllerHitTester {
    /// The control under a point, with the controls that were added later
    /// winning when two overlap.
    static func control(
        at point: CGPoint,
        in layout: VirtualControllerLayout
    ) -> VirtualControlKind? {
        guard point.x >= 0, point.x <= 1, point.y >= 0, point.y <= 1 else { return nil }
        return layout.frames().reversed().first { $0.rect.contains(point) }?.kind
    }
}

/// Builds the input the console receives from what the on-screen pad reports.
///
/// Every touch is followed on its own: a stick keeps the point the thumb first
/// landed on and reports how far it moved from there, and a button or a direction
/// is held while any finger stays on it. A stick and a button therefore work at
/// the same moment, and the values stay analog all the way through.
final class VirtualControllerInputModel {
    private struct ActiveTouch {
        let kind: VirtualControlKind
        let origin: CGPoint
        var point: CGPoint
    }

    private var touches: [Int: ActiveTouch] = [:]
    private var layout: VirtualControllerLayout = .default

    /// Called after every change with the input the pad now reports.
    var onChange: ((ControllerInput) -> Void)?

    var input: ControllerInput {
        makeInput()
    }

    func apply(_ touch: VirtualControllerTouch, in layout: VirtualControllerLayout) {
        self.layout = layout

        switch touch.phase {
        case .began:
            guard let kind = VirtualControllerHitTester.control(at: touch.point, in: layout) else { return }
            touches[touch.identifier] = ActiveTouch(
                kind: kind,
                origin: touch.point,
                point: touch.point
            )
        case .moved:
            guard var active = touches[touch.identifier] else {
                apply(VirtualControllerTouch(identifier: touch.identifier, phase: .began, point: touch.point), in: layout)
                return
            }
            active.point = touch.point
            touches[touch.identifier] = active
        case .ended:
            touches[touch.identifier] = nil
        }

        onChange?(makeInput())
    }

    func clear() {
        touches.removeAll()
        onChange?(makeInput())
    }

    // MARK: - Building the input

    private func makeInput() -> ControllerInput {
        var input = ControllerInput()
        var pressed: Set<ControllerButton> = []

        for (_, touch) in touches {
            switch touch.kind {
            case .leftStick:
                input.leftStick = stickVector(for: touch)
            case .rightStick:
                input.rightStick = stickVector(for: touch)
            case .dpad:
                if let direction = Self.dpadDirection(for: touch) {
                    pressed.insert(direction)
                }
            case .touchpad:
                let frame = layout.frame(for: .touchpad)?.rect ?? CGRect(x: 0, y: 0, width: 1, height: 1)
                input.touchpad = TouchpadContact(
                    x: Float(Self.localX(touch.point, in: frame)),
                    y: Float(Self.localY(touch.point, in: frame)),
                    isTouching: true
                )
            default:
                if let button = touch.kind.button {
                    pressed.insert(button)
                }
                if touch.kind == .l2 {
                    input.leftTrigger = max(input.leftTrigger, 1)
                }
                if touch.kind == .r2 {
                    input.rightTrigger = max(input.rightTrigger, 1)
                }
            }
        }

        input.buttons = pressed
        return input
    }

    /// The stick reports the movement of the thumb from where it first landed,
    /// so the well is wherever the finger touched down.
    private func stickVector(for touch: ActiveTouch) -> CGPoint {
        let frame = layout.frame(for: touch.kind)?.rect ?? CGRect(x: 0, y: 0, width: 1, height: 1)
        let radius = max(min(frame.width, frame.height) / 2, 0.001)

        let deltaX = touch.point.x - touch.origin.x
        // A finger below its landing point pushes the stick down, and a stick
        // reports up as positive, so the vertical axis is flipped.
        let deltaY = -(touch.point.y - touch.origin.y)

        let magnitude = hypot(deltaX / radius, deltaY / radius)
        guard magnitude > 0 else { return .zero }

        let limited = min(magnitude, 1)
        return CGPoint(
            x: (deltaX / radius) / magnitude * limited,
            y: (deltaY / radius) / magnitude * limited
        )
    }

    private static func dpadDirection(for touch: ActiveTouch) -> ControllerButton? {
        let deltaX = touch.point.x - touch.origin.x
        let deltaY = touch.point.y - touch.origin.y
        guard hypot(deltaX, deltaY) > 0.012 else { return nil }

        if abs(deltaX) > abs(deltaY) {
            return deltaX > 0 ? .right : .left
        }
        return deltaY > 0 ? .down : .up
    }

    private static func localX(_ point: CGPoint, in frame: CGRect) -> Double {
        let width = max(frame.width, 0.001)
        return min(max(Double((point.x - frame.minX) / width), 0), 1)
    }

    private static func localY(_ point: CGPoint, in frame: CGRect) -> Double {
        let height = max(frame.height, 0.001)
        return min(max(Double((point.y - frame.minY) / height), 0), 1)
    }
}
