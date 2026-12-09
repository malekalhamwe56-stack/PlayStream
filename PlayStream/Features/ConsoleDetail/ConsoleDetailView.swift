//
//  ConsoleDetailView.swift
//  PlayStream
//

import SwiftUI

struct ConsoleDetailView: View {
    let profileID: UUID

    @EnvironmentObject private var consoleStore: ConsoleStore
    @EnvironmentObject private var sessionStore: SessionStore
    @EnvironmentObject private var pairing: ConsolePairingService
    @EnvironmentObject private var wake: ConsoleWakeService
    @Environment(\.dismiss) private var dismiss

    @State private var showingRename = false
    @State private var showingRemove = false
    @State private var showingPairing = false
    @State private var showingForgetPairing = false
    @State private var draftName = ""
    @State private var probeState: ProbeState = .idle
    /// The family, system software and nickname the console reports about itself,
    /// from the same status reply the check asks for.
    @State private var reported: ConsoleReportedDetails = .unknown

    private let inspector = NetworkInspector()

    private enum ProbeState: Equatable {
        case idle
        case checking
        case reachable(TimeInterval)
        case unreachable(String)
    }

    var body: some View {
        ZStack {
            AppBackground()

            if let profile = consoleStore.profile(withID: profileID) {
                content(for: profile)
            } else {
                EmptyStateCard(
                    icon: "questionmark.circle",
                    title: "This console is no longer saved",
                    message: "It was removed from this iPhone. You can find it again from the console list."
                )
                .padding(20)
            }
        }
        .navigationTitle("Console")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            pairing.refresh(consoleID: profileID)
        }
        .fullScreenCover(isPresented: $showingPairing) {
            PairingSheet(consoleID: profileID)
        }
        .alert("Rename console", isPresented: $showingRename) {
            TextField("Console name", text: $draftName)
            Button("Save") {
                consoleStore.rename(id: profileID, to: draftName)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Give this console a name you recognise.")
        }
        .confirmationDialog(
            "Remove this console?",
            isPresented: $showingRemove,
            titleVisibility: .visible
        ) {
            Button("Remove console", role: .destructive) {
                consoleStore.remove(id: profileID)
                dismiss()
            }
            Button("Keep it", role: .cancel) {}
        } message: {
            Text("This removes the saved profile from this iPhone. Nothing changes on the console itself.")
        }
        .confirmationDialog(
            "Forget this console's pairing?",
            isPresented: $showingForgetPairing,
            titleVisibility: .visible
        ) {
            Button("Forget pairing", role: .destructive) {
                pairing.forget(consoleID: profileID)
            }
            Button("Keep it", role: .cancel) {}
        } message: {
            Text("The registration saved in the Keychain is deleted and this console returns to unpaired. Nothing changes on the console itself.")
        }
    }

