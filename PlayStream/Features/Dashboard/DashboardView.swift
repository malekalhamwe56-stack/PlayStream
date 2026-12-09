//
//  DashboardView.swift
//  PlayStream
//

import SwiftUI

struct DashboardView: View {
    @StateObject private var model = DashboardViewModel()

    @EnvironmentObject private var consoleStore: ConsoleStore
    @EnvironmentObject private var wake: ConsoleWakeService
    /// True once a quick action may open its screen: the dashboard is showing
    /// and the lock, if one is on, has been passed.
    @Environment(\.deliversQuickActions) private var deliversQuickActions
    @ObservedObject private var quickActions = QuickActionRouter.shared

    @State private var showingDiscovery = false
    @State private var showingSettings = false
    @State private var showingSessionHistory = false
    @State private var showingPlayTime = false
    @State private var showingDiagnostics = false
    @State private var showingSwitcher = false

    var body: some View {
        ZStack {
            AppBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    header
                    heroSection
                    quickChips
                    diagnosticsRow
                    sessionsSection
                    disclaimer
                }
                .padding(.horizontal, 20)
                .padding(.top, 4)
                .padding(.bottom, 28)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .task {
            model.start()
        }
        .navigationDestination(for: ConsoleProfile.self) { profile in
            ConsoleDetailView(profileID: profile.id)
        }
        .navigationDestination(for: SessionRecord.self) { record in
            SessionDetailView(recordID: record.id)
        }
        .sheet(isPresented: $showingDiscovery) {
            NavigationStack {
                ConsoleDiscoveryView()
            }
        }
        .sheet(isPresented: $showingSettings) {
            SettingsSheet()
        }
        .sheet(isPresented: $showingSessionHistory) {
            SessionHistorySheet()
        }
        .sheet(isPresented: $showingPlayTime) {
            NavigationStack {
                PlayTimeView()
            }
        }
        .sheet(isPresented: $showingDiagnostics) {
            DiagnosticsView(console: model.activeConsole)
        }
        .sheet(isPresented: $showingSwitcher) {
            ConsoleSwitcherView()
        }
        .fullScreenCover(item: $model.playerConsole) { console in
            PlayerView(console: console)
        }
        .onAppear {
            handleQuickAction()
        }
        .onChange(of: quickActions.pending) { _ in
            handleQuickAction()
        }
        .onChange(of: deliversQuickActions) { _ in
            handleQuickAction()
        }
        .alert(
            model.connectMessage?.title ?? "PlayStream",
            isPresented: connectAlertBinding,
            presenting: model.connectMessage
        ) { _ in
            Button("OK", role: .cancel) {}
        } message: { message in
            Text(message.message)
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .center) {
            Text("PlayStream")
                .font(Typography.wordmark)
                .tracking(-1.2)
                .foregroundStyle(Palette.textPrimary)

            Spacer()

            GlassCircleButton(
                systemImage: "gearshape.fill",
                accessibilityLabel: "Settings"
            ) {
                showingSettings = true
            }
        }
        .padding(.top, 6)
    }

    // MARK: - Hero

    @ViewBuilder
    private var heroSection: some View {
        if let console = model.activeConsole {
            consoleHero(console)
        } else {
            emptyHero
        }
    }

