//
//  ControllerInputMapper.swift
//  PlayStream
//

import CoreGraphics
import Foundation

/// Turns what a pad reports into the input the console receives.
///
/// It is a value type with no framework dependency, so the mapping can be tested
/// exactly: dead zone, sensitivity, vertical inversion and the button remapping
/// all happen here, in one place, and nothing else in the app rewrites a value.
struct ControllerInputMapper {
    var settings: ControllerSettings

    func makeInput(from state: PadState) -> ControllerInput {
        ControllerInput(
            leftStick: settings.transform(state.leftStick),
            rightStick: settings.transform(state.rightStick),
            leftTrigger: Self.clamp(state.leftTrigger),
            rightTrigger: Self.clamp(state.rightTrigger),
            buttons: Set(state.pressed.map { settings.remapped($0) }),
            touchpad: state.touchpad
        )
    }

    private static func clamp(_ value: Float) -> Float {
        min(max(value, 0), 1)
    }
}
