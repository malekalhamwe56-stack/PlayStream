//
//  PadHandler.swift
//  PlayStream
//

import CoreHaptics
import Foundation
import GameController

/// Reads one physical pad.
///
/// The handler keeps the values GameController reports and rebuilds the pad's
/// state on every change, so a stick and a button pressed at the same moment are
/// reported together, and an analog axis keeps its full resolution.
final class PadHandler {
    private weak var controller: GCController?
    private let onChange: (PadState) -> Void

    private var state = PadState()
    private var hapticEngine: CHHapticEngine?
    private var isTouchpadButtonPressed = false

    init(controller: GCController, onChange: @escaping (PadState) -> Void) {
        self.controller = controller
        self.onChange = onChange
    }

    func begin() {
        guard let controller else { return }

        if let extended = controller.extendedGamepad {
            wire(extended)
        } else if let micro = controller.microGamepad {
            wire(micro)
        }

        if let dualSense = controller.physicalInputProfile as? GCDualSenseGamepad {
            wireTouchpad(position: dualSense.touchpadPrimary, pressed: dualSense.touchpadButton)
        } else if let dualShock = controller.physicalInputProfile as? GCDualShockGamepad {
            wireTouchpad(position: dualShock.touchpadPrimary, pressed: dualShock.touchpadButton)
        }

        prepareHaptics()
    }

    /// A PlayStation pad reports its touch surface as two contacts. The first
    /// contact's axes are the position the protocol sends, and the press on the
    /// surface itself is what says a finger is on it.
    private func wireTouchpad(
        position: GCControllerDirectionPad,
        pressed: GCControllerButtonInput
    ) {
        let update = { [weak self] in
            guard let self else { return }
            self.state.touchpad = TouchpadContact(
                x: position.xAxis.value,
                y: position.yAxis.value,
                isTouching: pressed.isPressed
            )
            self.publish()
        }

        position.xAxis.valueChangedHandler = { _, _ in update() }
        position.yAxis.valueChangedHandler = { _, _ in update() }
        pressed.pressedChangedHandler = { [weak self] _, _, isPressed in
            self?.setTouchpadButton(isPressed)
            update()
        }
    }

    // MARK: - Wiring

    private func wire(_ pad: GCExtendedGamepad) {
        pad.valueChangedHandler = { [weak self] _, _ in
            self?.readExtended(pad)
        }
        // Some pads only report through their element handlers; both are wired so
        // no change is missed, and `readExtended` is idempotent.
        pad.leftThumbstick.valueChangedHandler = { [weak self] _, _, _ in
            self?.readExtended(pad)
        }
        pad.rightThumbstick.valueChangedHandler = { [weak self] _, _, _ in
            self?.readExtended(pad)
        }
        readExtended(pad)
    }

    private func wire(_ pad: GCMicroGamepad) {
        pad.valueChangedHandler = { [weak self] _, _ in
            guard let self else { return }
            var pressed: Set<ControllerButton> = []
            if pad.buttonA.isPressed { pressed.insert(.cross) }
            if pad.buttonX.isPressed { pressed.insert(.square) }
            if pad.dpad.up.isPressed { pressed.insert(.up) }
            if pad.dpad.down.isPressed { pressed.insert(.down) }
            if pad.dpad.left.isPressed { pressed.insert(.left) }
            if pad.dpad.right.isPressed { pressed.insert(.right) }
            self.state.pressed = pressed
            self.publish()
        }
    }

    private func readExtended(_ pad: GCExtendedGamepad) {
        var pressed: Set<ControllerButton> = []

        if pad.buttonA.isPressed { pressed.insert(.cross) }
        if pad.buttonB.isPressed { pressed.insert(.circle) }
        if pad.buttonX.isPressed { pressed.insert(.square) }
        if pad.buttonY.isPressed { pressed.insert(.triangle) }
        if pad.leftShoulder.isPressed { pressed.insert(.l1) }
        if pad.rightShoulder.isPressed { pressed.insert(.r1) }
        if pad.leftThumbstickButton?.isPressed == true { pressed.insert(.l3) }
        if pad.rightThumbstickButton?.isPressed == true { pressed.insert(.r3) }
        if pad.buttonMenu.isPressed { pressed.insert(.options) }

        if pad.dpad.up.isPressed { pressed.insert(.up) }
        if pad.dpad.down.isPressed { pressed.insert(.down) }
        if pad.dpad.left.isPressed { pressed.insert(.left) }
        if pad.dpad.right.isPressed { pressed.insert(.right) }

        // On a PlayStation pad the options button is `buttonMenu` and the create
        // button is `buttonOptions`; on an MFi pad those labels do not exist, so
        // only the ones the pad reports are mapped.
        if let optionsButton = pad.buttonOptions, optionsButton.isPressed {
            pressed.insert(.create)
        }

        if isTouchpadButtonPressed {
            pressed.insert(.touchpad)
        }

        state.pressed = pressed
        state.leftStick = CGPoint(
            x: CGFloat(pad.leftThumbstick.xAxis.value),
            y: CGFloat(pad.leftThumbstick.yAxis.value)
        )
        state.rightStick = CGPoint(
            x: CGFloat(pad.rightThumbstick.xAxis.value),
            y: CGFloat(pad.rightThumbstick.yAxis.value)
        )
        state.leftTrigger = pad.leftTrigger.value
        state.rightTrigger = pad.rightTrigger.value
        publish()
    }