    private func consoleHero(_ console: ConsoleProfile) -> some View {
        VStack(alignment: .leading, spacing: 20) {
            ZStack(alignment: .topTrailing) {
                VStack(alignment: .leading, spacing: 9) {
                    HStack(spacing: 8) {
                        Text("LAST CONSOLE")
                            .font(Typography.micro)
                            .tracking(1.7)
                            .foregroundStyle(Palette.textSecondary)

                        Spacer(minLength: 4)

                        Button {
                            showingSwitcher = true
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "chevron.up.chevron.down")
                                    .font(.system(size: 10, weight: .bold))
                                Text("Switch")
                                    .font(.system(size: 12, weight: .semibold))
                            }
                            .foregroundStyle(Palette.accent)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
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
                        .accessibilityLabel("Choose which console the dashboard shows")
                    }

                    NavigationLink(value: console) {
                        HStack(spacing: 6) {
                            Text(console.name)
                                .font(.system(size: 30, weight: .bold))
                                .tracking(-0.9)
                                .foregroundStyle(Palette.textPrimary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(Palette.textTertiary)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(console.name), console details")

                    HStack(spacing: 3) {
                        StatusDot(color: statusColor, isPulsing: model.isChecking)
                        Text(model.statusText)
                            .font(.system(size: 16, weight: .medium))
                            .foregroundStyle(Palette.textSecondary)
                            .lineLimit(1)
                    }

                    HStack(spacing: 6) {
                        Image(systemName: model.isRemote ? "globe" : "house.fill")
                            .font(.system(size: 10, weight: .semibold))
                        Text(model.routeLabel)
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .foregroundStyle(Palette.textSecondary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(Palette.well))
                    .overlay(Capsule().strokeBorder(Palette.border, lineWidth: 1))
                    .accessibilityLabel("Route: \(model.routeLabel)")
                }
                .padding(.trailing, 96)
                .frame(maxWidth: .infinity, alignment: .leading)

                ConsoleSilhouette()
                    .frame(width: 104, height: 118)
                    .padding(.top, 2)
            }

            runningRow

            lastPlayedRow(console)

            HStack(alignment: .center, spacing: 14) {
                Button {
                    Task { await model.connect() }
                } label: {
                    HStack(spacing: 10) {
                        if model.isConnecting {
                            ProgressView()
                                .tint(.white)
                        } else {
                            Image(systemName: "play.fill")
                                .font(.system(size: 17, weight: .bold))
                        }
                        Text(model.isConnecting ? "Connecting" : "Connect")
                    }
                }
                .buttonStyle(PrimaryActionButtonStyle(isEnabled: !model.isConnecting))
                .disabled(model.isConnecting)

                QualityRingView(quality: model.quality, subtitle: model.latencyLabel)
                    .frame(width: 78)
            }

            wakeRow(console)
        }
        .padding(22)
        .background(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(Palette.card)
        )
        .overlay(alignment: .topTrailing) {
            RadialGradient(
                colors: [Palette.accent.opacity(0.20), Color.clear],
                center: .topTrailing,
                startRadius: 2,
                endRadius: 230
            )
            .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
            .allowsHitTesting(false)
        }
        .overlay(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .strokeBorder(Palette.border, lineWidth: 1)
        )
    }

    /// What this console last played, read from the newest session recorded for
    /// it. It opens this console's own history, and a console with nothing in
    /// the history says so rather than showing another console's game.
    private func lastPlayedRow(_ console: ConsoleProfile) -> some View {
        NavigationLink {
            ConsoleHistoryView(profileID: console.id)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "play.circle.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Palette.accent)
                    .frame(width: 28, height: 28)
                    .background(Circle().fill(Palette.accent.opacity(0.14)))

                VStack(alignment: .leading, spacing: 3) {
                    Text("LAST PLAYED")
                        .font(.system(size: 10, weight: .semibold))
                        .tracking(1.4)
                        .foregroundStyle(Palette.textSecondary)

                    if let record = model.lastPlayed {
                        Text(record.title)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Palette.textPrimary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)

                        Text(record.whenLabel)
                            .font(.system(size: 12))
                            .foregroundStyle(Palette.textSecondary)
                            .lineLimit(1)
                    } else {
                        Text("Nothing played here yet")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Palette.textPrimary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                }

                Spacer(minLength: 8)

                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Palette.textTertiary)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Palette.well)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Palette.border, lineWidth: 1)
            )
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(lastPlayedLabel)
    }

    private var lastPlayedLabel: String {
        guard let record = model.lastPlayed else {
            return "Last played: nothing played on this console yet. Open its history"
        }
        return "Last played \(record.title), \(record.whenLabel). Open this console's history"
    }

