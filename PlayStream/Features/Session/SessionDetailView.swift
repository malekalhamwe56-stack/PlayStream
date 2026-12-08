//
//  SessionDetailView.swift
//  PlayStream
//

import SwiftUI

/// One past session: what was played, when, how it was streamed and how the
/// link behaved, with a way to start another one.
struct SessionDetailView: View {
    let recordID: UUID

    @EnvironmentObject private var sessionStore: SessionStore
    @EnvironmentObject private var consoleStore: ConsoleStore
    @EnvironmentObject private var noteStore: SessionNoteStore
    @Environment(\.dismiss) private var dismiss

    @State private var playerConsole: ConsoleProfile?
    @State private var showingRemove = false
    @State private var noteDraft = ""
    @State private var isEditingNote = false

    /// The record this screen shows, read from the history as it is now.
    private var record: SessionRecord? {
        sessionStore.records.first(where: { $0.id == recordID })
    }

    var body: some View {
        ZStack {
            AppBackground()

            if let record {
                content(for: record)
            } else {
                EmptyStateCard(
                    icon: "clock.badge.questionmark",
                    title: "This session is no longer here",
                    message: "It was removed from this iPhone. The rest of the history is still there."
                )
                .padding(20)
            }
        }
        .navigationTitle("Session")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    if let record {
                        ShareLink(item: SessionSummaryText.make(for: record)) {
                            Label("Share as text", systemImage: "square.and.arrow.up")
                        }
                    }

                    Button("Remove this session", role: .destructive) {
                        showingRemove = true
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Palette.textSecondary)
                }
                .accessibilityLabel("More")
            }
        }
        .confirmationDialog(
            "Remove this session?",
            isPresented: $showingRemove,
            titleVisibility: .visible
        ) {
            Button("Remove session", role: .destructive) {
                sessionStore.remove(id: recordID)
                noteStore.remove(for: recordID)
                dismiss()
            }
            Button("Keep it", role: .cancel) {}
        } message: {
            Text("The record of this session is deleted from this iPhone. Nothing changes on the console.")
        }
        .fullScreenCover(item: $playerConsole) { console in
            PlayerView(console: console)
        }
    }

    private func content(for record: SessionRecord) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                summaryCard(for: record)
                noteCard(for: record)
                streamCard(for: record)
                connectButton(for: record)
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 28)
        }
        .scrollIndicators(.hidden)
    }

    // MARK: - Summary

    private func summaryCard(for record: SessionRecord) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center, spacing: 16) {
                artwork(for: record)

                VStack(alignment: .leading, spacing: 6) {
                    Text(record.title)
                        .font(.system(size: 22, weight: .semibold))
                        .tracking(-0.4)
                        .foregroundStyle(Palette.textPrimary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(record.consoleSubtitle)
                        .font(.system(size: 14))
                        .foregroundStyle(Palette.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)

                    HStack(spacing: 8) {
                        Image(systemName: "play.fill")
                            .font(.system(size: 12, weight: .bold))
                        Text(record.durationLabel)
                            .font(.system(size: 16, weight: .semibold))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 9)
                    .background(
                        Capsule(style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [Palette.accentBright, Palette.accentDeep],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                    )
                    .padding(.top, 2)
                }

                Spacer(minLength: 0)
            }

            DividerLine()

            HStack(alignment: .top, spacing: 0) {
                figure(
                    icon: "calendar",
                    value: record.whenDetailLabel,
                    caption: "When"
                )
                figureDivider
                figure(
                    icon: "clock",
                    value: record.durationLabel,
                    caption: "Length"
                )
                figureDivider
                figure(
                    icon: "cellularbars",
                    value: record.roundTripLabel,
                    caption: "Average round trip"
                )
                figureDivider
                figure(
                    icon: "rectangle.stack",
                    value: record.droppedFramesLabel,
                    caption: "Dropped frames"
                )
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 18, cornerRadius: 24)
    }

    /// No game artwork is stored with a session, so the tile is drawn from the
    /// app's own design rather than showing a picture it does not have.
    private func artwork(for record: SessionRecord) -> some View {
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
                .font(.system(size: 24, weight: .regular))
                .foregroundStyle(Palette.accent.opacity(0.9))
        }
        .frame(width: 82, height: 82)
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Palette.border, lineWidth: 1)
        )
        .accessibilityHidden(true)
    }

    private func figure(icon: String, value: String, caption: String) -> some View {
        VStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 17, weight: .regular))
                .foregroundStyle(Palette.textSecondary)
                .frame(height: 22)

            Text(value)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Palette.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)

            Text(caption)
                .font(.system(size: 11))
                .foregroundStyle(Palette.textSecondary)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private var figureDivider: some View {
        Rectangle()
            .fill(Palette.border)
            .frame(width: 1, height: 44)
    }

    // MARK: - Note

    /// The player's own words about this session. A note is not something the app
    /// measured, so it lives here rather than in the record and stays out of the
    /// text the Share action gives.
    private func noteCard(for record: SessionRecord) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(SessionNote.title)
                .font(Typography.micro)
                .tracking(1.5)
                .foregroundStyle(Palette.textSecondary)

            if isEditingNote {
                noteEditor

                HStack(spacing: 10) {
                    Button {
                        noteStore.set(noteDraft, for: record.id)
                        noteDraft = ""
                        isEditingNote = false
                    } label: {
                        Text("Save note")
                    }
                    .buttonStyle(PrimaryActionButtonStyle())

                    Button {
                        noteDraft = ""
                        isEditingNote = false
                    } label: {
                        Text("Cancel")
                    }
                    .buttonStyle(SecondaryActionButtonStyle())
                }
            } else if let note = noteStore.note(for: record.id) {
                Text(note)
                    .font(Typography.body)
                    .foregroundStyle(Palette.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 10) {
                    Button {
                        noteDraft = note
                        isEditingNote = true
                    } label: {
                        Text("Edit note")
                    }
                    .buttonStyle(SecondaryActionButtonStyle())

                    Button {
                        noteStore.remove(for: record.id)
                    } label: {
                        Text("Remove note")
                    }
                    .buttonStyle(SecondaryActionButtonStyle(tint: Palette.danger))
                }
            } else {
                Button {
                    noteDraft = ""
                    isEditingNote = true
                } label: {
                    HStack(spacing: 9) {
                        Image(systemName: "square.and.pencil")
                            .font(.system(size: 15, weight: .semibold))
                        Text(SessionNote.addTitle)
                    }
                }
                .buttonStyle(SecondaryActionButtonStyle())
            }

            Text(SessionNote.explanation)
                .font(.system(size: 12))
                .foregroundStyle(Palette.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 18, cornerRadius: 24)
    }

    private var noteEditor: some View {
        TextField(SessionNote.placeholder, text: $noteDraft, axis: .vertical)
            .font(.system(size: 15))
            .foregroundStyle(Palette.textPrimary)
            .lineLimit(3...6)
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Palette.well)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Palette.border, lineWidth: 1)
            )
    }

    // MARK: - Stream

    private func streamCard(for record: SessionRecord) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Stream")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Palette.textPrimary)

            streamRow(icon: "display", label: "Resolution", value: record.resolutionLabelOrMissing)
            DividerLine()
            streamRow(icon: "speedometer", label: "Frame rate", value: record.frameRateLabel)
            DividerLine()
            streamRow(icon: "wifi", label: "Route", value: record.routeLabel)
            DividerLine()
            streamRow(icon: "doc", label: "Codec", value: record.codecLabelOrMissing)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 18, cornerRadius: 24)
    }

    private func streamRow(icon: String, label: String, value: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .regular))
                .foregroundStyle(Palette.textSecondary)
                .frame(width: 24)

            Text(label)
                .font(.system(size: 15))
                .foregroundStyle(Palette.textSecondary)

            Spacer(minLength: 12)

            Text(value)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Palette.textPrimary)
                .multilineTextAlignment(.trailing)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: - Connect again

    @ViewBuilder
    private func connectButton(for record: SessionRecord) -> some View {
        let console = savedConsole(for: record)

        VStack(spacing: 10) {
            Button {
                guard let console else { return }
                playerConsole = console
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "play.fill")
                        .font(.system(size: 15, weight: .bold))
                    Text("Connect again")
                }
            }
            .buttonStyle(PrimaryActionButtonStyle(isEnabled: console != nil))
            .disabled(console == nil)

            Text(
                console.map { "Opens the player for \($0.name)." }
                    ?? "\(record.consoleName) is no longer saved on this iPhone, so there is nothing to open. Add it again from the console list."
            )
            .font(.system(size: 12))
            .foregroundStyle(Palette.textTertiary)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 4)
    }

    /// The console this session ran on, found by its profile id and, for a
    /// record written before ids were kept, by the name and model it stored.
    private func savedConsole(for record: SessionRecord) -> ConsoleProfile? {
        if let consoleID = record.consoleID, let match = consoleStore.profile(withID: consoleID) {
            return match
        }
        return consoleStore.profiles.first {
            $0.name == record.consoleName && (record.consoleModel == nil || $0.model == record.consoleModel)
        }
    }
}

#Preview {
    NavigationStack {
        SessionDetailView(recordID: UUID())
    }
    .environmentObject(AppServices.live.sessions)
    .environmentObject(AppServices.live.consoles)
    .environmentObject(AppServices.live.sessionNotes)
    .preferredColorScheme(.dark)
}
