//
//  ControllerTestModel.swift
//  PlayStream
//

import Foundation

/// What the Controller test screen says about one pad, worked out only from what
/// iOS reports for it. Nothing here is guessed: a pad that reports no battery has
/// no percentage, and a feature the pad does not report is left out.
struct ControllerTestSummary: Equatable {
    var name: String
    /// "78%", or a dash when the pad does not report a battery level.
    var batteryLabel: String
    /// iOS does not tell an app whether a pad is on Bluetooth or a cable, so this
    /// says that the pad is there rather than naming a transport it cannot know.
    var connectionLabel: String
    /// "Extended gamepad" or "Micro gamepad", as the pad's profile reports.
    var profileLabel: String
    var supportsHaptics: Bool
    var supportsAdaptiveTriggers: Bool
    var supportsTouchpad: Bool

    init(controller: ConnectedController) {
        name = controller.name
        if let level = controller.batteryLevel {
            batteryLabel = "\(Int((level * 100).rounded()))%"
        } else {
            batteryLabel = "—"
        }
        connectionLabel = "Connected"
        profileLabel = controller.profileLabel
        supportsHaptics = controller.supportsHaptics
        supportsAdaptiveTriggers = controller.supportsAdaptiveTriggers
        supportsTouchpad = controller.supportsTouchpad
    }

    /// The line under the title: the pad and its battery, as the screen shows them.
    var subtitle: String {
        batteryLabel == "—" ? name : "\(name) · \(batteryLabel)"
    }
}

/// How a pad's live readings are turned into what the screen draws.
enum ControllerTestReadings {
    /// Whether any of the controls in a group is held. The D-pad is one group
    /// because the screen shows it as one control.
    static func isPressed(_ group: [ControllerButton], in state: PadState) -> Bool {
        group.contains { state.pressed.contains($0) }
    }

    /// A trigger's fill, as the fraction of its travel that is squeezed.
    static func triggerFill(_ value: Float) -> Double {
        Double(min(max(value, 0), 1))
    }

    /// A stick's dot, moved from the middle of its well by the axis it reports.
    static func stickOffset(_ point: CGPoint, radius: Double) -> CGSize {
        CGSize(
            width: Double(min(max(point.x, -1), 1)) * radius,
            height: -Double(min(max(point.y, -1), 1)) * radius
        )
    }
}
