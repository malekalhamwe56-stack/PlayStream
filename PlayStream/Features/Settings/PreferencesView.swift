//
//  PreferencesView.swift
//  PlayStream
//

import SwiftUI

struct PreferencesView: View {
    @EnvironmentObject private var store: AppPreferencesStore
    @Environment(\.dismiss) private var dismiss
    @State private var lockMessage: String?

    private var preferences: AppPreferences {
        store.preferences
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()

                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        appearanceCard
                        behaviourCard
                        securityCard
                        dataCard
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    .padding(.bottom, 28)
                }
                .scrollIndicators(.hidden)
            }
            .navigationTitle("Preferences")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                        .foregroundStyle(Palette.textSecondary)
                }
            }
        }
    }

    private var appearanceCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("APPEARANCE")
                .font(Typography.micro)
                .tracking(1.5)
                .foregroundStyle(Palette.textSecondary)

            HStack(spacing: 8) {
                ForEach(AppearanceMode.allCases) { mode in
                    Button {
                        store.update { $0.appearance = mode }
                    } label: {
                        Text(mode.title)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(
                                preferences.appearance == mode
                                    ? Palette.textPrimary
                                    : Palette.textSecondary
                            )
                            .frame(maxWidth: .infinity, minHeight: 38)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(
                                        preferences.appearance == mode
                                            ? Palette.accent.opacity(0.28)
                                            : Palette.well
                                    )
                            )
                            .overlay(
                                Capsule(style: .continuous)
                                    .strokeBorder(
                                        preferences.appearance == mode
                                            ? Palette.accent.opacity(0.7)
                                            : Palette.border,
                                        lineWidth: 1
                                    )
                            )
                    }
                    .buttonStyle(.plain)
                }
            }

            Text(preferences.appearance.explanation)
                .font(.system(size: 12))
                .foregroundStyle(Palette.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 18, cornerRadius: 24)
    }

    private var behaviourCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("BEHAVIOUR")
                .font(Typography.micro)
                .tracking(1.5)
                .foregroundStyle(Palette.textSecondary)

            toggle(
                title: "Haptics",
                isOn: preferences.hapticsEnabled
            ) { value in
                store.update { $0.hapticsEnabled = value }
            }
            Text("Rumble on a connected controller, and the tick a press gives on the on-screen pad.")
                .font(.system(size: 12))
                .foregroundStyle(Palette.textTertiary)
                .fixedSize(horizontal: false, vertical: true)

            DividerLine()

            toggle(
                title: "Connect to the last console on launch",
                isOn: preferences.autoConnectLastConsole
            ) { value in
                store.update { $0.autoConnectLastConsole = value }
            }
            Text("PlayStream checks the saved console when the dashboard opens, and opens the player when it answers.")
                .font(.system(size: 12))
                .foregroundStyle(Palette.textTertiary)
                .fixedSize(horizontal: false, vertical: true)

            DividerLine()

            toggle(
                title: "Keep the screen awake while streaming",
                isOn: preferences.keepsScreenAwake
            ) { value in
                store.update { $0.keepsScreenAwake = value }
            }
            Text("The player holds this iPhone's screen on, and lets go again when the stream ends.")
                .font(.system(size: 12))
                .foregroundStyle(Palette.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 18, cornerRadius: 24)
    }

    private var securityCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("SECURITY")
                .font(Typography.micro)
                .tracking(1.5)
                .foregroundStyle(Palette.textSecondary)

            toggle(
                title: "Lock PlayStream with Face ID",
                isOn: preferences.isLockEnabled
            ) { value in
                setLock(value)
            }

            Text(AppPreferences.lockNote)
                .font(.system(size: 12))
                .foregroundStyle(Palette.textTertiary)
                .fixedSize(horizontal: false, vertical: true)

            if let lockMessage {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Palette.warning)
                    Text(lockMessage)
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.warning)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 18, cornerRadius: 24)
    }

    /// Turning the lock on is only allowed when this iPhone can actually check
    /// someone. Otherwise it stays off and says why, instead of promising a
    /// lock that would never appear.
    private func setLock(_ isOn: Bool) {
        guard isOn else {
            lockMessage = nil
            store.update { $0.isLockEnabled = false }
            return
        }

        let availability = AppServices.live.appLock.availability()
        guard availability.isAvailable else {
            lockMessage = availability.reason ?? "This iPhone cannot check Face ID or a passcode."
            return
        }

        lockMessage = nil
        store.update { $0.isLockEnabled = true }
    }

    private var dataCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "antenna.radiowaves.left.and.right")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Palette.warning)
                Text("Data use")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Palette.textPrimary)
            }

            Text(AppPreferences.dataUsageNote)
                .font(Typography.body)
                .foregroundStyle(Palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 18, cornerRadius: 24)
    }

    private func toggle(
        title: String,
        isOn: Bool,
        onChange: @escaping (Bool) -> Void
    ) -> some View {
        Toggle(
            isOn: Binding(get: { isOn }, set: onChange)
        ) {
            Text(title)
                .font(.system(size: 15))
                .foregroundStyle(Palette.textPrimary)
        }
        .tint(Palette.accent)
    }
}

#Preview {
    PreferencesView()
        .environmentObject(AppServices.live.appPreferences)
        .preferredColorScheme(.dark)
}
