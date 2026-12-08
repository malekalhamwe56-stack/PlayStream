//
//  AppDelegate.swift
//  PlayStream
//

import UIKit

/// Answers iOS's question about which orientations the app allows, so the player
/// can unlock landscape while every other screen stays portrait. It also registers
/// the icon's quick actions, and hands the one that opened the app to the scene
/// delegate that receives it.
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        // Only the screens this iPhone can fill are offered, worked out from the
        // consoles and the history that are saved here.
        QuickActions.register()
        return true
    }

    /// A quick action that launched the app arrives before any scene connects, so
    /// a scene delegate is named to receive it. SwiftUI still creates and
    /// manages that delegate, and the app's own scenes are unchanged.
    func application(
        _ application: UIApplication,
        configurationForConnecting connectingSceneSession: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(
            name: nil,
            sessionRole: connectingSceneSession.role
        )
        if connectingSceneSession.role == .windowApplication {
            configuration.delegateClass = SceneDelegate.self
        }
        return configuration
    }

    func application(
        _ application: UIApplication,
        supportedInterfaceOrientationsFor window: UIWindow?
    ) -> UIInterfaceOrientationMask {
        OrientationPolicy.shared.mask
    }
}
