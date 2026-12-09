//
//  ConnectionLogView.swift
//  PlayStream
//

import SwiftUI

/// The checks this iPhone has run, newest first. Every row is a check that ran:
/// what it measured, how the console was reached and what the result was.
struct ConnectionLogView: View {
    @EnvironmentObject private var log: ConnectionLogStore
    @Environment(\.dismiss) private var dismiss

    /// The console the list is narrowed to, or nothing for every console. It
    /// lasts while the screen is open and never changes a kept check.
    @State private var consoleFilter: String?

    /// The consoles the log holds, with All first. A console with no check in the
    /// log is not offered.
    private var consoleOptions: [SessionConsoleOption] {
        ConnectionLogFilter.options(for: log.entries)
    }

    private var filterSelection: String? {
        ConnectionLogFilter.resolved(consoleFilter, options: consoleOptions)
    }

    /// What the list shows: the kept checks, newest first, narrowed to one
    /// console.
    private var visibleEntries: [ConnectionLogEntry] {
        ConnectionLogFilter.apply(filterSelection, to: log.entries)
    }

    var body: some View {
        ZStack {
            AppBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header
                    totalsCard
                    if consoleOptions.count > 1 {
                        consoleChips
                    }
                    checksSection
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden(true)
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
                Text("Connection log")
                    .font(.system(size: 30, weight: .bold))
                    .tracking(-0.9)
                    .foregroundStyle(Palette.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)

                Text(log.countLabel)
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

    /// The kept checks as the text the Share action hands out, newest first.
    private var shareText: String {
        ConnectionLogText.make(entries: log.entries)
    }

    // MARK: - Totals

    private var totalsCard: some View {
        HStack(alignment: .top, spacing: 0) {
            figure(
                caption: "BEST",
                value: log.bestRoundTrip.map { "\(Int(($0 * 1000).rounded())) ms" } ?? "—"
            )
            figureDivider
            figure(caption: "LAST CHECK", value: lastCheckValue, lines: 2)
            figureDivider
            figure(caption: "FAILED", value: "\(log.failedCount)")
        }
        .cardSurface(padding: 20, cornerRadius: 24)
    }

    private var lastCheckValue: String {
        guard let entry = log.lastCheck else { return "—" }
        return "\(entry.whenLabel())\n\(entry.roundTripLabel)"
    }

    private func figure(caption: String, value: String, lines: Int = 1) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(caption)
                .font(.system(size: 12, weight: .semibold))
                .tracking(1.2)
                .foregroundStyle(Palette.textSecondary)
                .lineLimit(1)

            Text(value)
                .font(.system(size: 21, weight: .bold))
                .tracking(-0.4)
                .foregroundStyle(Palette.textPrimary)
                .lineLimit(lines)
                .minimumScaleFactor(0.6)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .accessibilityElement(children: .combine)
    }

    private var figureDivider: some View {
        Rectangle()
            .fill(Palette.border)
            .frame(width: 1, height: 62)
    }

    // MARK: - Filter

    /// The consoles the log holds, with All first, so the list can be narrowed to
    /// one console. The log behind it keeps every check.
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

    // MARK: - Checks

    private var checksSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("CHECKS")
                .font(Typography.micro)
                .tracking(1.5)
                .foregroundStyle(Palette.textSecondary)

            if log.entries.isEmpty {
                EmptyStateCard(
                    icon: "clipboard",
                    title: "Nothing checked yet",
                    message: "A check runs from the dashboard and from Console Details. Each one is kept here with what it measured."
                )
            } else {
                ForEach(visibleEntries) { entry in
                    row(entry)
                        .contextMenu {
                            Button("Clear this check", role: .destructive) {
                                log.clear(id: entry.id)
                            }
                        }
                }
            }
        }
    }

    private func row(_ entry: ConnectionLogEntry) -> some View {
        HStack(alignment: .top, spacing: 14) {
            artwork

            VStack(alignment: .leading, spacing: 4) {
                Text(entry.consoleName)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Palette.textPrimary)
                    .lineLimit(1)

                Text(entry.detailLine())
                    .font(.system(size: 13))
                    .foregroundStyle(Palette.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)

                if let failure = entry.failure {
                    Text(failure)
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.textTertiary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Spacer(minLength: 8)

            verdictChip(entry.verdict)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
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

    /// No console photograph is stored, so the tile is drawn in the app's own
    /// style rather than as a picture it does not have.
    private var artwork: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Palette.cardElevated, Palette.well],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            ConsoleSilhouette()
                .frame(width: 26, height: 32)
        }
        .frame(width: 56, height: 56)
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Palette.border, lineWidth: 1)
        )
        .accessibilityHidden(true)
    }

    private func verdictChip(_ verdict: ConnectionLogEntry.Verdict) -> some View {
        let tint = verdict == .playable ? Palette.accent : Palette.warning

        return Text(verdict.title)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(tint)
            .lineLimit(1)
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(Capsule(style: .continuous).fill(tint.opacity(0.16)))
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(tint.opacity(0.45), lineWidth: 1)
            )
            .padding(.top, 2)
    }
}

#Preview {
    NavigationStack {
        ConnectionLogView()
    }
    .environmentObject(AppServices.live.connectionLog)
    .preferredColorScheme(.dark)
}
