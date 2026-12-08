//
//  VirtualControllerTests.swift
//  PlayStreamTests
//

import CoreGraphics
import Foundation
import Testing
@testable import PlayStream

struct VirtualControllerLayoutTests {
    @Test func thePadStartsWithEveryControlOnce() {
        let layout = VirtualControllerLayout.default

        #expect(layout.controls.count == VirtualControlKind.allCases.count)
        for kind in VirtualControlKind.allCases {
            #expect(layout.controls.filter { $0.kind == kind }.count == 1)
        }
    }

    @Test func everyControlStaysInsideTheScreen() {
        for frame in VirtualControllerLayout.default.controls {
            #expect(frame.x >= 0)
            #expect(frame.y >= 0)
            #expect(frame.x + frame.width <= 1.0001)
            #expect(frame.y + frame.height <= 1.0001)
        }
    }

    @Test func mirroringFlipsTheLayoutAcrossTheMiddle() {
        let right = VirtualControllerLayout.defaults(isLeftHanded: false)
        let left = VirtualControllerLayout.defaults(isLeftHanded: true)

        let rightStick = right.first { $0.kind == .leftStick }
        let mirroredStick = left.first { $0.kind == .leftStick }

        #expect(rightStick != nil)
        #expect(mirroredStick != nil)
        if let rightStick, let mirroredStick {
            #expect(abs(mirroredStick.x - (1 - rightStick.x - rightStick.width)) < 0.0001)
        }
    }

    @Test func leftHandedPutsTheSticksOnTheOtherSide() {
        let right = VirtualControllerLayout.defaults(isLeftHanded: false)
        let left = VirtualControllerLayout.defaults(isLeftHanded: true)

        let rightHandedLeftStick = right.first { $0.kind == .leftStick }
        let leftHandedLeftStick = left.first { $0.kind == .leftStick }

        #expect(rightHandedLeftStick != nil)
        #expect(leftHandedLeftStick != nil)

        if let rightHandedLeftStick, let leftHandedLeftStick {
            #expect(leftHandedLeftStick.x > rightHandedLeftStick.x)
        }
    }

    @Test func scaleGrowsEachControlAroundItsOwnCentre() {
        var layout = VirtualControllerLayout.default
        let before = layout.frame(for: .cross)

        layout.scale = 1.3
        let after = layout.frame(for: .cross)

        #expect(before != nil)
        #expect(after != nil)

        if let before, let after {
            #expect(after.width > before.width)
            #expect(abs(after.rect.midX - before.rect.midX) < 0.0001)
            #expect(abs(after.rect.midY - before.rect.midY) < 0.0001)
        }
    }

    @Test func aMovedControlStaysOnScreen() {
        var frame = VirtualControlFrame(kind: .cross, x: 1.5, y: -0.4, width: 0.05, height: 0.075)

        frame.constrain()

        #expect(frame.x <= 1 - frame.width)
        #expect(frame.y >= 0)
    }
}

struct VirtualControllerHitTests {
    private let layout = VirtualControllerLayout.default

    @Test func findsTheControlUnderAPoint() throws {
        let cross = try #require(layout.frame(for: .cross))

        let hit = VirtualControllerHitTester.control(
            at: CGPoint(x: cross.rect.midX, y: cross.rect.midY),
            in: layout
        )

        #expect(hit == .cross)
    }

    @Test func findsTheStickUnderItsWell() throws {
        let stick = try #require(layout.frame(for: .leftStick))

        #expect(
            VirtualControllerHitTester.control(
                at: CGPoint(x: stick.rect.midX, y: stick.rect.midY),
                in: layout
            ) == .leftStick
        )
    }

    @Test func nothingIsUnderAnEmptySpot() {
        #expect(VirtualControllerHitTester.control(at: CGPoint(x: 0.5, y: 0.5), in: layout) == nil)
        #expect(VirtualControllerHitTester.control(at: CGPoint(x: -0.2, y: 0.5), in: layout) == nil)
    }
}

struct VirtualControllerInputTests {
    private let layout = VirtualControllerLayout.default

