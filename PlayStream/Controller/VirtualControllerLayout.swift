//
//  VirtualControllerLayout.swift
//  PlayStream
//

import Combine
import CoreGraphics
import Foundation

/// One control on the on-screen pad.
enum VirtualControlKind: String, Codable, CaseIterable, Identifiable {
    case leftStick
    case rightStick
    case dpad
    case triangle
    case circle
    case cross
    case square
    case l1
    case l2
    case r1
    case r2
    case options
    case create
    case touchpad

    var id: String { rawValue }

    var title: String {
        switch self {
        case .leftStick: return "Left stick"
        case .rightStick: return "Right stick"
        case .dpad: return "D-pad"
        case .triangle: return "Triangle"
        case .circle: return "Circle"
        case .cross: return "Cross"
        case .square: return "Square"
        case .l1: return "L1"
        case .l2: return "L2"
        case .r1: return "R1"
        case .r2: return "R2"
        case .options: return "Options"
        case .create: return "Create"
        case .touchpad: return "Touchpad"
        }
    }

    var isStick: Bool {
        self == .leftStick || self == .rightStick
    }

    var isTrigger: Bool {
        self == .l2 || self == .r2
    }

    /// The touch surface reports a position rather than a press.
    var isTouchSurface: Bool {
        self == .touchpad
    }

    var isButton: Bool {
        !isStick && !isTouchSurface && self != .dpad
    }

    /// The console button this control represents, where it is a single button.
    var button: ControllerButton? {
        switch self {
        case .cross: return .cross
        case .circle: return .circle
        case .square: return .square
        case .triangle: return .triangle
        case .l1: return .l1
        case .l2: return .l2
        case .r1: return .r1
        case .r2: return .r2
        case .options: return .options
        case .create: return .create
        case .touchpad: return .touchpad
        case .leftStick, .rightStick, .dpad: return nil
        }
    }

    var symbolName: String? {
        switch self {
        case .triangle: return "triangle"
        case .circle: return "circle"
        case .cross: return "xmark"
        case .square: return "square"
        default: return nil
        }
    }
}

/// A control's place on screen, normalised to the overlay so the pad keeps its
/// proportions on any iPhone and in either orientation.
struct VirtualControlFrame: Identifiable, Codable, Equatable {
    var kind: VirtualControlKind
    var x: Double
    var y: Double
    var width: Double
    var height: Double

    var id: String { kind.rawValue }

    var rect: CGRect {
        CGRect(x: x, y: y, width: width, height: height)
    }

    func rect(in size: CGSize) -> CGRect {
        CGRect(
            x: x * size.width,
            y: y * size.height,
            width: width * size.width,
            height: height * size.height
        )
    }

    mutating func constrain() {
        width = min(max(width, 0.04), 0.4)
        height = min(max(height, 0.05), 0.5)
        x = min(max(x, 0), 1 - width)
        y = min(max(y, 0), 1 - height)
    }
}

/// Where each control sits, how opaque the pad is and how large its controls are.
struct VirtualControllerLayout: Codable, Equatable {
    var opacity: Double = 0.7
    var scale: Double = 1.0
    var isLeftHanded: Bool = false
    var controls: [VirtualControlFrame] = VirtualControllerLayout.defaults(isLeftHanded: false)

    static let minimumOpacity: Double = 0.2
    static let maximumOpacity: Double = 1.0
    static let minimumScale: Double = 0.6
    static let maximumScale: Double = 1.4

    static let `default` = VirtualControllerLayout()

    static let controlOrder: [VirtualControlKind] = [
        .leftStick, .rightStick, .dpad,
        .triangle, .circle, .cross, .square,
        .l1, .l2, .r1, .r2,
        .options, .create, .touchpad
    ]