    /// What the console has open right now, read from its own status reply during
    /// the connection check. A console that stopped answering keeps the last title
    /// it reported, greyed out and dated rather than shown as current.
    private var runningRow: some View {
        let title = model.runningTitle
        let isCurrent = title.isCurrent

        return HStack(spacing: 12) {
            Image(systemName: isCurrent ? "gamecontroller.fill" : "clock.arrow.circlepath")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(isCurrent ? Palette.accent : Palette.textTertiary)
                .frame(width: 28, height: 28)
                .background(
                    Circle().fill(
                        isCurrent ? Palette.accent.opacity(0.14) : Palette.well
                    )
                )

            VStack(alignment: .leading, spacing: 3) {
                Text("ON THE CONSOLE")
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(1.4)
                    .foregroundStyle(Palette.textSecondary)

                Text(title.headline)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(isCurrent ? Palette.textPrimary : Palette.textTertiary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)

                Text(title.caption)
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.textTertiary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)

                if let details = reportedDetailsLine {
                    Text(details)
                        .font(.system(size: 11))
                        .foregroundStyle(Palette.textTertiary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .padding(.top, 1)
                }
            }

            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Palette.well)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Palette.border, lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
    }

    /// The console's own family, system software and nickname, when it reported
    /// them. A console that stopped answering keeps what it last reported, and the
    /// line says so.
    private var reportedDetailsLine: String? {
        let details = model.reportedDetails
        guard details.facts != nil else { return nil }
        if details.isCurrent {
            return details.summaryLine
        }
        return "\(details.summaryLine) · last seen"
    }