    @Test func aButtonIsHeldWhileAFingerStaysOnIt() throws {
        let model = VirtualControllerInputModel()
        let cross = try #require(layout.frame(for: .cross))
        let point = CGPoint(x: cross.rect.midX, y: cross.rect.midY)

        model.apply(VirtualControllerTouch(identifier: 1, phase: .began, point: point), in: layout)
        #expect(model.input.buttons == [.cross])

        model.apply(VirtualControllerTouch(identifier: 1, phase: .ended, point: point), in: layout)
        #expect(model.input.buttons.isEmpty)
        #expect(model.input.isNeutral)
    }

    @Test func theTriggersReportAFullPress() throws {
        let model = VirtualControllerInputModel()
        let r2 = try #require(layout.frame(for: .r2))
        let point = CGPoint(x: r2.rect.midX, y: r2.rect.midY)

        model.apply(VirtualControllerTouch(identifier: 1, phase: .began, point: point), in: layout)

        #expect(model.input.rightTrigger == 1)
        #expect(model.input.leftTrigger == 0)
    }

    @Test func aStickFollowsTheThumbFromWhereItLanded() throws {
        let model = VirtualControllerInputModel()
        let stick = try #require(layout.frame(for: .leftStick))
        let radius = min(stick.width, stick.height) / 2
        let origin = CGPoint(x: stick.rect.midX, y: stick.rect.midY)

        model.apply(VirtualControllerTouch(identifier: 1, phase: .began, point: origin), in: layout)
        #expect(model.input.leftStick == .zero)

        // Half the stick's radius to the right is a full push to the right.
        model.apply(
            VirtualControllerTouch(
                identifier: 1,
                phase: .moved,
                point: CGPoint(x: origin.x + radius, y: origin.y)
            ),
            in: layout
        )

        #expect(abs(model.input.leftStick.x - 1) < 0.001)
        #expect(abs(model.input.leftStick.y) < 0.001)
    }

    @Test func aStickPushedUpReportsAPositiveVerticalAxis() throws {
        let model = VirtualControllerInputModel()
        let stick = try #require(layout.frame(for: .rightStick))
        let radius = min(stick.width, stick.height) / 2
        let origin = CGPoint(x: stick.rect.midX, y: stick.rect.midY)

        model.apply(VirtualControllerTouch(identifier: 1, phase: .began, point: origin), in: layout)
        model.apply(
            VirtualControllerTouch(
                identifier: 1,
                phase: .moved,
                point: CGPoint(x: origin.x, y: origin.y - radius)
            ),
            in: layout
        )

        #expect(abs(model.input.rightStick.y - 1) < 0.001)
    }

    @Test func aStickNeverLeavesTheFullRange() throws {
        let model = VirtualControllerInputModel()
        let stick = try #require(layout.frame(for: .leftStick))
        let origin = CGPoint(x: stick.rect.midX, y: stick.rect.midY)

        model.apply(VirtualControllerTouch(identifier: 1, phase: .began, point: origin), in: layout)
        model.apply(
            VirtualControllerTouch(
                identifier: 1,
                phase: .moved,
                point: CGPoint(x: origin.x + 5, y: origin.y + 5)
            ),
            in: layout
        )

        #expect(abs(model.input.leftStick.x) <= 1)
        #expect(abs(model.input.leftStick.y) <= 1)
        #expect(hypot(model.input.leftStick.x, model.input.leftStick.y) <= 1.0001)
    }

    @Test func aStickAndAButtonWorkAtTheSameMoment() throws {
        let model = VirtualControllerInputModel()
        let stick = try #require(layout.frame(for: .leftStick))
        let cross = try #require(layout.frame(for: .cross))

        model.apply(
            VirtualControllerTouch(
                identifier: 1,
                phase: .began,
                point: CGPoint(x: stick.rect.midX, y: stick.rect.midY)
            ),
            in: layout
        )
        model.apply(
            VirtualControllerTouch(
                identifier: 2,
                phase: .began,
                point: CGPoint(x: cross.rect.midX, y: cross.rect.midY)
            ),
            in: layout
        )
        model.apply(
            VirtualControllerTouch(
                identifier: 1,
                phase: .moved,
                point: CGPoint(x: stick.rect.midX - min(stick.width, stick.height) / 2, y: stick.rect.midY)
            ),
            in: layout
        )

        #expect(model.input.buttons == [.cross])
        #expect(model.input.leftStick.x < 0)
    }

