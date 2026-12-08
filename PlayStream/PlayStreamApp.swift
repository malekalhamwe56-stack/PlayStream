//
//  PlayStreamApp.swift
//  PlayStream
//

import SwiftUI

@main
struct PlayStreamApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup {
            RootView()
        }
    }
}