    /// The pad as it starts: sticks at the thumbs, the D-pad and the face
    /// buttons under them, triggers along the top edges, the small buttons in the
    /// middle and the touch surface between them.
    static func defaults(isLeftHanded: Bool) -> [VirtualControlFrame] {
        let frames = [
            VirtualControlFrame(kind: .l1, x: 0.06, y: 0.04, width: 0.09, height: 0.09),
            VirtualControlFrame(kind: .l2, x: 0.06, y: 0.15, width: 0.09, height: 0.09),
            VirtualControlFrame(kind: .r1, x: 0.85, y: 0.04, width: 0.09, height: 0.09),
            VirtualControlFrame(kind: .r2, x: 0.85, y: 0.15, width: 0.09, height: 0.09),
            VirtualControlFrame(kind: .touchpad, x: 0.29, y: 0.04, width: 0.24, height: 0.10),
            VirtualControlFrame(kind: .create, x: 0.55, y: 0.045, width: 0.07, height: 0.09),
            VirtualControlFrame(kind: .options, x: 0.63, y: 0.045, width: 0.07, height: 0.09),
            VirtualControlFrame(kind: .leftStick, x: 0.04, y: 0.38, width: 0.15, height: 0.24),
            VirtualControlFrame(kind: .dpad, x: 0.045, y: 0.70, width: 0.13, height: 0.22),
            VirtualControlFrame(kind: .rightStick, x: 0.81, y: 0.38, width: 0.15, height: 0.24),
            VirtualControlFrame(kind: .triangle, x: 0.86, y: 0.6425, width: 0.05, height: 0.075),
            VirtualControlFrame(kind: .circle, x: 0.905, y: 0.7175, width: 0.05, height: 0.075),
            VirtualControlFrame(kind: .cross, x: 0.86, y: 0.7925, width: 0.05, height: 0.075),
            VirtualControlFrame(kind: .square, x: 0.815, y: 0.7175, width: 0.05, height: 0.075)
        ]

        return isLeftHanded ? frames.map(mirrored) : frames
    }

    /// Flips a frame across the middle of the screen.
    static func mirrored(_ frame: VirtualControlFrame) -> VirtualControlFrame {
        var frame = frame
        frame.x = 1 - frame.x - frame.width
        return frame
    }

    /// The scale is applied to every control's size around its own centre, so a
    /// control grows without sliding out of place.
    func frames() -> [VirtualControlFrame] {
        let factor = min(max(scale, Self.minimumScale), Self.maximumScale)
        return controls.map { frame in
            var scaled = frame
            scaled.width = min(frame.width * factor, 0.4)
            scaled.height = min(frame.height * factor, 0.5)
            scaled.x = frame.x + (frame.width - scaled.width) / 2
            scaled.y = frame.y + (frame.height - scaled.height) / 2
            scaled.constrain()
            return scaled
        }
    }

    func frame(for kind: VirtualControlKind) -> VirtualControlFrame? {
        frames().first { $0.kind == kind }
    }

    func replacing(_ frame: VirtualControlFrame) -> VirtualControllerLayout {
        var layout = self
        if let index = layout.controls.firstIndex(where: { $0.kind == frame.kind }) {
            layout.controls[index] = frame
        }
        return layout
    }

    /// Rebuilds the default positions, keeping the user's opacity and scale.
    func restored(isLeftHanded: Bool) -> VirtualControllerLayout {
        var layout = self
        layout.isLeftHanded = isLeftHanded
        layout.controls = Self.defaults(isLeftHanded: isLeftHanded)
        return layout
    }
}

/// Saves one layout per console. Nothing here is a secret, so it stays in
/// UserDefaults rather than the Keychain.
final class VirtualControllerLayoutStore: ObservableObject {
    @Published private(set) var layouts: [UUID: VirtualControllerLayout]

    private let defaults: UserDefaults
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    private static let key = "playstream.virtualController.layouts"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.key),
           let stored = try? decoder.decode([UUID: VirtualControllerLayout].self, from: data) {
            layouts = stored
        } else {
            layouts = [:]
        }
    }

    func layout(for consoleID: UUID) -> VirtualControllerLayout {
        layouts[consoleID] ?? .default
    }

    func save(_ layout: VirtualControllerLayout, for consoleID: UUID) {
        layouts[consoleID] = layout
        persist()
    }

    /// Applies a preset to a console: the positions, opacity, scale and
    /// handedness become the preset's, and the console keeps nothing of its own.
    func apply(_ preset: VirtualControllerPreset, to consoleID: UUID) {
        save(preset.layout, for: consoleID)
    }

    func reset(consoleID: UUID) {
        layouts[consoleID] = nil
        persist()
    }

    func restore(_ layouts: [UUID: VirtualControllerLayout]) {
        self.layouts = layouts
        persist()
    }

    private func persist() {
        guard let data = try? encoder.encode(layouts) else { return }
        defaults.set(data, forKey: Self.key)
    }
}
