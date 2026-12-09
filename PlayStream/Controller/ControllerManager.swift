//
//  ControllerManager.swift
//  PlayStream
//

import Combine
import Foundation
import GameController

/// A pad the app can see, described the way the settings screen shows it.
struct ConnectedController: Identifiable, Equatable {
    var id: String
    var name: String
    var category: String
    /// 0...1, or nil when the pad does not report a battery level.
    var batteryLevel: Float?
    var batteryState: String?
    var supportsHaptics: Bool
    var supportsAdaptiveTriggers: Bool
    var supportsTouchpad: Bool
    /// The input profile the pad reports, in iOS's own words.
    var profileLabel: String = "Gamepad"
}

/// Watches GameController for pads, maps what they report, and drives their
/// haptics.
///
/// Every pad is read through the same handler: the elements GameController
/// exposes are mapped to the app's `ControllerButton` set, analog values are kept
/// as floats, and the result goes through `ControllerInputMapper` before it is
/// handed to the transport.
final class ControllerManager: ObservableObject {
    @Published private(set) var connected: [ConnectedController] = []
    @Published private(set) var lastDisconnectedName: String?
    @Published private(set) var lastEventDescription: String?
    /// What each pad reports right now, keyed by its identifier. It is what the
    /// Controller test screen draws, and it is filled by the same handler that
    /// feeds the transport.
    @Published private(set) var liveStates: [String: PadState] = [:]

    private let settingsStore: ControllerSettingsStore
    private let transport: InputTransport
    private let appPreferences: AppPreferencesStore
    private var handlers: [String: PadHandler] = [:]
    private var observers: [NSObjectProtocol] = []
    private var cancellables: Set<AnyCancellable> = []

    init(
        settingsStore: ControllerSettingsStore = AppServices.live.controllerSettings,
        transport: InputTransport = AppServices.live.inputTransport,
        appPreferences: AppPreferencesStore = AppServices.live.appPreferences
    ) {
        self.settingsStore = settingsStore
        self.transport = transport
        self.appPreferences = appPreferences

        registerNotifications()
        refreshConnectedControllers()
    }

    deinit {
        observers.forEach { NotificationCenter.default.removeObserver($0) }
    }

    var mapper: ControllerInputMapper {
        ControllerInputMapper(settings: settingsStore.settings)
    }

    var isTransportAvailable: Bool {
        transport.isAvailable
    }

    // MARK: - Notifications

    private func registerNotifications() {
        let center = NotificationCenter.default
        let connect = center.addObserver(
            forName: .GCControllerDidConnect,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.refreshConnectedControllers()
        }
        let disconnect = center.addObserver(
            forName: .GCControllerDidDisconnect,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let self else { return }
            if let controller = notification.object as? GCController {
                let identifier = Self.identifier(for: controller)
                self.handlers[identifier] = nil
                self.lastDisconnectedName = controller.vendorName
                    ?? Self.fallbackName(for: controller)
            }
            self.refreshConnectedControllers()
        }
        observers = [connect, disconnect]

        // A connected pad's battery level arrives after the pad does and changes
        // while it is used, so the list is read again while one is connected
        // rather than only once when it connects.
        cancellables.insert(
            Timer.publish(every: 30, on: .main, in: .common)
                .autoconnect()
                .sink { [weak self] _ in
                    self?.refreshBatteryLevels()
                }
        )
    }

    /// Reads the pads again, so a changed battery level is shown. Nothing is
    /// read while no pad is connected.
    private func refreshBatteryLevels() {
        guard connected.isEmpty == false else { return }
        refreshConnectedControllers()
    }

    private func refreshConnectedControllers() {
        let controllers = GCController.controllers()
        connected = controllers.map { controller in
            let identifier = Self.identifier(for: controller)
            if handlers[identifier] == nil {
                handlers[identifier] = makeHandler(for: controller)
            }
            return Self.describe(controller)
        }

        // A pad that is gone reports nothing, so its readings go with it.
        let identifiers = Set(connected.map { $0.id })
        liveStates = liveStates.filter { identifiers.contains($0.key) }

        if connected.isEmpty {
            handlers.removeAll()
        }
    }

    // MARK: - Per-pad handling

    private func makeHandler(for controller: GCController) -> PadHandler {
        let identifier = Self.identifier(for: controller)
        let handler = PadHandler(controller: controller) { [weak self] state in
            guard let self else { return }
            self.liveStates[identifier] = state
            let input = self.mapper.makeInput(from: state)
            self.lastEventDescription = Self.describe(input)
            try? self.transport.send(input)
        }
        handler.begin()
        return handler
    }

    /// What one pad reports at this moment, for the test screen.
    func liveState(for controllerID: String) -> PadState {
        liveStates[controllerID] ?? PadState()
    }

    // MARK: - Testing a pad

    /// Plays a short rumble through the same handler and the same haptics path the
    /// console's own feedback takes.
    func testRumble(on controllerID: String) {
        handlers[controllerID]?.playHaptics(
            HapticFeedback(lowFrequency: 0.8, highFrequency: 0.6, duration: 0.45, triggerResistance: nil)
        )
    }

