//
//  SettingsSheet.swift
//  PlayStream
//

import SwiftUI
import UIKit

struct SettingsSheet: View {
    @EnvironmentObject private var consoleStore: ConsoleStore
    @EnvironmentObject private var controllers: ControllerManager
    @EnvironmentObject private var streamQuality: StreamQualityStore
    @EnvironmentObject private var audioSettings: AudioSettingsStore
    @EnvironmentObject private var appPreferences: AppPreferencesStore
    @EnvironmentObject private var connectionLog: ConnectionLogStore
    @EnvironmentObject private var psn: PSNAccountService
    @Environment(\.dismiss) private var dismiss

    @State private var showingRemoveAll = false
    @State private var showingPSNSignIn = false

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()

                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        connectivityCard
                        streamingCard
                        audioCard
                        controllersCard
                        preferencesCard
                        consolesCard
                        backupCard
                        aboutCard
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    .padding(.bottom, 28)
                }
                .scrollIndicators(.hidden)
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                        .foregroundStyle(Palette.textSecondary)
                }
            }
            .navigationDestination(for: ConsoleProfile.self) { profile in
                ConsoleDetailView(profileID: profile.id)
            }
            .sheet(isPresented: $showingPSNSignIn) {
                PSNSignInView()
            }
            .confirmationDialog(
                "Remove every saved console?",
                isPresented: $showingRemoveAll,
                titleVisibility: .visible
            ) {
                Button("Remove all", role: .destructive) {
                    consoleStore.removeAll()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Saved consoles and their names are deleted from this iPhone. Nothing changes on the consoles themselves.")
            }
        }
    }

    private var connectivityCard: some View {
        settingsCard(title: "LOCAL NETWORK") {
            Text("iOS asks for local network access the first time PlayStream scans your Wi-Fi. A console can only answer while the app is allowed on the network.")
                .font(Typography.body)
                .foregroundStyle(Palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            Text("PlayStream never asks for access to your internet connection, your account or your console's credentials in this build.")
                .font(.system(size: 12))
                .foregroundStyle(Palette.textTertiary)
                .fixedSize(horizontal: false, vertical: true)

            Button {
                openSystemSettings()
            } label: {
                Text("Open iOS Settings")
            }
            .buttonStyle(SecondaryActionButtonStyle())

            DividerLine()

            NavigationLink {
                ConnectionLogView()
            } label: {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Connection log")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(Palette.textPrimary)
                        Text(connectionLog.countLabel)
                            .font(.system(size: 13))
                            .foregroundStyle(Palette.textSecondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Palette.textTertiary)
                }
            }
            .buttonStyle(.plain)
        }
    }

    private var streamingCard: some View {
        settingsCard(title: "STREAMING") {
            NavigationLink {
                StreamingSettingsView(
                    consoleID: consoleStore.lastActive?.id,
                    consoleName: consoleStore.lastActive?.name
                )
            } label: {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Stream quality")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(Palette.textPrimary)
                        Text(
                            consoleStore.lastActive.map { console in
                                "\(streamQuality.settings(for: console.id).resolution.label) · \(streamQuality.settings(for: console.id).frameRate.label) fps · \(console.name)"
                            } ?? "Default: \(streamQuality.globalSettings.resolution.label) · \(streamQuality.globalSettings.frameRate.label) fps"
                        )
                        .font(.system(size: 13))
                        .foregroundStyle(Palette.textSecondary)
                        .lineLimit(1)
                    }
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Palette.textTertiary)
                }
            }
            .buttonStyle(.plain)

            DividerLine()

            Button {
                showingPSNSignIn = true
            } label: {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("PlayStation Network")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(Palette.textPrimary)
                        Text(psn.summary)
                            .font(.system(size: 13))
                            .foregroundStyle(Palette.textSecondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Palette.textTertiary)
                }
            }
            .buttonStyle(.plain)
        }
    }

    private var controllersCard: some View {
        settingsCard(title: "CONTROLLERS") {
            NavigationLink {
                ControllerSettingsView()
            } label: {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Controller settings")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(Palette.textPrimary)
                        Text(
                            controllers.connected.isEmpty
                                ? "No controller connected"
                                : controllers.connected.map { $0.name }.joined(separator: ", ")
                        )
                        .font(.system(size: 13))
                        .foregroundStyle(Palette.textSecondary)
                        .lineLimit(1)
                    }
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Palette.textTertiary)
                }
            }
            .buttonStyle(.plain)
        }
    }

    private var consolesCard: some View {
        settingsCard(title: "SAVED CONSOLES") {
            if consoleStore.profiles.isEmpty {
                Text("No console saved yet. Find one on your network, or add it by its address.")
                    .font(Typography.body)
                    .foregroundStyle(Palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ForEach(consoleStore.profiles.sorted { $0.savedAt > $1.savedAt }) { profile in
                    NavigationLink(value: profile) {
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(profile.name)
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundStyle(Palette.textPrimary)
                                    .lineLimit(1)
                                Text(profile.addressLabel)
                                    .font(.system(size: 13))
                                    .foregroundStyle(Palette.textSecondary)
                                    .lineLimit(1)
                            }
                            Spacer(minLength: 8)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(Palette.textTertiary)
                        }
                        .padding(.vertical, 6)
                    }
                    .buttonStyle(.plain)
                }

                Button {
                    showingRemoveAll = true
                } label: {
                    Text("Remove all saved consoles")
                }
                .buttonStyle(SecondaryActionButtonStyle(tint: Palette.danger))
                .padding(.top, 4)
            }

            if let loadIssue = consoleStore.loadIssue {
                Text(loadIssue)
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.warning)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var backupCard: some View {
        settingsCard(title: "BACK UP") {
            NavigationLink {
                BackupView()
            } label: {
                navigationRow(
                    title: "Back up and restore",
                    subtitle: "\(consoleStore.profiles.count) consoles · no pairing keys"
                )
            }
            .buttonStyle(.plain)
        }
    }

    /// The audio, preference and legal screens, each one a link from here.
    private var audioCard: some View {
        settingsCard(title: "AUDIO") {
            NavigationLink {
                AudioSettingsView()
            } label: {
                navigationRow(
                    title: "Audio",
                    subtitle: "\(audioSettings.settings.destination.title) · \(Int((audioSettings.settings.masterVolume * 100).rounded()))%"
                )
            }
            .buttonStyle(.plain)
        }
    }

    private var preferencesCard: some View {
        settingsCard(title: "PREFERENCES") {
            NavigationLink {
                PreferencesView()
            } label: {
                navigationRow(
                    title: "Preferences",
                    subtitle: "\(appPreferences.preferences.appearance.title) · haptics \(appPreferences.preferences.hapticsEnabled ? "on" : "off")"
                )
            }
            .buttonStyle(.plain)
        }
    }

    private var aboutCard: some View {
        settingsCard(title: "ABOUT & LEGAL") {
            NavigationLink {
                AboutView()
            } label: {
                navigationRow(
                    title: "About PlayStream",
                    subtitle: "Version \(Self.versionLabel) · privacy, licences, support"
                )
            }
            .buttonStyle(.plain)
        }
    }

    private func navigationRow(title: String, subtitle: String) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Palette.textPrimary)
                Text(subtitle)
                    .font(.system(size: 13))
                    .foregroundStyle(Palette.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Palette.textTertiary)
        }
        .padding(.vertical, 4)
    }

    private func settingsCard<Content: View>(
        title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title)
                .font(Typography.micro)
                .tracking(1.5)
                .foregroundStyle(Palette.textSecondary)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 18, cornerRadius: 24)
    }

    private func openSystemSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }

    private static var versionLabel: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(version) (\(build))"
    }
}

