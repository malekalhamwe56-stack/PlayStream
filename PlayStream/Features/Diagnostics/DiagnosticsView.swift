//
//  DiagnosticsView.swift
//  PlayStream
//

import SwiftUI

/// Shows how good the link to the console is, and why.
///
/// The figures come from round trips this iPhone measured a moment ago; the
/// sparkline draws those same measurements. The Wi-Fi band and signal are named as
/// unavailable to apps rather than filled in with a guess.
struct DiagnosticsView: View {
    @Environment(\.dismiss) private var dismiss

    @StateObject private var model: DiagnosticsViewModel

    init(console: ConsoleProfile?) {
        _model = StateObject(wrappedValue: DiagnosticsViewModel(console: console))
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()

                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        verdictCard
                        sparklineCard
                        networkCard
                        checksCard
                        exportCard
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    .padding(.bottom, 28)
                }
                .scrollIndicators(.hidden)
            }
            .navigationTitle("Diagnostics")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                        .foregroundStyle(Palette.textSecondary)
                }
            }
            .task {
                model.start()
            }
            .onDisappear {
                model.stop()
            }
        }
    }

    // MARK: - Verdict

    private var verdictCard: some View {
        HStack(alignment: .center, spacing: 18) {
            ZStack {
                Circle()
                    .stroke(Palette.border, lineWidth: 6)
                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(
                        verdictTint,
                        style: StrokeStyle(lineWidth: 6, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .animation(.easeOut(duration: 0.4), value: progress)
                Image(systemName: "cellularbars")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(verdictTint)
            }
            .frame(width: 82, height: 82)

            VStack(alignment: .leading, spacing: 5) {
                Text(model.verdict.title)
                    .font(.system(size: 24, weight: .bold))
                    .tracking(-0.5)
                    .foregroundStyle(Palette.textPrimary)

                Text(subtitle)
                    .font(.system(size: 13))
                    .foregroundStyle(Palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                if let cause = model.verdict.likelyCause {
                    Text(cause)
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let action = model.verdict.whatToDo {
                    Text(action)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Palette.accent)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 18, cornerRadius: 24)
    }

    private var subtitle: String {
        guard model.hasMeasurements else {
            return model.console == nil
                ? "No console is saved yet"
                : "Measuring the console…"
        }
        return "\(model.route.title) · \(model.connection.title)"
    }

    private var progress: Double {
        switch model.verdict.grade {
        case .excellent: return 1
        case .playable: return 0.66
        case .poor: return 0.33
        case .unknown: return 0
        }
    }

    private var verdictTint: Color {
        switch model.verdict.grade {
        case .excellent: return Palette.accent
        case .playable: return Palette.warning
        case .poor: return Palette.danger
        case .unknown: return Palette.textTertiary
        }
    }

    // MARK: - Figures

    private var sparklineCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("LAST 60 SECONDS")
                .font(Typography.micro)
                .tracking(1.5)
                .foregroundStyle(Palette.textSecondary)

            if model.hasMeasurements {
                Sparkline(values: model.series)
                    .frame(height: 74)

                HStack(spacing: 12) {
                    stat("round trip", DiagnosticsReport.milliseconds(model.latest))
                    stat("average", DiagnosticsReport.milliseconds(model.average))
                    stat("jitter", DiagnosticsReport.milliseconds(model.jitter))
                    stat("packet loss", "not measured")
                }
            } else {
                Text(
                    model.console == nil
                        ? "Nothing has been measured, because no console is saved yet."
                        : "No round trip has been measured yet. The screen measures the console every couple of seconds while it is open."
                )
                .font(Typography.body)
                .foregroundStyle(Palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            }

            Text("Packet loss is reported by the streaming transport, which this build does not link, so it is not measured here.")
                .font(.system(size: 12))
                .foregroundStyle(Palette.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 18, cornerRadius: 24)
    }

    private func stat(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(value)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Palette.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(Palette.textSecondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var networkCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("NETWORK")
                .font(Typography.micro)
                .tracking(1.5)
                .foregroundStyle(Palette.textSecondary)

            InfoRow(label: "Route", value: model.route.title)
            DividerLine()
            InfoRow(label: "Connection", value: model.connection.title)
            DividerLine()
            InfoRow(
                label: "Wi-Fi band",
                value: "Not available on iOS",
                valueTint: Palette.textSecondary
            )
            DividerLine()
            InfoRow(
                label: "Signal strength",
                value: "Not available on iOS",
                valueTint: Palette.textSecondary
            )

            Text("iOS does not give apps the Wi-Fi band or the signal strength, so PlayStream reports neither rather than showing an estimate.")
                .font(.system(size: 12))
                .foregroundStyle(Palette.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 18, cornerRadius: 24)
    }

    // MARK: - Full test

    private var checksCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("FULL TEST")
                .font(Typography.micro)
                .tracking(1.5)
                .foregroundStyle(Palette.textSecondary)

            if model.checks.isEmpty {
                Text("Run the test to check local network access, the console, its streaming port and the throughput this link allows.")
                    .font(Typography.body)
                    .foregroundStyle(Palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ForEach(model.checks) { check in
                    checkRow(check)
                }
            }

            Button {
                Task { await model.runFullTest() }
            } label: {
                if model.isRunningTests {
                    HStack(spacing: 10) {
                        ProgressView()
                            .tint(Palette.textPrimary)
                        Text("Running the test")
                    }
                } else {
                    Text("Run full test")
                }
            }
            .buttonStyle(SecondaryActionButtonStyle())
            .disabled(model.isRunningTests)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 18, cornerRadius: 24)
    }

    private func checkRow(_ check: DiagnosticsCheck) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: checkSymbol(check.status))
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(checkTint(check.status))
                .padding(.top, 1)

            VStack(alignment: .leading, spacing: 3) {
                Text(check.name)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Palette.textPrimary)
                Text(check.explanation)
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 6)

            VStack(alignment: .trailing, spacing: 3) {
                Text(DiagnosticsReport.statusLabel(check.status))
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(checkTint(check.status))

                Text(check.durationLabel)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(Palette.textTertiary)
                    .lineLimit(1)
            }
            .padding(.top, 2)
        }
        .accessibilityElement(children: .combine)
    }

    private func checkSymbol(_ status: DiagnosticsCheck.Status) -> String {
        switch status {
        case .passed: return "checkmark.circle.fill"
        case .failed: return "xmark.circle.fill"
        case .skipped: return "minus.circle"
        }
    }

    private func checkTint(_ status: DiagnosticsCheck.Status) -> Color {
        switch status {
        case .passed: return Palette.accent
        case .failed: return Palette.danger
        case .skipped: return Palette.textTertiary
        }
    }

    // MARK: - Export

    private var exportCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            ShareLink(item: model.report) {
                HStack(spacing: 10) {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 15, weight: .semibold))
                    Text("Export report")
                }
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Palette.textPrimary)
                .frame(maxWidth: .infinity, minHeight: 50)
                .background(
                    Capsule(style: .continuous)
                        .fill(Palette.cardElevated)
                )
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(Palette.border, lineWidth: 1)
                )
            }

            if model.canCopyReport {
                Button {
                    model.copyReport()
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: model.didCopyReport ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 15, weight: .semibold))
                        Text(model.didCopyReport ? "Report copied" : "Copy diagnostics")
                    }
                }
                .buttonStyle(SecondaryActionButtonStyle())
            }

            Text("The report contains the measured figures, the route and the checks. It carries no account data, no credentials and no pairing keys.")
                .font(.system(size: 12))
                .foregroundStyle(Palette.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Draws the round trips as a line, scaled to the values it was given.
private struct Sparkline: View {
    var values: [Double]

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let peak = max(values.max() ?? 0.001, 0.001)

            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Palette.well)

                Path { path in
                    guard values.count > 1 else { return }
                    for (index, value) in values.enumerated() {
                        let x = size.width * Double(index) / Double(values.count - 1)
                        let y = size.height * (1 - min(value / peak, 1)) * 0.9 + size.height * 0.05
                        if index == 0 {
                            path.move(to: CGPoint(x: x, y: y))
                        } else {
                            path.addLine(to: CGPoint(x: x, y: y))
                        }
                    }
                }
                .stroke(Palette.accent, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                .padding(6)
            }
        }
        .accessibilityHidden(true)
    }
}

#Preview {
    DiagnosticsView(
        console: ConsoleProfile(name: "Living room", model: .playStation5, host: "192.168.1.42")
    )
    .preferredColorScheme(.dark)
}
