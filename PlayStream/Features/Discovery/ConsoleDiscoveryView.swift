//
//  ConsoleDiscoveryView.swift
//  PlayStream
//

import SwiftUI
import UIKit

struct ConsoleDiscoveryView: View {
    @EnvironmentObject private var consoleStore: ConsoleStore
    @Environment(\.dismiss) private var dismiss

    @StateObject private var model = DiscoveryViewModel()
    @State private var showingManualEntry = false

    var body: some View {
        ZStack {
            AppBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    content
                    addByAddressButton
                    footnote
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
            .scrollIndicators(.hidden)
        }
        .navigationTitle("Consoles")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Close") { dismiss() }
                    .foregroundStyle(Palette.textSecondary)
            }
            ToolbarItem(placement: .primaryAction) {
                Button {
                    showingManualEntry = true
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("Add a console by address")
            }
        }
        .sheet(isPresented: $showingManualEntry) {
            ManualConsoleSheet()
        }
        .task {
            await model.scanIfNeeded()
        }
    }

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .idle, .scanning:
            scanningState
        case .results:
            resultsState
        case .empty:
            emptyState
        case .failed(let message):
            failedState(message)
        }
    }

    private var scanningState: some View {
        VStack(spacing: 18) {
            RadarView(isScanning: true)
                .frame(maxWidth: .infinity)
                .padding(.top, 12)

            Text("Looking for consoles on your Wi-Fi")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(Palette.textPrimary)
                .multilineTextAlignment(.center)

            Text("PlayStream sends a standard SSDP discovery request on the network this iPhone is on. A console answers only when it is switched on and awake.")
                .font(Typography.body)
                .foregroundStyle(Palette.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            Text("If iOS asks for local network access, allow it so consoles can answer.")
                .font(.system(size: 12))
                .foregroundStyle(Palette.textTertiary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }

    private var resultsState: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(model.consoles.count == 1 ? "1 console answered" : "\(model.consoles.count) consoles answered")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Palette.textPrimary)
                Spacer()
                Button {
                    Task { await model.scan(seconds: 6) }
                } label: {
                    Text("Scan again")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Palette.accent)
                }
            }

            ForEach(model.consoles) { console in
                DiscoveredConsoleCard(
                    console: console,
                    isSaved: consoleStore.profile(withHost: console.host) != nil
                ) {
                    save(console)
                }
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 18) {
            RadarView(isScanning: false)
                .frame(maxWidth: .infinity)

            Text("No console answered")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(Palette.textPrimary)

            Text("Either there is no console on this network, or it does not answer discovery requests. A console answers when it is switched on, awake and on the same Wi-Fi as this iPhone.")
                .font(Typography.body)
                .foregroundStyle(Palette.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            Text("If you declined the local network prompt, iOS will not deliver any answer and this screen stays empty. Allow local network access for PlayStream in Settings, then scan again.")
                .font(.system(size: 12))
                .foregroundStyle(Palette.textTertiary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            VStack(spacing: 10) {
                Button {
                    Task { await model.scan(seconds: 6) }
                } label: {
                    Text("Scan again")
                }
                .buttonStyle(SecondaryActionButtonStyle(tint: Palette.textPrimary))

                Button {
                    openSystemSettings()
                } label: {
                    Text("Open iOS Settings")
                }
                .buttonStyle(SecondaryActionButtonStyle(tint: Palette.textSecondary))
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }

    private func openSystemSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }

    private func failedState(_ message: String) -> some View {
        VStack(spacing: 14) {
            EmptyStateCard(
                icon: "exclamationmark.triangle",
                title: "The search could not run",
                message: message,
                actionTitle: "Try again",
                action: {
                    Task { await model.scan(seconds: 6) }
                }
            )
        }
    }

    private var addByAddressButton: some View {
        Button {
            showingManualEntry = true
        } label: {
            Text("Add by IP address")
        }
        .buttonStyle(SecondaryActionButtonStyle(tint: Palette.textPrimary))
    }

    private var footnote: some View {
        Text("Discovery uses the same network only. Nothing is scanned on the internet, and no account of yours is used.")
            .font(.system(size: 12))
            .foregroundStyle(Palette.textTertiary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func save(_ console: DiscoveredConsole) {
        consoleStore.add(
            ConsoleProfile(
                name: console.displayName,
                model: console.model,
                host: console.host,
                remotePlayPort: console.remotePlayPort
            )
        )
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
}

struct DiscoveredConsoleCard: View {
    var console: DiscoveredConsole
    var isSaved: Bool
    var onSave: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Palette.cardElevated, Palette.well],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                Image(systemName: "dot.radiowaves.left.and.right")
                    .font(.system(size: 18, weight: .regular))
                    .foregroundStyle(Palette.accent)
            }
            .frame(width: 52, height: 52)
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Palette.border, lineWidth: 1)
            )

            VStack(alignment: .leading, spacing: 4) {
                Text(console.displayName)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Palette.textPrimary)
                    .lineLimit(1)
                Text(console.subtitle)
                    .font(.system(size: 13))
                    .foregroundStyle(Palette.textSecondary)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    Circle()
                        .fill(Palette.accent)
                        .frame(width: 6, height: 6)
                    Text("Answered · " + console.lastSeenLabel.lowercased())
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.textTertiary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 8)

            if isSaved {
                HStack(spacing: 5) {
                    Image(systemName: "checkmark")
                        .font(.system(size: 12, weight: .bold))
                    Text("Saved")
                        .font(.system(size: 13, weight: .semibold))
                }
                .foregroundStyle(Palette.accent)
                .accessibilityLabel("Saved")
            } else {
                Button(action: onSave) {
                    Text("Save")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Palette.accent)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(
                            Capsule(style: .continuous)
                                .fill(Palette.accent.opacity(0.14))
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(Palette.accent.opacity(0.35), lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Save \(console.displayName)")
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Palette.card)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(Palette.border, lineWidth: 1)
        )
    }
}

#Preview {
    NavigationStack {
        ConsoleDiscoveryView()
    }
    .environmentObject(AppServices.live.consoles)
    .preferredColorScheme(.dark)
}