    /// Wakes a console in standby with the registration it already holds. A
    /// console that answers has the dashboard's own check run again, so its
    /// status dot turns ready without anything else being tapped.
    private func wakeRow(_ console: ConsoleProfile) -> some View {
        let state = wake.state(for: console.id)

        return VStack(alignment: .leading, spacing: 8) {
            Button {
                Task { await wakeConsole(console) }
            } label: {
                HStack(spacing: 9) {
                    if state.isWaking {
                        ProgressView()
                            .tint(Palette.textPrimary)
                    } else {
                        Image(systemName: "power")
                            .font(.system(size: 15, weight: .semibold))
                    }
                    Text(state.isWaking ? "Waking" : "Wake console")
                }
            }
            .buttonStyle(SecondaryActionButtonStyle())
            .disabled(!wake.canWake(console) || state.isWaking)

            if let note = wakeNote(for: console) {
                Text(note.text)
                    .font(.system(size: 12))
                    .foregroundStyle(note.tint)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func wakeConsole(_ console: ConsoleProfile) async {
        let state = await wake.wake(console)
        if case .answered = state {
            await model.check(console)
        }
    }

    private func wakeNote(for console: ConsoleProfile) -> (text: String, tint: Color)? {
        guard wake.isAvailable else {
            return ("This build has no engine linked, so no wake packet can be sent.", Palette.textTertiary)
        }

        guard wake.hasRegistration(for: console) else {
            return ("Pair this console first: waking it needs the registration key it issued.", Palette.textTertiary)
        }

        switch wake.state(for: console.id) {
        case .idle, .waking:
            return nil
        case .answered(let latency):
            return ("\(console.name) answered in \(Int((latency * 1000).rounded())) ms.", Palette.accent)
        case .noAnswer(let reason), .failed(let reason):
            return (reason, Palette.warning)
        }
    }

    private var emptyHero: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("GET STARTED")
                .font(Typography.micro)
                .tracking(1.7)
                .foregroundStyle(Palette.textSecondary)

            Text("No console yet")
                .font(.system(size: 30, weight: .bold))
                .tracking(-0.9)
                .foregroundStyle(Palette.textPrimary)

            Text("PlayStream searches the network this iPhone is on with a standard discovery request. A console is added only once it answers.")
                .font(Typography.body)
                .foregroundStyle(Palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            Button {
                showingDiscovery = true
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "dot.radiowaves.left.and.right")
                        .font(.system(size: 17, weight: .bold))
                    Text("Scan for consoles")
                }
            }
            .buttonStyle(PrimaryActionButtonStyle())
            .padding(.top, 10)
        }
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(Palette.card)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .strokeBorder(Palette.border, lineWidth: 1)
        )
    }

    // MARK: - Quick settings

    private var quickChips: some View {
        HStack(spacing: 12) {
            QuickChip(
                icon: "display",
                title: model.resolutionLabel,
                caption: "Resolution"
            )
            QuickChip(
                icon: "speedometer",
                title: model.frameRateLabel,
                caption: "fps"
            )
            QuickChip(
                icon: "gamecontroller.fill",
                title: model.controllerName,
                caption: model.controllerCaption
            )
        }
    }

    // MARK: - Diagnostics

    private var diagnosticsRow: some View {
        Button {
            showingDiagnostics = true
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "waveform.path.ecg")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Palette.accent)
                    .frame(width: 24)

                VStack(alignment: .leading, spacing: 2) {
                    Text("Connection diagnostics")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Palette.textPrimary)
                    Text("Latency, route and a full test")
                        .font(.system(size: 13))
                        .foregroundStyle(Palette.textSecondary)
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

    // MARK: - Sessions

    private var sessionsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitleRow(title: "Recent sessions", actionTitle: "See all", action: {
                showingSessionHistory = true
            })

            if model.recentSessions.isEmpty {
                EmptyStateCard(
                    icon: "clock.arrow.circlepath",
                    title: "No sessions yet",
                    message: "Sessions you stream will appear here with the game and how long you played."
                )
            } else {
                ForEach(model.recentSessions) { record in
                    NavigationLink(value: record) {
                        SessionRow(record: record)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var disclaimer: some View {
        Text("Independent app. Not affiliated with Sony Interactive Entertainment.")
            .font(.system(size: 12))
            .foregroundStyle(Palette.textTertiary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(.top, 4)
    }

    // MARK: - Quick actions

    /// Opens the screen the icon's quick action names. The action is taken once,
    /// so one tap opens one screen, and one picked while the app is locked is
    /// left for after the lock has been passed.
    private func handleQuickAction() {
        guard deliversQuickActions else { return }
        guard let action = quickActions.take() else { return }

        switch action {
        case .pinnedConsole:
            // The dashboard is about the pinned console, so it is the one it
            // shows when the app opens on it.
            if let pinned = consoleStore.pinned {
                consoleStore.markActive(id: pinned.id)
                model.refresh()
            }
        case .recentSessions:
            showingSessionHistory = true
        case .playTime:
            showingPlayTime = true
        }
    }

    // MARK: - Helpers

    private var statusColor: Color {
        switch model.statusTone {
        case .positive: return Palette.accent
        case .negative: return Palette.warning
        case .neutral: return Palette.textTertiary
        }
    }

    private var connectAlertBinding: Binding<Bool> {
        Binding(
            get: { model.connectMessage != nil },
            set: { isPresented in
                if !isPresented {
                    model.connectMessage = nil
                }
            }
        )
    }
}

struct SessionRow: View {
    var record: SessionRecord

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
                Image(systemName: "gamecontroller.fill")
                    .font(.system(size: 18, weight: .regular))
                    .foregroundStyle(Palette.accent.opacity(0.85))
            }
            .frame(width: 56, height: 56)
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Palette.border, lineWidth: 1)
            )

            VStack(alignment: .leading, spacing: 4) {
                Text(record.title)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Palette.textPrimary)
                    .lineLimit(1)
                Text(record.whenLabel)
                    .font(.system(size: 14))
                    .foregroundStyle(Palette.textSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Palette.textTertiary)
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
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    NavigationStack {
        DashboardView()
    }
    .environmentObject(AppServices.live.consoles)
    .environmentObject(AppServices.live.sessions)
    .environmentObject(AppServices.live.preferences)
    .environmentObject(AppServices.live.pairing)
    .environmentObject(AppServices.live.wake)
    .preferredColorScheme(.dark)
}