struct SessionHistorySheet: View {
    @EnvironmentObject private var sessionStore: SessionStore
    @EnvironmentObject private var sortStore: SessionSortStore
    @Environment(\.dismiss) private var dismiss

    @State private var query = ""
    @State private var consoleFilter: String?

    /// The history in the chosen order, before the filter and the search narrow it.
    private var orderedRecords: [SessionRecord] {
        sortStore.order.sorted(sessionStore.records)
    }

    private var consoleOptions: [SessionConsoleOption] {
        SessionConsoleFilter.options(for: sessionStore.records)
    }

    /// The console the list is narrowed to, or nothing for every console.
    private var filterSelection: String? {
        SessionConsoleFilter.resolved(consoleFilter, options: consoleOptions)
    }

    /// What the list shows: the ordered history, narrowed by the console and the
    /// search.
    private var records: [SessionRecord] {
        let filtered = SessionConsoleFilter.apply(filterSelection, to: orderedRecords)
        return SessionSearch.filter(filtered, query: query)
    }

    private var isSearching: Bool {
        !SessionSearch.trimmed(query).isEmpty
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()

                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        if sessionStore.records.isEmpty {
                            EmptyStateCard(
                                icon: "clock.arrow.circlepath",
                                title: "No sessions yet",
                                message: "A session is recorded only when a stream has actually been played. This build links no console engine, so the history is empty."
                            )
                        } else {
                            playTimeRow
                            if consoleOptions.count > 1 {
                                consoleChips
                            }
                            searchField
                            sortControl
                            Text(sortStore.order.explanation)
                                .font(.system(size: 12))
                                .foregroundStyle(Palette.textTertiary)
                                .padding(.horizontal, 4)
                                .fixedSize(horizontal: false, vertical: true)

                            if records.isEmpty {
                                noMatchCard
                            } else {
                                ForEach(records) { record in
                                    NavigationLink(value: record) {
                                        SessionRow(record: record)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)
                    .padding(.top, 12)
                    .padding(.bottom, 28)
                }
                .scrollIndicators(.hidden)
            }
            .navigationTitle("Sessions")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: SessionRecord.self) { record in
                SessionDetailView(recordID: record.id)
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                        .foregroundStyle(Palette.textSecondary)
                }
            }
        }
    }

    /// Opens the play-time summary, worked out from the sessions themselves.
    private var playTimeRow: some View {
        NavigationLink {
            PlayTimeView()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "chart.bar.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Palette.accent)
                    .frame(width: 24)

                VStack(alignment: .leading, spacing: 2) {
                    Text("Play time")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Palette.textPrimary)
                    Text(thisMonthLine)
                        .font(.system(size: 13))
                        .foregroundStyle(Palette.textSecondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 8)

                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Palette.textTertiary)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Palette.card)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(Palette.border, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private var thisMonthLine: String {
        let summary = PlayTimeSummary.make(records: sessionStore.records, period: .month)
        guard !summary.isEmpty else { return "Nothing played this month" }
        return "This month · \(summary.totalLabel)"
    }

    /// The consoles the history holds, with All first. A console with nothing in
    /// the history is not offered, and the choice lasts while the sheet is open.
    private var consoleChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(consoleOptions) { option in
                    let isSelected = option.isAll
                        ? filterSelection == nil
                        : filterSelection == option.consoleName

                    Button {
                        consoleFilter = option.isAll ? nil : option.consoleName
                    } label: {
                        Text(option.title)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(isSelected ? Palette.textPrimary : Palette.textSecondary)
                            .lineLimit(1)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(
                                        isSelected
                                            ? Palette.accent.opacity(0.24)
                                            : Palette.well
                                    )
                            )
                            .overlay(
                                Capsule(style: .continuous)
                                    .strokeBorder(
                                        isSelected
                                            ? Palette.accent.opacity(0.6)
                                            : Palette.border,
                                        lineWidth: 1
                                    )
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(
                        option.isAll ? "Show every console" : "Only \(option.consoleName)"
                    )
                }
            }
            .padding(.vertical, 2)
        }
    }

    /// Filters the history by a session's title or its console's name as it is
    /// typed, with a way to clear it again.
    private var searchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Palette.textTertiary)

            TextField("Search sessions or consoles", text: $query)
                .font(.system(size: 16))
                .foregroundStyle(Palette.textPrimary)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .submitLabel(.search)

            if isSearching {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 16))
                        .foregroundStyle(Palette.textTertiary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Palette.well)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Palette.border, lineWidth: 1)
        )
    }

    /// Shown when the search finds nothing, rather than an empty list.
    private var noMatchCard: some View {
        EmptyStateCard(
            icon: "magnifyingglass",
            title: "Nothing matches “\(SessionSearch.trimmed(query))”",
            message: "No session here has that title, and no session ran on a console with that name.",
            actionTitle: "Clear search",
            action: {
                query = ""
            }
        )
    }

    /// The two orders the history can be read in. The choice is remembered, and
    /// it only changes the order: no record is altered.
    private var sortControl: some View {
        HStack(spacing: 8) {
            ForEach(SessionSortOrder.allCases) { order in
                Button {
                    sortStore.set(order)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: order == .newestFirst ? "arrow.down" : "arrow.up.arrow.down")
                            .font(.system(size: 10, weight: .bold))
                        Text(order.title)
                            .font(.system(size: 13, weight: .semibold))
                    }
                    .foregroundStyle(
                        sortStore.order == order ? Palette.textPrimary : Palette.textSecondary
                    )
                    .frame(maxWidth: .infinity, minHeight: 36)
                    .background(
                        Capsule(style: .continuous)
                            .fill(
                                sortStore.order == order
                                    ? Palette.accent.opacity(0.24)
                                    : Palette.well
                            )
                    )
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(
                                sortStore.order == order
                                    ? Palette.accent.opacity(0.6)
                                    : Palette.border,
                                lineWidth: 1
                            )
                    )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Sort by \(order.title.lowercased())")
            }
        }
        .padding(.bottom, 2)
    }
}

#Preview {
    SettingsSheet()
        .environmentObject(AppServices.live.consoles)
        .environmentObject(AppServices.live.sessions)
        .environmentObject(AppServices.live.sessionSort)
        .environmentObject(AppServices.live.pairing)
        .environmentObject(AppServices.live.controllers)
        .environmentObject(AppServices.live.controllerSettings)
        .environmentObject(AppServices.live.streamQuality)
        .environmentObject(AppServices.live.audioSettings)
        .environmentObject(AppServices.live.appPreferences)
        .preferredColorScheme(.dark)
}