    /// Sets the pad's light to a colour for a moment, then puts it back to the
    /// neutral blue. A pad that reports no light is left alone.
    func testLightbar(on controllerID: String) {
        guard let handler = handlers[controllerID] else { return }
        handler.setLightColor(red: 34, green: 211, blue: 238)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak handler] in
            handler?.setLightColor(red: 0, green: 40, blue: 255)
        }
    }

    /// Squeezes both triggers for a moment through the same path a stream's trigger
    /// feedback takes. Only a pad that reports adaptive triggers is offered this.
    func testAdaptiveTriggers(on controllerID: String) {
        guard let handler = handlers[controllerID] else { return }
        handler.playHaptics(
            HapticFeedback(lowFrequency: 0, highFrequency: 0, duration: 0.45, triggerResistance: 0.9)
        )
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak handler] in
            handler?.releaseTriggerResistance()
        }
    }

    // MARK: - Virtual pad

    /// Sends input from the on-screen pad along the same path a physical pad's
    /// input takes, so both are delivered (or not) in exactly the same way.
    func send(_ input: ControllerInput) {
        lastEventDescription = Self.describe(input)
        try? transport.send(input)
    }

    // MARK: - Haptics

    /// Plays rumble on every pad that supports it. A pad without haptics is left
    /// alone rather than being told it is rumbling, and nothing plays at all when
    /// haptics are switched off in the preferences.
    func playHaptics(_ feedback: HapticFeedback) {
        guard appPreferences.preferences.hapticsEnabled else { return }
        for (_, handler) in handlers {
            handler.playHaptics(feedback)
        }
    }

    // MARK: - Describing

    static func describe(_ controller: GCController) -> ConnectedController {
        let battery = controller.battery
        let profile = controller.physicalInputProfile
        let isDualSense = profile is GCDualSenseGamepad
        let isDualShock = profile is GCDualShockGamepad

        return ConnectedController(
            id: identifier(for: controller),
            name: controller.vendorName ?? fallbackName(for: controller),
            category: categoryName(for: controller),
            batteryLevel: battery.flatMap { $0.batteryLevel >= 0 ? $0.batteryLevel : nil },
            batteryState: battery.map { batteryStateName($0.batteryState) },
            supportsHaptics: controller.haptics != nil,
            // Adaptive trigger resistance is a DualSense feature; a pad that does
            // not report it is never offered the setting.
            supportsAdaptiveTriggers: isDualSense,
            supportsTouchpad: isDualSense || isDualShock,
            profileLabel: profileLabel(for: controller)
        )
    }

    /// What iOS calls the pad's input profile, which is what the test screen shows.
    private static func profileLabel(for controller: GCController) -> String {
        if controller.extendedGamepad != nil { return "Extended gamepad" }
        if controller.microGamepad != nil { return "Micro gamepad" }
        return "Gamepad"
    }

    private static func identifier(for controller: GCController) -> String {
        if let symbol = controller.vendorName, !symbol.isEmpty {
            return "\(symbol)-\(controller.playerIndex.rawValue)"
        }
        return "\(ObjectIdentifier(controller).hashValue)"
    }

    private static func fallbackName(for controller: GCController) -> String {
        switch controller.productCategory {
        case GCProductCategoryDualSense: return "DualSense"
        case GCProductCategoryDualShock4: return "DualShock 4"
        case GCProductCategoryXboxOne: return "Xbox controller"
        default: return "Controller"
        }
    }

    private static func categoryName(for controller: GCController) -> String {
        let category = controller.productCategory
        switch category {
        case GCProductCategoryDualSense: return "DualSense"
        case GCProductCategoryDualShock4: return "DualShock 4"
        case GCProductCategoryXboxOne: return "MFi · Xbox layout"
        default:
            return controller.extendedGamepad != nil ? "MFi · extended" : "MFi"
        }
    }

    private static func batteryStateName(_ state: GCDeviceBattery.State) -> String {
        switch state {
        case .charging: return "Charging"
        case .discharging: return "On battery"
        case .full: return "Full"
        case .unknown: return "Unknown"
        @unknown default: return "Unknown"
        }
    }

    private static func describe(_ input: ControllerInput) -> String {
        let buttons = input.buttons.map { $0.title }.sorted().joined(separator: ", ")
        let parts = [
            buttons.isEmpty ? nil : buttons,
            String(format: "L %.2f", input.leftStick.x) + String(format: " %.2f", input.leftStick.y),
            String(format: "R %.2f", input.rightStick.x) + String(format: " %.2f", input.rightStick.y),
            input.leftTrigger > 0 ? String(format: "L2 %.2f", input.leftTrigger) : nil,
            input.rightTrigger > 0 ? String(format: "R2 %.2f", input.rightTrigger) : nil,
            input.touchpad?.isTouching == true ? "Touchpad" : nil
        ].compactMap { $0 }

        return parts.joined(separator: " · ")
    }
}