    @Test func theDPadReportsTheDirectionItIsPushed() throws {
        let model = VirtualControllerInputModel()
        let dpad = try #require(layout.frame(for: .dpad))
        let origin = CGPoint(x: dpad.rect.midX, y: dpad.rect.midY)

        model.apply(VirtualControllerTouch(identifier: 1, phase: .began, point: origin), in: layout)
        model.apply(
            VirtualControllerTouch(
                identifier: 1,
                phase: .moved,
                point: CGPoint(x: origin.x, y: origin.y - dpad.height * 0.4)
            ),
            in: layout
        )

        #expect(model.input.buttons == [.up])
    }

    @Test func theTouchpadReportsWhereItIsTouched() throws {
        let model = VirtualControllerInputModel()
        let surface = try #require(layout.frame(for: .touchpad))

        model.apply(
            VirtualControllerTouch(
                identifier: 1,
                phase: .began,
                point: CGPoint(x: surface.rect.minX + surface.width * 0.25, y: surface.rect.midY)
            ),
            in: layout
        )

        let contact = try #require(model.input.touchpad)
        #expect(abs(contact.x - 0.25) < 0.02)
        #expect(contact.isTouching)
    }

    @Test func clearingLetsGoOfEveryControl() throws {
        let model = VirtualControllerInputModel()
        let cross = try #require(layout.frame(for: .cross))

        model.apply(
            VirtualControllerTouch(
                identifier: 1,
                phase: .began,
                point: CGPoint(x: cross.rect.midX, y: cross.rect.midY)
            ),
            in: layout
        )
        model.clear()

        #expect(model.input.isNeutral)
    }

    @Test func reportsEveryChangeToThePlayer() throws {
        let model = VirtualControllerInputModel()
        let cross = try #require(layout.frame(for: .cross))
        var latest = ControllerInput()
        model.onChange = { input in latest = input }

        model.apply(
            VirtualControllerTouch(
                identifier: 1,
                phase: .began,
                point: CGPoint(x: cross.rect.midX, y: cross.rect.midY)
            ),
            in: layout
        )

        #expect(latest.buttons == [.cross])
    }
}

struct VirtualControllerLayoutStoreTests {
    private func makeDefaults() -> UserDefaults {
        UserDefaults(suiteName: "playstream.virtual.\(UUID().uuidString)")!
    }

    @Test func aConsoleStartsWithTheDefaultLayout() {
        let store = VirtualControllerLayoutStore(defaults: makeDefaults())

        #expect(store.layout(for: UUID()) == .default)
    }

    @Test func keepsALayoutForEachConsole() {
        let defaults = makeDefaults()
        let store = VirtualControllerLayoutStore(defaults: defaults)
        let first = UUID()
        let second = UUID()

        var layout = VirtualControllerLayout.default
        layout.opacity = 0.4
        layout.scale = 1.2
        layout.isLeftHanded = true
        store.save(layout, for: first)

        #expect(store.layout(for: first).opacity == 0.4)
        #expect(store.layout(for: first).isLeftHanded)
        #expect(store.layout(for: second) == .default)

        let reloaded = VirtualControllerLayoutStore(defaults: defaults)
        #expect(reloaded.layout(for: first).scale == 1.2)
        #expect(reloaded.layout(for: first).isLeftHanded)
    }

    @Test func resettingPutsAConsoleBackOnTheDefault() {
        let store = VirtualControllerLayoutStore(defaults: makeDefaults())
        let consoleID = UUID()

        var layout = VirtualControllerLayout.default
        layout.opacity = 0.3
        store.save(layout, for: consoleID)

        store.reset(consoleID: consoleID)

        #expect(store.layout(for: consoleID) == .default)
    }
}

struct VirtualControllerViewModelTests {
    @Test func aPadWithoutATransportKeepsItsPressesOnThePhone() {
        let model = VirtualControllerViewModel(
            consoleID: UUID(),
            store: VirtualControllerLayoutStore(defaults: UserDefaults(suiteName: "playstream.virtual.\(UUID().uuidString)")!),
            controllers: ControllerManager(
                settingsStore: ControllerSettingsStore(defaults: UserDefaults(suiteName: "playstream.controller.\(UUID().uuidString)")!),
                transport: UnavailableInputTransport()
            )
        )

        #expect(model.isInputDelivered == false)
        #expect(model.layout == .default)
        #expect(model.input.isNeutral)
    }
}
