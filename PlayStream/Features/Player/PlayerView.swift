//
//  PlayerView.swift
//  PlayStream
//

import SwiftUI
import UIKit

struct PlayerView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase

    @StateObject private var model: PlayerViewModel
    @State private var showingEndConfirm = false
    @State private var showingQuality = false
    @State private var showingDiagnostics = false

    init(console: ConsoleProfile) {
        _model = StateObject(wrappedValue: PlayerViewModel(console: console))
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            videoSurface

            virtualControllerOverlay

            if !model.capability.isAvailable {
                unavailableOverlay
            } else {
                statusOverlay
                reconnectOverlay
                decisionOverlay
                if model.isOverlayVisible {
                    controls
                        .transition(.opacity)
                }
            }

            landscapeHint
        }
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .preferredColorScheme(.dark)
        .contentShape(Rectangle())
        .onTapGesture {
            withAnimation(.easeInOut(duration: 0.25)) {
                model.toggleOverlay()
            }
        }
        .task {
            model.start()
        }
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = model.keepsScreenAwake
            InterfaceOrientation.enterPlayer()
            model.hintShouldHide(forIsLandscape: InterfaceOrientation.isLandscape)
        }
        .onChange(of: scenePhase) { phase in
            model.setBackgrounded(phase != .active)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIDevice.orientationDidChangeNotification)) { _ in
            model.hintShouldHide(forIsLandscape: InterfaceOrientation.isLandscape)
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            InterfaceOrientation.exitPlayer()
            model.stop()
        }
        .confirmationDialog(
            "Disconnect from \(model.console.name)?",
            isPresented: $showingEndConfirm,
            titleVisibility: .visible
        ) {
            Button("Disconnect", role: .destructive) {
                model.stop()
                dismiss()
            }
            Button("Keep playing", role: .cancel) {}
        } message: {
            Text("The stream stops and the console is left as it is.")
        }
        .sheet(isPresented: $model.isEditingVirtualLayout) {
            VirtualControllerEditorView(model: model.virtualController)
        }
        .sheet(isPresented: $showingQuality) {
            StreamingSettingsView(
                consoleID: model.console.id,
                consoleName: model.console.name,
                options: model.qualityOptions
            )
        }
        .sheet(isPresented: $showingDiagnostics) {
            DiagnosticsView(console: model.console)
        }
    }

    // MARK: - Video

    private var videoSurface: some View {
        MetalVideoView(renderer: model.renderer)
            .ignoresSafeArea()
    }

    // MARK: - On-screen pad

    /// Shown the first time the player opens: the player is held sideways, and
    /// the on-screen pad spreads across the wider screen.
    @ViewBuilder
    private var landscapeHint: some View {
        if model.isShowingLandscapeHint {
            VStack(spacing: 12) {
                Image(systemName: "arrow.triangle.2.circlepath")
                    .font(.system(size: 30, weight: .regular))
                    .foregroundStyle(Palette.accent)

                Text("Turn the phone sideways")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Palette.textPrimary)

                Text("The player is held in landscape, and the on-screen controller spreads out across the wider screen.")
                    .font(.system(size: 13))
                    .foregroundStyle(Palette.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)

                Button {
                    model.dismissLandscapeHint()
                } label: {
                    Text("Got it")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Palette.accent)
                        .padding(.top, 2)
                }
                .buttonStyle(.plain)
            }
            .padding(22)
            .frame(maxWidth: 380)
            .background(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(Palette.card.opacity(0.97))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .strokeBorder(Palette.border, lineWidth: 1)
            )
            .transition(.opacity)
        }
    }

    /// The pad fades out while a physical controller is connected, and is drawn
    /// over the controls when it is the only way to play.
    private var virtualControllerOverlay: some View {
        VirtualControllerOverlay(model: model.virtualController, onBackgroundTap: {
            withAnimation(.easeInOut(duration: 0.25)) {
                model.toggleOverlay()
            }
        })
            .opacity(model.isVirtualControllerVisible ? 1 : 0)
            .allowsHitTesting(model.isVirtualControllerVisible)
            .animation(.easeInOut(duration: 0.35), value: model.isVirtualControllerVisible)
            .ignoresSafeArea()
    }

    // MARK: - Overlays

    private var unavailableOverlay: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 9) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Palette.warning)
                Text(model.capability.headline)
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(Palette.textPrimary)
            }

            Text(model.capability.summary)
                .font(Typography.body)
                .foregroundStyle(Palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 8) {
                ForEach(model.capability.reasons, id: \.self) { reason in
                    HStack(alignment: .top, spacing: 8) {
                        Circle()
                            .fill(Palette.textTertiary)
                            .frame(width: 4, height: 4)
                            .padding(.top, 7)
                        Text(reason)
                            .font(.system(size: 12))
                            .foregroundStyle(Palette.textTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

            Button {
                dismiss()
            } label: {
                Text("Close player")
            }
            .buttonStyle(SecondaryActionButtonStyle())
            .padding(.top, 4)
        }
        .padding(22)
        .frame(maxWidth: 460, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(Palette.card.opacity(0.96))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .strokeBorder(Palette.border, lineWidth: 1)
        )
        .padding(24)
    }

    @ViewBuilder
    private var statusOverlay: some View {
        VStack {
            if let banner = model.controllerBanner {
                HStack(spacing: 8) {
                    Image(systemName: "gamecontroller.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Palette.accent)
                    Text(banner)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Palette.textPrimary)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Capsule().fill(Palette.card.opacity(0.94)))
                .overlay(Capsule().strokeBorder(Palette.border, lineWidth: 1))
                .transition(.move(edge: .top).combined(with: .opacity))
                .padding(.top, 12)
            }

            Spacer()

            switch model.phase {
            case .ended(let reason), .failed(let reason):
                banner(tint: Palette.danger, text: reason, showsProgress: false)
            case .connecting:
                banner(tint: Palette.accent, text: "Connecting to \(model.console.name)…", showsProgress: true)
            default:
                EmptyView()
            }

            Spacer()
        }
        .padding(.horizontal, 20)
        .allowsHitTesting(false)
    }

    /// Shown while the engine keeps trying to pick the stream up. It sits apart from
    /// the status banner, which passes touches through, so its button can be tapped.
    @ViewBuilder
    private var reconnectOverlay: some View {
        if case .reconnecting(let attempt) = model.phase {
            VStack {
                Spacer()

                VStack(spacing: 12) {
                    banner(
                        tint: Palette.warning,
                        text: "Connection lost — trying again (attempt \(attempt))",
                        showsProgress: true
                    )

                    Button {
                        model.reconnectNow()
                    } label: {
                        Text("Reconnect now")
                    }
                    .buttonStyle(SecondaryActionButtonStyle())
                }

                Spacer()
            }
            .padding(.horizontal, 20)
            .transition(.opacity)
        }
    }

    /// Shown when the console stayed unreachable past the timeout: the player
    /// either keeps trying or ends the session. It is the only overlay a touch
    /// can reach, because it asks a question that needs an answer.
    @ViewBuilder
    private var decisionOverlay: some View {
        if case .needsDecision(let reason) = model.phase {
            decisionCard(reason: reason)
        }
    }

    /// The question the player asks after the reconnection attempts ran out.
    private func decisionCard(reason: String) -> some View {
        VStack(spacing: 12) {
            Text("The console is still unreachable")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Palette.textPrimary)

            Text(reason)
                .font(.system(size: 13))
                .foregroundStyle(Palette.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 10) {
                Button {
                    model.resumeAfterDecision()
                } label: {
                    Text("Keep trying")
                }
                .buttonStyle(SecondaryActionButtonStyle())

                Button {
                    model.endAfterDecision()
                    dismiss()
                } label: {
                    Text("End session")
                }
                .buttonStyle(SecondaryActionButtonStyle(tint: Palette.danger))
            }
        }
        .padding(20)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Palette.card.opacity(0.96))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(Palette.border, lineWidth: 1)
        )
        .frame(maxWidth: 420)
    }

    private func banner(tint: Color, text: String, showsProgress: Bool) -> some View {
        VStack(spacing: 10) {
            HStack(spacing: 9) {
                Circle()
                    .fill(tint)
                    .frame(width: 7, height: 7)
                Text(text)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Palette.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if showsProgress {
                ProgressView()
                    .tint(tint)
                    .scaleEffect(0.8)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .background(
            Capsule(style: .continuous)
                .fill(Palette.card.opacity(0.92))
        )
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(Palette.border, lineWidth: 1)
        )
    }

    // MARK: - Controls

    private var controls: some View {
        VStack {
            topBar
            Spacer()
            bottomBar
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
    }

    private var topBar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 7) {
                Image(systemName: model.isRemote ? "globe" : "house.fill")
                    .font(.system(size: 12, weight: .semibold))
                Text(model.routeLabel)
                    .font(.system(size: 12, weight: .semibold))
            }
            .foregroundStyle(Palette.textSecondary)
            .padding(.horizontal, 13)
            .padding(.vertical, 9)
            .background(Capsule().fill(Palette.card.opacity(0.92)))
            .accessibilityLabel("Route: \(model.routeLabel)")

            HStack(spacing: 7) {
                Image(systemName: "dot.radiowaves.left.and.right")
                    .font(.system(size: 12, weight: .semibold))
                Text("\(model.console.model.shortName) · \(model.metrics.hasVideo ? model.metrics.bitrateLabel : "no video")")
                    .font(.system(size: 12, weight: .semibold))
            }
            .foregroundStyle(Palette.textSecondary)
            .padding(.horizontal, 13)
            .padding(.vertical, 9)
            .background(Capsule().fill(Palette.card.opacity(0.92)))

            Spacer()

            HStack(spacing: 7) {
                Circle()
                    .fill(statusTint)
                    .frame(width: 7, height: 7)
                Text(model.metrics.roundTripLabel)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Palette.textPrimary)
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 9)
            .background(Capsule().fill(Palette.card.opacity(0.92)))

            Spacer()

            GlassCircleButton(
                systemImage: "xmark",
                accessibilityLabel: "Disconnect"
            ) {
                showingEndConfirm = true
            }
        }
    }

    private var bottomBar: some View {
        HStack(alignment: .bottom, spacing: 12) {
            if model.isShowingPerformanceOverlay {
                performanceOverlay
            }

            Spacer()

            GlassCircleButton(
                systemImage: model.phase == .paused ? "play.fill" : "pause.fill",
                accessibilityLabel: model.phase == .paused ? "Resume" : "Pause"
            ) {
                model.togglePause()
            }
            .disabled(!model.canControl)
            .opacity(model.canControl ? 1 : 0.4)

            GlassCircleButton(
                systemImage: model.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill",
                accessibilityLabel: model.isMuted ? "Unmute audio" : "Mute audio"
            ) {
                model.toggleMute()
            }

            GlassCircleButton(
                systemImage: "gamecontroller.fill",
                accessibilityLabel: model.isVirtualControllerEnabled
                    ? "Hide on-screen controller"
                    : "Show on-screen controller"
            ) {
                model.isVirtualControllerEnabled.toggle()
            }

            if model.isVirtualControllerEnabled {
                GlassCircleButton(
                    systemImage: "slider.horizontal.3",
                    accessibilityLabel: "Edit controller layout"
                ) {
                    model.isEditingVirtualLayout = true
                }
            }

            GlassCircleButton(
                systemImage: "slider.horizontal.3",
                accessibilityLabel: "Stream quality: \(model.qualitySummary)"
            ) {
                showingQuality = true
            }

            GlassCircleButton(
                systemImage: "waveform.path.ecg",
                accessibilityLabel: "Connection diagnostics"
            ) {
                showingDiagnostics = true
            }

            GlassCircleButton(
                systemImage: "speedometer",
                accessibilityLabel: model.performanceOverlay == .engine
                    ? "Hide performance overlay"
                    : "Show performance overlay"
            ) {
                model.cyclePerformanceOverlay()
            }
        }
    }

    /// The overlay's two pages: the figures the player measured, and the ones the
    /// engine measures itself. The same button steps between them.
    @ViewBuilder
    private var performanceOverlay: some View {
        switch model.performanceOverlay {
        case .hidden:
            EmptyView()
        case .player:
            overlayCard(
                title: PerformanceOverlayPage.player.title,
                page: 0,
                rows: [
                    OverlayMetric(label: "fps", value: model.metrics.fpsLabel),
                    OverlayMetric(label: "decode", value: model.metrics.decodeLabel),
                    OverlayMetric(label: "bitrate", value: model.metrics.bitrateLabel),
                    OverlayMetric(label: "dropped", value: model.metrics.droppedLabel),
                    OverlayMetric(label: "jitter", value: model.metrics.jitterLabel),
                    OverlayMetric(label: "rtt", value: model.metrics.roundTripLabel)
                ],
                note: nil
            )
        case .engine:
            overlayCard(
                title: PerformanceOverlayPage.engine.title,
                page: 1,
                rows: engineRows,
                note: engineNote
            )
        }
    }

    /// chiaki-ng's own running totals, and a dash for each before it has any.
    private var engineRows: [OverlayMetric] {
        guard let detail = model.engineDetail, detail.hasMeasurements else {
            return [
                OverlayMetric(label: "late", value: "—"),
                OverlayMetric(label: "skipped", value: "—"),
                OverlayMetric(label: "fec", value: "—"),
                OverlayMetric(label: "patched", value: "—"),
                OverlayMetric(label: "wait", value: "—"),
                OverlayMetric(label: "takion", value: "—")
            ]
        }

        return [
            OverlayMetric(label: "late", value: detail.lateLabel),
            OverlayMetric(label: "skipped", value: detail.skippedLabel),
            OverlayMetric(label: "fec", value: detail.fecLabel),
            OverlayMetric(label: "patched", value: detail.patchedLabel),
            OverlayMetric(label: "wait", value: detail.reorderWaitLabel),
            OverlayMetric(label: "takion", value: detail.takionLabel)
        ]
    }

    /// Nothing is shown as measured before the engine reports, so the page says so.
    private var engineNote: String? {
        guard let detail = model.engineDetail, detail.hasMeasurements else {
            return "Nothing has been measured yet: this page fills once the stream connects."
        }
        return nil
    }

    private func overlayCard(
        title: String,
        page: Int,
        rows: [OverlayMetric],
        note: String?
    ) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Text(title.uppercased())
                    .font(.system(size: 9, weight: .semibold))
                    .tracking(1.1)
                    .foregroundStyle(Palette.textTertiary)

                Spacer(minLength: 8)

                ForEach(0..<2, id: \.self) { index in
                    Circle()
                        .fill(index == page ? Palette.accent : Palette.textTertiary.opacity(0.45))
                        .frame(width: 4, height: 4)
                }
            }
            .padding(.bottom, 3)

            ForEach(rows) { row in
                metricRow(row.label, row.value)
            }

            if let note {
                Text(note)
                    .font(.system(size: 9))
                    .foregroundStyle(Palette.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(width: 118, alignment: .leading)
                    .padding(.top, 4)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Palette.card.opacity(0.92))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Palette.border, lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
    }

    private func metricRow(_ label: String, _ value: String) -> some View {
        HStack(spacing: 8) {
            Text(label)
                .font(.system(size: 10, weight: .medium, design: .monospaced))
                .foregroundStyle(Palette.textTertiary)
                .frame(width: 48, alignment: .leading)
            Text(value)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(Palette.textPrimary)
                .frame(minWidth: 54, alignment: .trailing)
        }
    }

    private var statusTint: Color {
        switch model.phase {
        case .playing: return Palette.accent
        case .paused: return Palette.textSecondary
        case .reconnecting, .connecting, .needsDecision: return Palette.warning
        case .ended, .failed: return Palette.danger
        case .unavailable: return Palette.textTertiary
        }
    }
}

#Preview {
    PlayerView(console: ConsoleProfile(name: "Living room", model: .playStation5, host: "192.168.1.42"))
}

/// One figure on the performance overlay: the name the engine or the player gives
/// it, and what it measured.
private struct OverlayMetric: Identifiable {
    let label: String
    let value: String

    var id: String { label }
}