    private func setTouchpadButton(_ pressed: Bool) {
        isTouchpadButtonPressed = pressed
        if let pad = controller?.extendedGamepad {
            readExtended(pad)
        } else {
            publish()
        }
    }

    private func publish() {
        onChange(state)
    }

    // MARK: - Haptics

    private func prepareHaptics() {
        guard let haptics = controller?.haptics, !haptics.supportedLocalities.isEmpty else {
            return
        }

        let engine = haptics.createEngine(withLocality: .default)
        engine?.playsHapticsOnly = true
        engine?.isAutoShutdownEnabled = true
        hapticEngine = engine
    }

    /// Plays a rumble the transport forwarded. Trigger resistance is only applied
    /// on a pad whose triggers report adaptive support.
    func playHaptics(_ feedback: HapticFeedback) {
        guard let engine = hapticEngine else { return }

        applyTriggerResistance(feedback.triggerResistance)

        guard let pattern = try? CHHapticPattern(events: hapticEvents(for: feedback), parameters: []) else {
            return
        }
        guard let player = try? engine.makePlayer(with: pattern) else { return }

        do {
            try engine.start()
            try player.start(atTime: CHHapticTimeImmediate)
        } catch {
            // A haptic engine that cannot start is not worth interrupting play
            // over; the pad simply does not rumble.
        }
    }

    private func applyTriggerResistance(_ resistance: Float?) {
        guard let resistance, let dualSense = controller?.physicalInputProfile as? GCDualSenseGamepad else {
            return
        }
        let strength = max(0, min(resistance, 1))
        // The same strength at both ends of the pull gives a constant resistance
        // once the trigger is squeezed, which is what a rumble asks for.
        dualSense.leftTrigger.setModeSlopeFeedback(
            startPosition: 0.2,
            endPosition: 1,
            startStrength: strength,
            endStrength: strength
        )
        dualSense.rightTrigger.setModeSlopeFeedback(
            startPosition: 0.2,
            endPosition: 1,
            startStrength: strength,
            endStrength: strength
        )
    }

    /// Puts both triggers back to their normal travel.
    func releaseTriggerResistance() {
        guard let dualSense = controller?.physicalInputProfile as? GCDualSenseGamepad else {
            return
        }
        dualSense.leftTrigger.setModeOff()
        dualSense.rightTrigger.setModeOff()
    }

    /// Sets the pad's light. A pad that reports no light, such as an MFi pad, is
    /// left alone rather than being told it has one.
    func setLightColor(red: UInt8, green: UInt8, blue: UInt8) {
        guard let light = controller?.light else { return }
        light.color = GCColor(
            red: Float(red) / 255,
            green: Float(green) / 255,
            blue: Float(blue) / 255
        )
    }

    private func hapticEvents(for feedback: HapticFeedback) -> [CHHapticEvent] {
        let duration = max(feedback.duration, 0.05)
        var events: [CHHapticEvent] = []

        if feedback.lowFrequency > 0 {
            events.append(
                CHHapticEvent(
                    eventType: .hapticContinuous,
                    parameters: [
                        CHHapticEventParameter(parameterID: .hapticIntensity, value: feedback.lowFrequency),
                        CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.2)
                    ],
                    relativeTime: 0,
                    duration: duration
                )
            )
        }
        if feedback.highFrequency > 0 {
            events.append(
                CHHapticEvent(
                    eventType: .hapticContinuous,
                    parameters: [
                        CHHapticEventParameter(parameterID: .hapticIntensity, value: feedback.highFrequency),
                        CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.8)
                    ],
                    relativeTime: 0,
                    duration: duration
                )
            )
        }
        if events.isEmpty {
            events.append(
                CHHapticEvent(
                    eventType: .hapticTransient,
                    parameters: [
                        CHHapticEventParameter(parameterID: .hapticIntensity, value: 0),
                        CHHapticEventParameter(parameterID: .hapticSharpness, value: 0)
                    ],
                    relativeTime: 0
                )
            )
        }
        return events
    }
}