    private func content(for profile: ConsoleProfile) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header(for: profile)
                detailsCard(for: profile)
                reportedCard(for: profile)
                routeCard(for: profile)
                connectionCard(for: profile)
                wakeCard(for: profile)
                playedHereCard(for: profile)
                actions(for: profile)
                footnote
            }
            .padding(.horizontal, 20)
            .padding(.top, 10)
            .padding(.bottom, 28)
        }
        .scrollIndicators(.hidden)
    }

    private func header(for profile: ConsoleProfile) -> some View {
        HStack(spacing: 16) {
            ZStack {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Palette.card)
                ConsoleSilhouette()
                    .frame(width: 46, height: 54)
            }
            .frame(width: 72, height: 72)
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(Palette.border, lineWidth: 1)
            )

            VStack(alignment: .leading, spacing: 4) {
                Text(profile.name)
                    .font(.system(size: 24, weight: .bold))
                    .tracking(-0.6)
                    .foregroundStyle(Palette.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(profile.model.shortName + " · " + profile.addressLabel)
                    .font(.system(size: 14))
                    .foregroundStyle(Palette.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }

            Spacer(minLength: 0)
        }
    }

    private func detailsCard(for profile: ConsoleProfile) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("DETAILS")
                .font(Typography.micro)
                .tracking(1.5)
                .foregroundStyle(Palette.textSecondary)

            InfoRow(label: "Model", value: profile.model.displayName)
            DividerLine()
            InfoRow(label: "Address", value: profile.addressLabel)
            DividerLine()
            InfoRow(label: "Saved", value: Self.dateFormatter.string(from: profile.savedAt))
            DividerLine()
            InfoRow(label: "Last successful connection", value: profile.lastConnectedLabel)
            DividerLine()
            InfoRow(
                label: "Pairing",
                value: pairingText,
                valueTint: pairingState.isPaired ? Palette.accent : Palette.textSecondary
            )
        }
        .cardSurface(padding: 18, cornerRadius: 24)
    }

    /// What the console says about itself, read from its own status reply. The
    /// figures are current only when the console answered; otherwise the last ones
    /// it reported are kept, with the time, so they read as the past. Its own
    /// name can be taken as the saved profile's name, which is only ever saved
    /// on this iPhone.
    private func reportedCard(for profile: ConsoleProfile) -> some View {
        let details = reported

        return VStack(alignment: .leading, spacing: 14) {
            Text("THE CONSOLE REPORTS")
                .font(Typography.micro)
                .tracking(1.5)
                .foregroundStyle(Palette.textSecondary)

            InfoRow(
                label: "Family",
                value: details.familyLabel,
                valueTint: details.isCurrent ? Palette.accent : Palette.textSecondary
            )
            DividerLine()
            InfoRow(
                label: "System software",
                value: details.systemVersionLabel,
                valueTint: details.isCurrent ? Palette.accent : Palette.textSecondary
            )
            DividerLine()
            InfoRow(
                label: "Its own name",
                value: details.nicknameLabel,
                valueTint: details.isCurrent ? Palette.accent : Palette.textSecondary
            )

            Text(details.caption)
                .font(.system(size: 12))
                .foregroundStyle(Palette.textTertiary)
                .fixedSize(horizontal: false, vertical: true)

            if let reportedName = details.reportedName(differingFrom: profile.name) {
                Button {
                    consoleStore.rename(id: profile.id, to: reportedName)
                    AppServices.live.widgetStatus.rename(consoleID: profile.id, to: reportedName)
                } label: {
                    HStack(spacing: 9) {
                        Image(systemName: "tag")
                            .font(.system(size: 15, weight: .semibold))
                        Text("Use console's name")
                    }
                }
                .buttonStyle(SecondaryActionButtonStyle())

                Text("Only the name saved on this iPhone changes. Nothing changes on the console itself.")
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 18, cornerRadius: 24)
    }

    /// Which way round the console is reached, and what that means for waiting
    /// and retrying. There is no switch here that could open a console up.
    private func routeCard(for profile: ConsoleProfile) -> some View {
        let route = inspector.route(to: profile.host)
        let policy = ConnectionPolicy.forRoute(route)

        return VStack(alignment: .leading, spacing: 12) {
            Text("ROUTE")
                .font(Typography.micro)
                .tracking(1.5)
                .foregroundStyle(Palette.textSecondary)

            HStack(spacing: 8) {
                Image(systemName: route == .remoteNetwork ? "globe" : "house.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(route == .remoteNetwork ? Palette.warning : Palette.accent)
                Text(route.title)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Palette.textPrimary)
            }

            DividerLine()
            InfoRow(
                label: "Waits",
                value: "\(Int(policy.probeTimeout)) s to answer, \(Int(policy.connectTimeout)) s to open a stream"
            )
            DividerLine()
            InfoRow(label: "Retries", value: "up to \(policy.maximumReconnectAttempts)")

            Text(
                route == .remoteNetwork
                    ? RemoteConnectionNotice.text
                    : "This console answers on the same network as this iPhone, so PlayStream reaches it directly and never asks the internet for it."
            )
            .font(.system(size: 12))
            .foregroundStyle(Palette.textTertiary)
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 18, cornerRadius: 24)
    }

    private func connectionCard(for profile: ConsoleProfile) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("CONNECTION")
                .font(Typography.micro)
                .tracking(1.5)
                .foregroundStyle(Palette.textSecondary)

            HStack(alignment: .center, spacing: 10) {
                StatusDot(color: probeTint, isPulsing: probeState == .checking)
                Text(probeText)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Palette.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Button {
                Task { await check(profile) }
            } label: {
                if probeState == .checking {
                    HStack(spacing: 10) {
                        ProgressView()
                            .tint(Palette.textPrimary)
                        Text("Checking")
                    }
                } else {
                    Text("Check connection")
                }
            }
            .buttonStyle(SecondaryActionButtonStyle())
            .disabled(probeState == .checking)
        }
        .cardSurface(padding: 18, cornerRadius: 24)
    }

    /// Wakes a console in standby with the registration the Keychain holds. A
    /// console that answers is shown as reachable straight away, and one that
    /// does not is reported as silent rather than as started.
    private func wakeCard(for profile: ConsoleProfile) -> some View {
        let state = wake.state(for: profile.id)

        return VStack(alignment: .leading, spacing: 12) {
            Text("STANDBY")
                .font(Typography.micro)
                .tracking(1.5)
                .foregroundStyle(Palette.textSecondary)

            Text("A console in standby is woken with the registration it issued when it was paired. It is sent to this console only.")
                .font(Typography.body)
                .foregroundStyle(Palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            Button {
                Task { await wakeConsole(profile) }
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
            .disabled(!wake.canWake(profile) || state.isWaking)

            if let note = wakeNote(for: profile) {
                Text(note.text)
                    .font(.system(size: 12))
                    .foregroundStyle(note.tint)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 18, cornerRadius: 24)
    }

    private func wakeConsole(_ profile: ConsoleProfile) async {
        let state = await wake.wake(profile)
        if case .answered(let latency) = state {
            probeState = .reachable(latency)
        }
    }

    private func wakeNote(for profile: ConsoleProfile) -> (text: String, tint: Color)? {
        guard wake.isAvailable else {
            return ("This build has no engine linked, so no wake packet can be sent.", Palette.textTertiary)
        }

        guard wake.hasRegistration(for: profile) else {
            return ("Pair this console first: waking it needs the registration key it issued.", Palette.textTertiary)
        }

        switch wake.state(for: profile.id) {
        case .idle, .waking:
            return nil
        case .answered(let latency):
            return ("Answered in \(Int((latency * 1000).rounded())) ms.", Palette.accent)
        case .noAnswer(let reason), .failed(let reason):
            return (reason, Palette.warning)
        }
    }

    /// What this console has played, worked out from the same session records the
    /// history holds. It opens the console's own history, never another one's.
    private func playedHereCard(for profile: ConsoleProfile) -> some View {
        let history = ConsoleHistory.make(
            records: sessionStore.records,
            consoleID: profile.id,
            consoleName: profile.name,
            consoleModel: profile.model
        )

        return NavigationLink {
            ConsoleHistoryView(profileID: profile.id)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "clock.arrow.circlepath")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Palette.accent)
                    .frame(width: 24)

                VStack(alignment: .leading, spacing: 2) {
                    Text("Played here")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Palette.textPrimary)

                    Text(playedHereLine(history))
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

    private func playedHereLine(_ history: ConsoleHistory) -> String {
        guard !history.isEmpty else { return "No session recorded yet" }
        let sessions = history.sessionCount == 1 ? "1 session" : "\(history.sessionCount) sessions"
        return "\(sessions) · \(history.totalLabel)"
    }

    private func actions(for profile: ConsoleProfile) -> some View {
        VStack(spacing: 10) {
            Button {
                showingPairing = true
            } label: {
                HStack(spacing: 9) {
                    Image(systemName: "lock.shield")
                        .font(.system(size: 16, weight: .semibold))
                    Text(pairingState.isPaired ? "Pairing details" : "Pair this console")
                }
            }
            .buttonStyle(PrimaryActionButtonStyle())

            if pairingState != .unpaired {
                Button {
                    showingForgetPairing = true
                } label: {
                    Text("Forget console")
                }
                .buttonStyle(SecondaryActionButtonStyle(tint: Palette.danger))
            }

            Button {
                draftName = profile.name
                showingRename = true
            } label: {
                Text("Rename console")
            }
            .buttonStyle(SecondaryActionButtonStyle())
            .disabled(probeState == .checking)

            Button {
                showingRemove = true
            } label: {
                Text("Remove console")
            }
            .buttonStyle(SecondaryActionButtonStyle(tint: Palette.danger))
        }
    }

    private var footnote: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Checking a connection never pairs the console.")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Palette.textSecondary)
            Text("A check only confirms that the console answers on its Remote Play port. Pairing is the registration handshake, and only a paired console can be woken from standby.")
                .font(.system(size: 12))
                .foregroundStyle(Palette.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 4)
    }

    private var pairingState: ConsolePairingState {
        pairing.state(for: profileID)
    }

    private var pairingText: String {
        switch pairingState {
        case .unpaired:
            return "Not paired"
        case .paired(let expiresAt):
            guard let expiresAt else { return "Paired" }
            return "Paired · expires \(Self.dateFormatter.string(from: expiresAt))"
        case .expired:
            return "Expired — pair again"
        case .unreadable(let message):
            return message
        }
    }

    private var probeText: String {
        switch probeState {
        case .idle:
            return "Not checked in this session"
        case .checking:
            return "Checking the console…"
        case .reachable(let latency):
            return "Answered in \(Int((latency * 1000).rounded())) ms"
        case .unreachable(let reason):
            return reason
        }
    }

    private var probeTint: Color {
        switch probeState {
        case .reachable: return Palette.accent
        case .unreachable: return Palette.warning
        case .idle, .checking: return Palette.textTertiary
        }
    }

    private func check(_ profile: ConsoleProfile) async {
        probeState = .checking
        // The check is timed from the moment it starts until the console has
        // answered, by the same clock the probe runs on.
        let started = Date()
        let result = await AppServices.live.probe.probe(
            host: profile.host,
            port: profile.remotePlayPort,
            timeout: 4
        )
        if result.isReachable, let latency = result.latency {
            probeState = .reachable(latency)
        } else {
            probeState = .unreachable(result.failureReason ?? "The console did not answer.")
        }

        // What the console reports about itself comes from the console, so it is
        // only asked when it answered; a silent console keeps what it last said.
        let status = result.isReachable
            ? await AppServices.live.statusReader.status(for: profile, timeout: 4)
            : nil
        reported = reported.updated(with: status, answered: result.isReachable)

        // The check is kept in the log, with the route it went by and how long it
        // took to get its answer.
        AppServices.live.connectionLog.record(
            ConnectionLogEntry.make(
                consoleName: profile.name,
                route: inspector.route(to: profile.host),
                result: result,
                duration: Date().timeIntervalSince(started)
            )
        )
    }

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter
    }()
}

#Preview {
    NavigationStack {
        ConsoleDetailView(profileID: UUID())
    }
    .environmentObject(AppServices.live.consoles)
    .environmentObject(AppServices.live.sessions)
    .environmentObject(AppServices.live.pairing)
    .environmentObject(AppServices.live.wake)
    .preferredColorScheme(.dark)
}
