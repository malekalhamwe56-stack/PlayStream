//
//  ControllerTests.swift
//  PlayStreamTests
//

import CoreGraphics
import Foundation
import Testing
@testable import PlayStream

struct ControllerSettingsTests {
    @Test func aStickInsideTheDeadZoneSendsNothing() {
        var settings = ControllerSettings.default
        settings.deadZone = 0.2

        #expect(settings.transform(CGPoint(x: 0.1, y: 0.1)) == .zero)
        #expect(settings.transform(.zero) == .zero)
    }

    @Test func theDeadZoneIsAppliedRadiallyAndTheDirectionIsKept() {
        var settings = ControllerSettings.default
        settings.deadZone = 0.2
        settings.sensitivity = 1.0

        let transformed = settings.transform(CGPoint(x: 0.6, y: 0))

        // (0.6 - 0.2) / (1 - 0.2) = 0.5 along the same axis.
        #expect(abs(transformed.x - 0.5) < 0.0001)
        #expect(abs(transformed.y) < 0.0001)
    }

    @Test func aFullPushStaysFull() {
        var settings = ControllerSettings.default
        settings.deadZone = 0.12

        let transformed = settings.transform(CGPoint(x: 0, y: 1))

        #expect(abs(transformed.y - 1) < 0.0001)
    }

    @Test func sensitivityScalesTheMagnitude() {
        var settings = ControllerSettings.default
        settings.deadZone = 0
        settings.sensitivity = 0.5

        let transformed = settings.transform(CGPoint(x: 0.8, y: 0))

        #expect(abs(transformed.x - 0.4) < 0.0001)
    }

    @Test func sensitivityNeverExceedsAFullPush() {
        var settings = ControllerSettings.default
        settings.deadZone = 0
        settings.sensitivity = 2.0

        let transformed = settings.transform(CGPoint(x: 1, y: 0))

        #expect(abs(transformed.x - 1) < 0.0001)
    }

    @Test func invertingVerticalFlipsOnlyTheVerticalAxis() {
        var settings = ControllerSettings.default
        settings.deadZone = 0
        settings.sensitivity = 1.0
        settings.invertVertical = true

        let transformed = settings.transform(CGPoint(x: 0.5, y: 0.5))

        #expect(abs(transformed.x - 0.5) < 0.0001)
        #expect(transformed.y < 0)
    }

    @Test func aButtonWithoutARemapSendsItself() {
        let settings = ControllerSettings.default

        #expect(settings.remapped(.cross) == .cross)
        #expect(settings.hasRemapping == false)
    }
}

struct ControllerInputMapperTests {
    @Test func keepsAnalogValuesAnalog() {
        let mapper = ControllerInputMapper(settings: .default)
        let state = PadState(
            leftStick: CGPoint(x: 0.42, y: -0.73),
            rightStick: CGPoint(x: -1, y: 0.5),
            leftTrigger: 0.31,
            rightTrigger: 0.87,
            pressed: [.cross, .l1]
        )

        let input = mapper.makeInput(from: state)

        #expect(input.leftTrigger == 0.31)
        #expect(input.rightTrigger == 0.87)
        #expect(input.rightStick.x < 0)
        #expect(input.leftStick.y < 0)
        #expect(input.buttons == [.cross, .l1])
        #expect(input.isNeutral == false)
    }

    @Test func appliesTheButtonRemapping() {
        var settings = ControllerSettings.default
        settings.mapping = [.cross: .circle]
        let mapper = ControllerInputMapper(settings: settings)

        let input = mapper.makeInput(from: PadState(pressed: [.cross, .square]))

        #expect(input.buttons == [.circle, .square])
    }

    @Test func aNeutralPadIsNeutral() {
        let input = ControllerInputMapper(settings: .default).makeInput(from: PadState())

        #expect(input.isNeutral)
    }

    @Test func carriesTheTouchpadContact() {
        let mapper = ControllerInputMapper(settings: .default)
        let input = mapper.makeInput(
            from: PadState(touchpad: TouchpadContact(x: 0.25, y: 0.75, isTouching: true))
        )

        #expect(input.touchpad?.x == 0.25)
        #expect(input.isNeutral == false)
    }
}

struct ControllerSettingsStoreTests {
    private func makeDefaults() -> UserDefaults {
        let suite = UserDefaults(suiteName: "playstream.tests.\(UUID().uuidString)")!
        return suite
    }

    @Test func startsOnTheDefaults() {
        let store = ControllerSettingsStore(defaults: makeDefaults())

        #expect(store.settings == .default)
        #expect(store.settings.deadZone == 0.12)
        #expect(store.settings.invertVertical == false)
    }

    @Test func keepsAChangeForTheNextLaunch() {
        let defaults = makeDefaults()
        let store = ControllerSettingsStore(defaults: defaults)

        store.update { settings in
            settings.deadZone = 0.3
            settings.sensitivity = 1.4
            settings.invertVertical = true
        }
        store.setMapping(.l1, to: .r1)

        let reloaded = ControllerSettingsStore(defaults: defaults)

        #expect(reloaded.settings.deadZone == 0.3)
        #expect(reloaded.settings.sensitivity == 1.4)
        #expect(reloaded.settings.invertVertical)
        #expect(reloaded.settings.remapped(.l1) == .r1)
        #expect(reloaded.settings.hasRemapping)
    }

    @Test func mappingAButtonToItselfClearsTheRemap() {
        let store = ControllerSettingsStore(defaults: makeDefaults())

        store.setMapping(.circle, to: .cross)
        #expect(store.settings.remapped(.circle) == .cross)

        store.setMapping(.circle, to: .circle)
        #expect(store.settings.remapped(.circle) == .circle)
        #expect(store.settings.hasRemapping == false)
    }

    @Test func resetReturnsEverySettingToItsDefault() {
        let store = ControllerSettingsStore(defaults: makeDefaults())
        store.update { $0.deadZone = 0.35 }
        store.setMapping(.square, to: .triangle)

        store.reset()

        #expect(store.settings == .default)
    }
}

struct InputTransportTests {
    @Test func thisBuildHasNoTransportSoNothingIsSent() throws {
        let transport = UnavailableInputTransport()

        #expect(transport.isAvailable == false)
        #expect(throws: StreamingError.self) {
            try transport.send(ControllerInput())
        }
    }
}
