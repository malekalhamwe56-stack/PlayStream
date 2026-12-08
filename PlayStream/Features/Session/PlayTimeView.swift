//
//  PlayTimeView.swift
//  PlayStream
//

import SwiftUI

/// How much has been played, worked out only from the sessions on this iPhone.
struct PlayTimeView: View {
    @EnvironmentObject private var sessionStore: SessionStore
    @EnvironmentObject private var goalStore: PlayTimeGoalStore
    @Environment(\.dismiss) private var dismiss

    @State private var period: PlayTimePeriod = .month
    @State private var goalDraftHours: Double = 3
    @State private var isEditingGoal = false

    private var summary: PlayTimeSummary {
        PlayTimeSummary.make(records: sessionStore.records, period: period)
    }

    /// Nil for all time, and for a period whose earlier one held nothing.
    private var comparison: PlayTimeComparison? {
        PlayTimeComparison.make(records: sessionStore.records, period: period)
    }

    /// Nil until a goal is set, so the screen offers one instead of filling a bar
    /// against nothing.
    private var goalProgress: PlayTimeGoalProgress? {
        guard goalStore.hasGoal else { return nil }
        return PlayTimeGoalProgress.make(
            records: sessionStore.records,
            targetHours: goalStore.hours
        )
    }

    /// The numbers as plain text, for the menu's share action.
    private var shareText: String {
        var lines = ["PlayStream play time — \(period.caption.lowercased())"]
        lines.append(summary.isEmpty ? "Nothing played" : "\(summary.totalLabel) · \(summary.summaryLine)")
        for total in summary.consoles {
            lines.append("\(total.consoleName): \(PlayTimeSummary.durationLabel(total.duration))")
        }
        return lines.joined(separator: "\n")
    }

