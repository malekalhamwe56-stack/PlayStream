//
//  ConsoleHistoryView.swift
//  PlayStream
//

import SwiftUI

/// Everything one console has played, read from the same session records the
/// history holds. Another console's sessions are never listed here.
struct ConsoleHistoryView: View {
    let profileID: UUID

    @EnvironmentObject private var consoleStore: ConsoleStore
    @EnvironmentObject private var sessionStore: SessionStore
    @Environment(\.dismiss) private var dismiss

    private var profile: ConsoleProfile? {
        consoleStore.profile(withID: profileID)
    }

    private var history: ConsoleHistory {
        guard let profile else { return ConsoleHistory(sessions: []) }
        return ConsoleHistory.make(
            records: sessionStore.records,
            consoleID: profile.id,
            consoleName: profile.name,
            consoleModel: profile.model
        )
    }

    var body: some View {
        ZStack {
            AppBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header
                    totalsCard
                    sessionsSection
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden(true)
        .navigationDestination(for: SessionRecord.self) { record in
            SessionDetailView(recordID: record.id)
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .top, spacing: 14) {
            GlassCircleButton(
                systemImage: "chevron.left",
                accessibilityLabel: "Back"
            ) {
                dismiss()
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(profile?.name ?? "Console")
                    .font(.system(size: 28, weight: .bold))
                    .tracking(-0.8)
                    .foregroundStyle(Palette.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)

                Text(subtitle)
                    .font(.system(size: 15))
                    .foregroundStyle(Palette.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .padding(.top, 8)

            Spacer(minLength: 0)

            Menu {
                ShareLink(item: shareText) {
                    Label("Share as text", systemImage: "square.and.arrow.up")
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Palette.textSecondary)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(Palette.card))
                    .overlay(Circle().strokeBorder(Palette.border, lineWidth: 1))
            }
            .accessibilityLabel("More")
        }
        .padding(.top, 2)
    }

    /// This console's history as the text its Share action hands out, read from
    /// the same records the screen lists.
    private var shareText: String {
        ConsoleHistoryText.make(
            consoleName: profile?.name ?? "Console",
            history: history
        )
    }

    /// "PlayStation 5 · 192.168.1.42", the model and the address the console
    /// answers on.
    private var subtitle: String {
        guard let profile else { return "Console" }
        return "\(profile.model.displayName) · \(profile.host)"
    }

    // MARK: - Totals

    private var totalsCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("ON THIS CONSOLE")
                .font(Typography.micro)
                .tracking(1.5)
                .foregroundStyle(Palette.textSecondary)

            Text(history.isEmpty ? "Nothing played" : history.totalLabel)
                .font(.system(size: 40, weight: .bold))
                .tracking(-1.2)
                .foregroundStyle(history.isEmpty ? Palette.textPrimary : Palette.accent)
                .shadow(
                    color: history.isEmpty ? .clear : Palette.accent.opacity(0.35),
                    radius: 14,
                    y: 2
                )
                .lineLimit(1)
                .minimumScaleFactor(0.5)

            DividerLine()

            HStack(alignment: .top, spacing: 0) {
                figure(value: "\(history.sessionCount)", caption: "sessions", valueAbove: true)
                figureDivider
                figure(value: history.lastPlayedLabel(), caption: "Last played")
                figureDivider
                figure(value: history.longestLabel, caption: "Longest")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 20, cornerRadius: 24)
    }

    /// The count reads above its caption, the two dates below theirs, the way the
    /// row is drawn on this screen.
    private func figure(value: String, caption: String, valueAbove: Bool = false) -> some View {
        VStack(spacing: 4) {
            if valueAbove {
                Text(value)
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(Palette.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(caption)
                    .font(.system(size: 13))
                    .foregroundStyle(Palette.textSecondary)
            } else {
                Text(caption)
                    .font(.system(size: 13))
                    .foregroundStyle(Palette.textSecondary)
                Text(value)
                    .font(.system(size: 19, weight: .bold))
                    .foregroundStyle(Palette.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private var figureDivider: some View {
        Rectangle()
            .fill(Palette.border)
            .frame(width: 1, height: 42)
    }

    // MARK: - Sessions

    private var sessionsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Sessions")
                .font(.system(size: 24, weight: .bold))
                .tracking(-0.6)
                .foregroundStyle(Palette.textPrimary)

            if history.isEmpty {
                EmptyStateCard(
                    icon: "clock.badge.questionmark",
                    title: "Nothing played here yet",
                    message: "No session has been recorded for this console on this iPhone. A session is written only when a stream has actually been played."
                )
            } else {
                ForEach(history.sessions) { record in
                    NavigationLink(value: record) {
                        SessionRow(record: record)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

#Preview {
    NavigationStack {
        ConsoleHistoryView(profileID: UUID())
    }
    .environmentObject(AppServices.live.consoles)
    .environmentObject(AppServices.live.sessions)
    .preferredColorScheme(.dark)
}
