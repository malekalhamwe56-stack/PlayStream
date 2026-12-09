//
//  ControllerTestView.swift
//  PlayStream
//

import SwiftUI

/// Proves a pad works before a stream is opened: what iOS reports for it, every
/// control as it is pressed, and a short test of the pad's own feedback.
struct ControllerTestView: View {
    @EnvironmentObject private var controllers: ControllerManager
    @Environment(\.dismiss) private var dismiss

    @State private var selectedID: String?

    private var pad: ConnectedController? {
        if let selectedID, let match = controllers.connected.first(where: { $0.id == selectedID }) {
            return match
        }
        return controllers.connected.first
    }

    private var summary: ControllerTestSummary? {
        pad.map { ControllerTestSummary(controller: $0) }
    }

    private var readings: PadState {
        guard let pad else { return PadState() }
        return controllers.liveState(for: pad.id)
    }

    var body: some View {
        ZStack {
            AppBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header

                    if let pad, let summary {
                        if controllers.connected.count > 1 {
                            padPicker
                        }
                        statusCard(summary)
                        controlsCard(pad)
                        testCard(pad)
                    } else {
                        emptyState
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
        HStack(alignment: .top, spacing: 14) {
            GlassCircleButton(
                systemImage: "chevron.left",
                accessibilityLabel: "Back"
            ) {
                dismiss()
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("Controller test")
                    .font(.system(size: 30, weight: .bold))
                    .tracking(-0.9)
                    .foregroundStyle(Palette.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)

                Text(summary?.subtitle ?? "No controller connected")
                    .font(.system(size: 15))
                    .foregroundStyle(Palette.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .padding(.top, 8)

            Spacer(minLength: 0)
        }
        .padding(.top, 2)
    }

    /// More than one pad can be connected, so which one is being tested is chosen
    /// here rather than guessed.
    private var padPicker: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(controllers.connected) { controller in
                    Button {
                        selectedID = controller.id
                    } label: {
                        Text(controller.name)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(
                                controller.id == pad?.id ? Palette.accent : Palette.textSecondary
                            )
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(
                                        controller.id == pad?.id
                                            ? Palette.accent.opacity(0.14)
                                            : Palette.well
                                    )
                            )
                            .overlay(
                                Capsule(style: .continuous)
                                    .strokeBorder(
                                        controller.id == pad?.id
                                            ? Palette.accent.opacity(0.4)
                                            : Palette.border,
                                        lineWidth: 1
                                    )
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .scrollIndicators(.hidden)
    }

    // MARK: - What iOS reports

    private func statusCard(_ summary: ControllerTestSummary) -> some View {
        HStack(alignment: .top, spacing: 0) {
            figure(icon: "battery.75", value: summary.batteryLabel, caption: "BATTERY")
            figureDivider
            figure(icon: "dot.radiowaves.left.and.right", value: summary.connectionLabel, caption: "CONNECTION")
            figureDivider
            figure(icon: "gamecontroller", value: summary.profileLabel, caption: "PROFILE")
        }
        .cardSurface(padding: 20, cornerRadius: 24)
    }

    private func figure(icon: String, value: String, caption: String) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 20, weight: .regular))
                .foregroundStyle(Palette.textPrimary)
                .frame(height: 24)

            Text(value)
                .font(.system(size: 17, weight: .bold))
                .tracking(-0.3)
                .foregroundStyle(Palette.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)

            Text(caption)
                .font(.system(size: 11, weight: .semibold))
                .tracking(1.1)
                .foregroundStyle(Palette.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private var figureDivider: some View {
        Rectangle()
            .fill(Palette.border)
            .frame(width: 1, height: 58)
    }

    // MARK: - Live readings

    private func controlsCard(_ pad: ConnectedController) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("BUTTONS AND STICKS")
                .font(Typography.micro)
                .tracking(1.5)
                .foregroundStyle(Palette.textSecondary)

            HStack(alignment: .top, spacing: 18) {
                VStack(spacing: 10) {
                    controlRow(.cross, state: readings)
                    controlRow(.circle, state: readings)
                    controlRow(.square, state: readings)
                    controlRow(.triangle, state: readings)
                    controlRow(
                        .up,
                        title: "D-pad",
                        symbol: "plus",
                        group: [.up, .down, .left, .right],
                        state: readings
                    )

                    DividerLine()
                        .padding(.vertical, 2)

                    stickRow("Left stick", point: readings.leftStick)
                    stickRow("Right stick", point: readings.rightStick)
                }
                .frame(maxWidth: .infinity)

                VStack(spacing: 10) {
                    triggerRow(.l1, readings)
                    triggerRow(.r1, readings)
                    triggerRow(.l2, readings)
                    triggerRow(.r2, readings)
                    controlRow(.l3, state: readings)
                    controlRow(.r3, state: readings)

                    DividerLine()
                        .padding(.vertical, 2)

                    controlRow(.options, state: readings)
                    controlRow(.create, state: readings)
                    // A pad without a touch surface has nothing to show here.
                    if pad.supportsTouchpad {
                        controlRow(.touchpad, state: readings)
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 18, cornerRadius: 24)
    }

    /// One control: its glyph, its name, and a capsule that lights while it is
    /// held. A control the pad does not have is left out by the caller.
    private func controlRow(
        _ button: ControllerButton,
        title: String? = nil,
        symbol: String? = nil,
        group: [ControllerButton]? = nil,
        state: PadState
    ) -> some View {
        let pressed = ControllerTestReadings.isPressed(group ?? [button], in: state)

        return HStack(spacing: 10) {
            Image(systemName: symbol ?? button.symbolName)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(pressed ? Palette.accent : Palette.textSecondary)
                .frame(width: 22, height: 20)

            Text(title ?? button.title)
                .font(.system(size: 13))
                .foregroundStyle(pressed ? Palette.textPrimary : Palette.textSecondary)
                .lineLimit(1)

            Spacer(minLength: 4)

            Capsule(style: .continuous)
                .fill(pressed ? Palette.accent : Palette.well)
                .frame(width: 40, height: 14)
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(pressed ? Palette.accentBright : Palette.border, lineWidth: 1)
                )
        }
        .accessibilityElement(children: .combine)
    }

    /// A shoulder button and a trigger: the same row, with a fill that follows how
    /// far the trigger is squeezed.
    private func triggerRow(_ button: ControllerButton, _ state: PadState) -> some View {
        let value = button == .l2 ? state.leftTrigger : (button == .r2 ? state.rightTrigger : 0)
        let fill = ControllerTestReadings.triggerFill(value)
        let pressed = state.pressed.contains(button) || fill > 0.02

        return HStack(spacing: 10) {
            Text(button.title)
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .foregroundStyle(pressed ? Palette.accent : Palette.textSecondary)
                .frame(width: 22, height: 20)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(pressed ? Palette.accent.opacity(0.6) : Palette.border, lineWidth: 1)
                )

            Text(button.title)
                .font(.system(size: 13))
                .foregroundStyle(pressed ? Palette.textPrimary : Palette.textSecondary)
                .lineLimit(1)

            Spacer(minLength: 4)

            if button == .l2 || button == .r2 {
                ZStack(alignment: .leading) {
                    Capsule(style: .continuous)
                        .fill(Palette.well)
                        .frame(width: 40, height: 14)

                    Capsule(style: .continuous)
                        .fill(Palette.accent)
                        .frame(width: 40 * fill, height: 14)
                }
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(Palette.border, lineWidth: 1)
                )
            } else {
                Capsule(style: .continuous)
                    .fill(pressed ? Palette.accent : Palette.well)
                    .frame(width: 40, height: 14)
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(pressed ? Palette.accentBright : Palette.border, lineWidth: 1)
                    )
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// A stick, as a well with a dot that follows the thumb.
    private func stickRow(_ title: String, point: CGPoint) -> some View {
        let offset = ControllerTestReadings.stickOffset(point, radius: 9)
        let isMoving = abs(point.x) > 0.02 || abs(point.y) > 0.02

        return HStack(spacing: 10) {
            Image(systemName: "circle.circle")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(isMoving ? Palette.accent : Palette.textSecondary)
                .frame(width: 22, height: 20)

            Text(title)
                .font(.system(size: 13))
                .foregroundStyle(isMoving ? Palette.textPrimary : Palette.textSecondary)
                .lineLimit(1)

            Spacer(minLength: 4)

            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Palette.well)
                    .frame(width: 40, height: 30)
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(
                                isMoving ? Palette.accent.opacity(0.5) : Palette.border,
                                lineWidth: 1
                            )
                    )

                Circle()
                    .fill(isMoving ? Palette.accent : Palette.textTertiary)
                    .frame(width: 7, height: 7)
                    .offset(offset)
            }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: - Testing the pad

    private func testCard(_ pad: ConnectedController) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("TEST THE PAD")
                .font(Typography.micro)
                .tracking(1.5)
                .foregroundStyle(Palette.textSecondary)

            HStack(spacing: 10) {
                if pad.supportsHaptics {
                    testButton(icon: "waveform.path", title: "Rumble") {
                        controllers.testRumble(on: pad.id)
                    }
                }

                testButton(icon: "sun.max", title: "Lightbar") {
                    controllers.testLightbar(on: pad.id)
                }

                // Only a pad that reports adaptive triggers is offered them.
                if pad.supportsAdaptiveTriggers {
                    testButton(icon: "gamecontroller", title: "Adaptive triggers") {
                        controllers.testAdaptiveTriggers(on: pad.id)
                    }
                }
            }

            Text("These tests go through the same path a stream uses.")
                .font(.system(size: 12))
                .foregroundStyle(Palette.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 18, cornerRadius: 24)
    }

    private func testButton(icon: String, title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Palette.accent)

                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Palette.textPrimary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, minHeight: 64)
            .padding(.horizontal, 6)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Palette.cardElevated)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Palette.border, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Nothing connected

    private var emptyState: some View {
        VStack(spacing: 6) {
            Text("No controller connected.")
            Text("Turn one on and it appears here.")
        }
        .font(.system(size: 15))
        .foregroundStyle(Palette.textSecondary)
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.top, 40)
    }
}

#Preview {
    NavigationStack {
        ControllerTestView()
    }
    .environmentObject(AppServices.live.controllers)
    .preferredColorScheme(.dark)
}
