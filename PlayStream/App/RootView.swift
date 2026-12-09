//
//  RootView.swift
//  PlayStream
//

import SwiftUI

struct RootView: View {
    private let services = AppServices.live

    @ObservedObject private var appPreferences = AppServices.live.appPreferences
    @Environment(\.scenePhase) private var scenePhase
    @State private var phase: Phase = .splash
    @State private var path = NavigationPath()
    @State private var lockState: AppLockGate.State = .unlocked

    private enum Phase {
        case splash
        case onboarding
        case dashboard
    }

    var body: some View {
        ZStack {
            Palette.background.ignoresSafeArea()

            switch phase {
            case .splash:
                SplashView {
                    let hasOnboarded = services.preferences.hasCompletedOnboarding
                    withAnimation(.easeInOut(duration: 0.35)) {
                        phase = hasOnboarded ? .dashboard : .onboarding
                    }
                }
            case .onboarding:
                OnboardingView {
                    services.preferences.hasCompletedOnboarding = true
                    withAnimation(.easeInOut(duration: 0.35)) {
                        phase = .dashboard
                    }
                }
                .transition(.opacity)
            case .dashboard:
                NavigationStack(path: $path) {
                    DashboardView()
                }
                .transition(.opacity)
            }

            // The lock covers the dashboard, so nothing behind it can be read or
            // touched until the check succeeds.
            if phase == .dashboard, lockState != .unlocked {
                AppLockView(state: lockState) {
                    Task { await unlock() }
                }
                .transition(.opacity)
            }
        }
        .environmentObject(services.consoles)
        .environmentObject(services.sessions)
        .environmentObject(services.sessionNotes)
        .environmentObject(services.playTimeGoal)
        .environmentObject(services.sessionSort)
        .environmentObject(services.preferences)
        .environmentObject(services.pairing)
        .environmentObject(services.controllerSettings)
        .environmentObject(services.controllers)
        .environmentObject(services.streamQuality)
        .environmentObject(services.audioSettings)
        .environmentObject(services.appPreferences)
        .environmentObject(services.connectionLog)
        .environmentObject(services.psn)
        .environmentObject(services.wake)
        .preferredColorScheme(appPreferences.preferences.appearance == .dark ? .dark : nil)
        .tint(Palette.accent)
        // A quick action waits until the dashboard is what the app shows and, if
        // the lock is on, until it has been passed.
        .environment(\.deliversQuickActions, phase == .dashboard && lockState == .unlocked)
        .onOpenURL { url in
            openConsole(from: url)
        }
        .onAppear {
            requestLockIfNeeded()
        }
        .onChange(of: scenePhase) { phase in
            guard phase == .active else { return }
            requestLockIfNeeded()
            // A console pinned, a session recorded or a console removed changes
            // what the icon may offer, so it is worked out again from what is
            // saved now.
            QuickActions.register()
            // The goal may have been changed in Play time while the app was open,
            // so the goal widget is written again from what is saved now.
            services.goalWidget.refresh()
        }
    }

    /// Asks for Face ID or the passcode when the lock is on, once the dashboard
    /// is what the app is showing.
    private func requestLockIfNeeded() {
        guard phase == .dashboard else { return }

        let availability = services.appLock.availability()
        let state = AppLockGate.stateWhenOpening(
            isEnabled: appPreferences.preferences.isLockEnabled,
            isAvailable: availability.isAvailable,
            unavailableReason: availability.reason
        )

        withAnimation(.easeInOut(duration: 0.2)) {
            lockState = state
        }

        guard state == .locked else { return }
        Task { await unlock() }
    }

    private func unlock() async {
        let result = await services.appLock.authenticate(reason: "Unlock PlayStream")
        withAnimation(.easeInOut(duration: 0.25)) {
            if result.isUnlocked {
                lockState = .unlocked
            } else {
                lockState = .failed(result.message ?? "The check did not succeed, so PlayStream stays locked.")
            }
        }
    }

    /// A tap on the widget opens PlayStream on that console's details.
    private func openConsole(from url: URL) {
        guard case .consoleDetails(let consoleID)? = DeepLink.parse(url),
              let profile = services.consoles.profile(withID: consoleID)
        else {
            return
        }

        services.consoles.markActive(id: profile.id)
        withAnimation(.easeInOut(duration: 0.25)) {
            phase = .dashboard
        }
        path = NavigationPath()
        path.append(profile)
    }
}

/// Covers the dashboard while PlayStream is locked.
private struct AppLockView: View {
    var state: AppLockGate.State
    var onUnlock: () -> Void

    private var message: String {
        switch state {
        case .unlocked:
            return ""
        case .locked:
            return "Face ID, or the passcode iOS offers, keeps your consoles and your history to yourself."
        case .failed(let message):
            return message
        }
    }

    private var actionTitle: String {
        if case .failed = state { return "Try again" }
        return "Unlock"
    }

    var body: some View {
        ZStack {
            AppBackground()

            VStack(spacing: 18) {
                AppMark(size: 74)

                Text("PlayStream is locked")
                    .font(.system(size: 24, weight: .bold))
                    .tracking(-0.6)
                    .foregroundStyle(Palette.textPrimary)

                Text(message)
                    .font(Typography.body)
                    .foregroundStyle(Palette.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)

                Button(action: onUnlock) {
                    HStack(spacing: 10) {
                        Image(systemName: "faceid")
                            .font(.system(size: 17, weight: .semibold))
                        Text(actionTitle)
                    }
                }
                .buttonStyle(PrimaryActionButtonStyle())
                .padding(.top, 6)
            }
            .padding(.horizontal, 32)
        }
        .ignoresSafeArea()
        .transition(.opacity)
    }
}

#Preview {
    RootView()
}
