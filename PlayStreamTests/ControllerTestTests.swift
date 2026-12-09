//
//  ControllerTestTests.swift
//  PlayStreamTests
//

import Foundation
import Testing
@testable import PlayStream

struct ControllerTestSummaryTests {
    private func pad(
        battery: Float? = 0.78,
        haptics: Bool = true,
        adaptive: Bool = true,
        touchpad: Bool = true,
        profile: String = "Extended gamepad"
    ) -> ConnectedController {
        ConnectedController(
            id: "pad-0",
            name: "DualSense",
            category: "DualSense",
            batteryLevel: battery,
            batteryState: "On battery",
            supportsHaptics: haptics,
            supportsAdaptiveTriggers: adaptive,
            supportsTouchpad: touchpad,
            profileLabel: profile
        )
    }

    @Test func whatIOSReportsIsShownAsItIs() {
        let summary = ControllerTestSummary(controller: pad())

        #expect(summary.name == "DualSense")
        #expect(summary.batteryLabel == "78%")
        #expect(summary.connectionLabel == "Connected")
        #expect(summary.profileLabel == "Extended gamepad")
        #expect(summary.subtitle == "DualSense · 78%")
        #expect(summary.supportsAdaptiveTriggers)
    }

    @Test func aPadWithNoBatteryReportKeepsADash() {
        let summary = ControllerTestSummary(controller: pad(battery: nil))

        #expect(summary.batteryLabel == "—")
        #expect(summary.subtitle == "DualSense")
    }

    @Test func aPadWithoutAdaptiveTriggersDoesNotReportThem() {
        let summary = ControllerTestSummary(controller: pad(adaptive: false, touchpad: false))

        #expect(summary.supportsAdaptiveTriggers == false)
        #expect(summary.supportsTouchpad == false)
    }
}

struct ControllerTestReadingsTests {
    @Test func aHeldButtonLightsItsGroup() {
        var state = PadState()
        state.pressed = [.cross]

        #expect(ControllerTestReadings.isPressed([.cross], in: state))
        #expect(ControllerTestReadings.isPressed([.circle], in: state) == false)
    }

    @Test func anyDirectionOfTheDpadLightsTheOneControl() {
        var state = PadState()
        state.pressed = [.left]

        let dpad: [ControllerButton] = [.up, .down, .left, .right]
        #expect(ControllerTestReadings.isPressed(dpad, in: state))
    }

    @Test func aTriggerFillsByHowFarItIsSqueezed() {
        #expect(ControllerTestReadings.triggerFill(0) == 0)
        #expect(abs(ControllerTestReadings.triggerFill(0.5) - 0.5) < 0.0001)
        #expect(ControllerTestReadings.triggerFill(1) == 1)
        // A value outside the travel is clamped rather than drawn off the bar.
        #expect(ControllerTestReadings.triggerFill(1.4) == 1)
        #expect(ControllerTestReadings.triggerFill(-0.3) == 0)
    }

    @Test func theStickDotFollowsTheAxis() {
        let right = ControllerTestReadings.stickOffset(CGPoint(x: 1, y: 0), radius: 9)
        #expect(abs(right.width - 9) < 0.0001)
        #expect(abs(right.height) < 0.0001)

        // Up on the pad moves the dot up the screen.
        let up = ControllerTestReadings.stickOffset(CGPoint(x: 0, y: 1), radius: 9)
        #expect(abs(up.height + 9) < 0.0001)
    }

    @Test func aStickNeverLeavesItsWell() {
        let offset = ControllerTestReadings.stickOffset(CGPoint(x: 4, y: -4), radius: 9)

        #expect(abs(offset.width - 9) < 0.0001)
        #expect(abs(offset.height - 9) < 0.0001)
    }
}
