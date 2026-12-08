//
//  OrientationPolicy.swift
//  PlayStream
//

import Foundation
import UIKit

/// The orientations the app allows at this moment.
///
/// The whole app is portrait; only the player unlocks landscape, and it locks
/// again the moment the player closes. The app delegate asks this, so a rotated
/// phone cannot turn the dashboard or a settings screen sideways.
final class OrientationPolicy {
    static let shared = OrientationPolicy()

    private(set) var allowsLandscape = false

    var mask: UIInterfaceOrientationMask {
        allowsLandscape ? .allButUpsideDown : .portrait
    }

    func setAllowsLandscape(_ allowed: Bool) {
        allowsLandscape = allowed
    }
}

enum InterfaceOrientation {
    /// Unlocks landscape and asks for it, called when the player opens.
    static func enterPlayer() {
        OrientationPolicy.shared.setAllowsLandscape(true)
        request(.allButUpsideDown)
    }

    /// Locks portrait again and asks for it, called when the player closes.
    static func exitPlayer() {
        OrientationPolicy.shared.setAllowsLandscape(false)
        request(.portrait)
    }

    static var isLandscape: Bool {
        guard let scene = activeScene else { return false }
        return scene.interfaceOrientation.isLandscape
    }

    private static var activeScene: UIWindowScene? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
    }

    private static func request(_ mask: UIInterfaceOrientationMask) {
        guard let scene = activeScene else { return }
        scene.requestGeometryUpdate(.iOS(interfaceOrientations: mask)) { _ in }
    }
}

/// Remembers that the hint about turning the phone has been shown, so it is
/// shown once and not on every stream.
final class LandscapeHintStore {
    private let defaults: UserDefaults
    private static let key = "playstream.landscapeHintShown"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var hasBeenShown: Bool {
        defaults.bool(forKey: Self.key)
    }

    func markShown() {
        defaults.set(true, forKey: Self.key)
    }
}
