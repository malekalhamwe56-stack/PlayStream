//
//  SceneDelegate.swift
//  PlayStream
//

import UIKit

/// Takes the home screen quick action that opened the app.
///
/// It sets up no window of its own: SwiftUI still creates and shows the app's
/// scenes, and this only passes the quick action on to the view that opens the
/// screen it names.
final class SceneDelegate: NSObject, UIWindowSceneDelegate {
    /// A quick action that launched the app arrives here before any window is
    /// connected, so it is kept until the dashboard can open the screen.
    func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        guard let item = connectionOptions.shortcutItem,
              let action = QuickActions.action(for: item)
        else {
            return
        }
        QuickActionRouter.shared.send(action)
    }

    /// A quick action picked while PlayStream was already open.
    func windowScene(
        _ windowScene: UIWindowScene,
        performActionFor shortcutItem: UIApplicationShortcutItem,
        completionHandler: @escaping (Bool) -> Void
    ) {
        guard let action = QuickActions.action(for: shortcutItem) else {
            completionHandler(false)
            return
        }
        QuickActionRouter.shared.send(action)
        completionHandler(true)
    }
}