    var body: some View {
        ZStack {
            AppBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header
                    periodPicker
                    totalsCard
                    goalCard
                    if !summary.isEmpty {
                        consolesCard
                    }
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
        HStack(alignment: .center, spacing: 14) {
            GlassCircleButton(
                systemImage: "chevron.left",
                accessibilityLabel: "Back"
            ) {
                dismiss()
            }

            Text("Play time")
                .font(.system(size: 22, weight: .bold))
                .tracking(-0.4)
                .foregroundStyle(Palette.textPrimary)

            Spacer(minLength: 8)

            Menu {
                ShareLink(item: shareText) {
                    Label("Share this summary", systemImage: "square.and.arrow.up")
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
        .padding(.top, 4)
    }

    // MARK: - Period

    private var periodPicker: some View {
        HStack(spacing: 4) {
            ForEach(PlayTimePeriod.allCases) { option in
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        period = option
                    }
                } label: {
                    Text(option.title)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(period == option ? Palette.background : Palette.textSecondary)
                        .frame(maxWidth: .infinity, minHeight: 42)
                        .background(
                            Capsule(style: .continuous)
                                .fill(period == option ? Palette.accent : Color.clear)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(option.title) play time")
            }
        }
        .padding(4)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Palette.card)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(Palette.border, lineWidth: 1)
        )
    }

    // MARK: - Totals

    private var totalsCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(summary.period.caption)
                .font(Typography.micro)
                .tracking(1.5)
                .foregroundStyle(Palette.textSecondary)

            if summary.isEmpty {
                Text("Nothing played")
                    .font(.system(size: 24, weight: .bold))
                    .tracking(-0.5)
                    .foregroundStyle(Palette.textPrimary)

                Text(summary.summaryLine)
                    .font(.system(size: 13))
                    .foregroundStyle(Palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text(summary.totalLabel)
                    .font(.system(size: 34, weight: .bold))
                    .tracking(-1.1)
                    .foregroundStyle(Palette.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)

                Text(summary.summaryLine)
                    .font(.system(size: 13))
                    .foregroundStyle(Palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let comparison {
                comparisonLine(comparison)
                    .padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 20, cornerRadius: 24)
    }

    /// This period set against the one before it, worked out from the same
    /// session records.
    private func comparisonLine(_ comparison: PlayTimeComparison) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: comparison.trend.symbolName)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(
                    comparison.trend == .more ? Palette.accent : Palette.textTertiary
                )

            Text(comparison.line)
                .font(.system(size: 13))
                .foregroundStyle(Palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: - Weekly goal

    /// The goal the player set for a week, and how much of it this week has
    /// filled. It is worked out from this week's sessions only.
    private var goalCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 8) {
                Text("WEEKLY GOAL")
                    .font(Typography.micro)
                    .tracking(1.5)
                    .foregroundStyle(Palette.textSecondary)

                Spacer(minLength: 8)

                if goalStore.hasGoal, !isEditingGoal {
                    Button {
                        goalDraftHours = goalStore.hours
                        withAnimation(.easeInOut(duration: 0.2)) {
                            isEditingGoal = true
                        }
                    } label: {
                        Text("Change")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Palette.accent)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Change the weekly goal")
                }
            }

            if isEditingGoal {
                goalEditor
            } else if let progress = goalProgress {
                Text(progress.progressLine)
                    .font(.system(size: 22, weight: .bold))
                    .tracking(-0.5)
                    .foregroundStyle(Palette.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)

                goalBar(progress.fraction)

                Text(progress.summaryLine)
                    .font(.system(size: 13))
                    .foregroundStyle(
                        progress.isReached ? Palette.accent : Palette.textSecondary
                    )
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("No weekly goal yet")
                    .font(.system(size: 22, weight: .bold))
                    .tracking(-0.5)
                    .foregroundStyle(Palette.textPrimary)

                Text("Choose how long you want to play each week, and this bar fills as the week goes by. It counts only the sessions on this iPhone.")
                    .font(.system(size: 13))
                    .foregroundStyle(Palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                Button {
                    goalDraftHours = 3
                    withAnimation(.easeInOut(duration: 0.2)) {
                        isEditingGoal = true
                    }
                } label: {
                    Text("Set a goal")
                }
                .buttonStyle(SecondaryActionButtonStyle())
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 18, cornerRadius: 24)
    }

    private var goalEditor: some View {
        VStack(alignment: .leading, spacing: 14) {
            Stepper(
                value: Binding(
                    get: { goalDraftHours },
                    set: { goalDraftHours = $0 }
                ),
                in: PlayTimeGoalStore.minimumHours...PlayTimeGoalStore.maximumHours,
                step: 1
            ) {
                Text("\(PlayTimeGoalProgress.hoursLabel(goalDraftHours)) a week")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(Palette.textPrimary)
            }
            .tint(Palette.accent)

            Text("A week is the one this iPhone's calendar uses, so the bar starts again on its first day.")
                .font(.system(size: 12))
                .foregroundStyle(Palette.textTertiary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 10) {
                Button {
                    goalStore.set(hours: goalDraftHours)
                    withAnimation(.easeInOut(duration: 0.2)) {
                        isEditingGoal = false
                    }
                } label: {
                    Text("Save goal")
                }
                .buttonStyle(PrimaryActionButtonStyle())

                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        isEditingGoal = false
                    }
                } label: {
                    Text("Cancel")
                }
                .buttonStyle(SecondaryActionButtonStyle())
            }
        }
    }

    /// The bar stays empty while nothing has been played this week, so it never
    /// looks finished on an empty week.
    private func goalBar(_ fraction: Double) -> some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule(style: .continuous)
                    .fill(Palette.well)
                Capsule(style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Palette.accentBright, Palette.accent],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: proxy.size.width * min(max(fraction, 0), 1))
            }
        }
        .frame(height: 8)
        .accessibilityHidden(true)
    }

    // MARK: - By console

    private var consolesCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("BY CONSOLE")
                .font(Typography.micro)
                .tracking(1.5)
                .foregroundStyle(Palette.textSecondary)

            ForEach(summary.consoles) { total in
                consoleRow(total)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 18, cornerRadius: 24)
    }

    private func consoleRow(_ total: PlayTimeSummary.ConsoleTotal) -> some View {
        HStack(alignment: .top, spacing: 14) {
            artwork

            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(total.consoleName)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Palette.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)

                    Spacer(minLength: 6)

                    Text(PlayTimeSummary.durationLabel(total.duration))
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Palette.textPrimary)
                        .lineLimit(1)
                }

                Text(total.model?.displayName ?? "Console")
                    .font(.system(size: 13))
                    .foregroundStyle(Palette.textSecondary)
                    .lineLimit(1)

                bar(fraction: summary.fraction(for: total))
                    .padding(.top, 2)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            "\(total.consoleName), \(PlayTimeSummary.durationLabel(total.duration)), \(total.sessionCount) sessions"
        )
    }

    /// The bar the console's time fills, measured against the console played
    /// most in this period.
    private func bar(fraction: Double) -> some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule(style: .continuous)
                    .fill(Palette.well)
                Capsule(style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Palette.accentBright, Palette.accent],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: max(proxy.size.width * fraction, 4))
            }
        }
        .frame(height: 6)
        .accessibilityHidden(true)
    }

    /// No console artwork is stored, so the tile is drawn in the app's own style
    /// rather than as a product photograph.
    private var artwork: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Palette.cardElevated, Palette.well],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            Image(systemName: "gamecontroller.fill")
                .font(.system(size: 18, weight: .regular))
                .foregroundStyle(Palette.accent.opacity(0.9))
        }
        .frame(width: 56, height: 56)
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Palette.border, lineWidth: 1)
        )
        .accessibilityHidden(true)
    }
}

#Preview {
    NavigationStack {
        PlayTimeView()
    }
    .environmentObject(AppServices.live.sessions)
    .environmentObject(AppServices.live.playTimeGoal)
    .preferredColorScheme(.dark)
}
