//
//  ControllerInput.swift
//  PlayStream
//

import CoreGraphics
import Foundation

/// Every control a PlayStation pad has that the app maps. The names follow the
/// console's face buttons, not the controller's physical labels.
enum ControllerButton: String, CaseIterable, Codable, Identifiable {
    case cross
    case circle
    case square
    case triangle
    case up
    case down
    case left
    case right
    case l1
    case r1
    case l2
    case r2
    case l3
    case r3
    case options
    case create
    case touchpad

    var id: String { rawValue }

    var title: String {
        switch self {
        case .cross: return "Cross"
        case .circle: return "Circle"
        case .square: return "Square"
        case .triangle: return "Triangle"
        case .up: return "Up"
        case .down: return "Down"
        case .left: return "Left"
        case .right: return "Right"
        case .l1: return "L1"
        case .r1: return "R1"
        case .l2: return "L2"
        case .r2: return "R2"
        case .l3: return "L3"
        case .r3: return "R3"
        case .options: return "Options"
        case .create: return "Create"
        case .touchpad: return "Touchpad"
        }
    }

    var symbolName: String {
        switch self {
        case .cross: return "xmark"
        case .circle: return "circle"
        case .square: return "square"
        case .triangle: return "triangle"
        case .up: return "chevron.up"
        case .down: return "chevron.down"
        case .left: return "chevron.left"
        case .right: return "chevron.right"
        case .l1, .l2, .l3: return "l.joystick"
        case .r1, .r2, .r3: return "r.joystick"
        case .options: return "line.3.horizontal"
        case .create: return "square.and.pencil"
        case .touchpad: return "rectangle.and.hand.point.up.left"
        }
    }
}

/// A position on the pad's touch surface, in the surface's own 0...1 space.
struct TouchpadContact: Equatable {
    var x: Float
    var y: Float
    var isTouching: Bool
}

/// What a pad reports at one instant. Analog values are kept as they are: a stick
/// axis is a float in -1...1 and a trigger is a float in 0...1, all the way to the
/// transport. Nothing here rounds a control to on or off.
struct ControllerInput: Equatable {
    var leftStick: CGPoint = .zero
    var rightStick: CGPoint = .zero
    var leftTrigger: Float = 0
    var rightTrigger: Float = 0
    var buttons: Set<ControllerButton> = []
    var touchpad: TouchpadContact?
    /// The PS button. It is not part of the remappable set: the player screen
    /// has its own button for it.
    var isHomePressed = false

    var isNeutral: Bool {
        leftStick == .zero
            && rightStick == .zero
            && leftTrigger == 0
            && rightTrigger == 0
            && buttons.isEmpty
            && (touchpad?.isTouching != true)
            && !isHomePressed
    }
}

/// What a pad's profile reports, before the user's dead zone, sensitivity and
/// remapping are applied.
struct PadState: Equatable {
    var leftStick: CGPoint = .zero
    var rightStick: CGPoint = .zero
    var leftTrigger: Float = 0
    var rightTrigger: Float = 0
    var pressed: Set<ControllerButton> = []
    var touchpad: TouchpadContact?
}

/// Rumble and trigger feedback a transport forwards from the console.
struct HapticFeedback: Equatable {
    /// The low-frequency (handle) motor, 0...1.
    var lowFrequency: Float
    /// The high-frequency (trigger) motor, 0...1.
    var highFrequency: Float
    var duration: TimeInterval
    /// Set when the console also drives the trigger's resistance, which only a
    /// pad with adaptive triggers can show.
    var triggerResistance: Float?
}
