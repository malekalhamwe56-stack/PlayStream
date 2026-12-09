//
//  ControllerSettingsView.swift
//  PlayStream
//

import SwiftUI

struct ControllerSettingsView: View {
    @EnvironmentObject private var settingsStore: ControllerSettingsStore
    @EnvironmentObject private var controllers: ControllerManager

    @State private var remappingButton: ControllerButton?

    var body: some View {
        ZStack {
            AppBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    detectedSection
                    if !controllers.connected.isEmpty {
                        capabilitiesSection
                        sticksSection
                        remapSection
                    }
                    testSection
                    inputNote
                    resetButton
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
            .scrollIndicators(.hidden)
        }
        .navigationTitle("Controllers")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog(
            "Send this button as",
            isPresented: Binding(
                get: { remappingButton != nil },
                set: { if !$0 { remappingButton = nil } }
            ),
            titleVisibility: .visible,
            presenting: remappingButton
        ) { button in
            ForEach(ControllerButton.allCases) { output in
                Button(output.title) {
                    settingsStore.setMapping(button, to: output)
                    remappingButton = nil
                }
            }
            Button("Cancel", role: .cancel) {
                remappingButton = nil
            }
        } message: { button in
            Text("\(button.title) will be sent to the console as the button you choose.")
        }
    }

    // MARK: - Sections

    private var detectedSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("DETECTED CONTROLLERS")
                .font(Typography.micro)
                .tracking(1.5)
                .foregroundStyle(Palette.textSecondary)

            if controllers.connected.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("No controller connected")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Palette.textPrimary)
                    Text("Pair a DualSense, DualShock 4 or MFi controller with this iPhone in Settings › Bluetooth. It appears here as soon as iOS connects it.")
                        .font(Typography.body)
                        .foregroundStyle(Palette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                ForEach(controllers.connected) { controller in
                    controllerRow(controller)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 18, cornerRadius: 24)
    }

    private func controllerRow(_ controller: ConnectedController) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                Image(systemName: "gamecontroller.fill")
                    .font(.system(size: 18))
                    .foregroundStyle(Palette.accent)
                    .frame(width: 26)

                VStack(alignment: .leading, spacing: 3) {
                    Text(controller.name)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Palette.textPrimary)
                        .lineLimit(1)
                    Text(controller.category)
                        .font(.system(size: 13))
                        .foregroundStyle(Palette.textSecondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 8)

                if let level = controller.batteryLevel {
                    Text("\(Int((level * 100).rounded()))%")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Palette.textPrimary)
                }
            }

            if let state = controller.batteryState, controller.batteryLevel != nil {
                Text(state)
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.textTertiary)
                    .padding(.leading, 38)
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }

    private var capabilitiesSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("WHAT THIS PAD REPORTS")
                .font(Typography.micro)
                .tracking(1.5)
                .foregroundStyle(Palette.textSecondary)

            ForEach(controllers.connected) { controller in
                InfoRow(
                    label: controller.name,
                    value: controller.supportsHaptics ? "Rumble" : "No rumble",
                    valueTint: controller.supportsHaptics ? Palette.accent : Palette.textSecondary
                )
                if controller.supportsAdaptiveTriggers {
                    InfoRow(label: "Adaptive triggers", value: "Supported", valueTint: Palette.accent)
                }
                InfoRow(
                    label: "Touchpad",
                    value: controller.supportsTouchpad ? "Supported" : "Not on this pad",
                    valueTint: controller.supportsTouchpad ? Palette.accent : Palette.textSecondary
                )
            }

            Text("Features this pad does not report are not offered here, because they would do nothing.")
                .font(.system(size: 12))
                .foregroundStyle(Palette.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 18, cornerRadius: 24)
    }

    private var sticksSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("STICKS")
                .font(Typography.micro)
                .tracking(1.5)
                .foregroundStyle(Palette.textSecondary)

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Dead zone")
                        .font(.system(size: 15))
                        .foregroundStyle(Palette.textSecondary)
                    Spacer()
                    Text(String(format: "%.0f%%", settingsStore.settings.deadZone * 100))
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Palette.accent)
                }
                Slider(
                    value: Binding(
                        get: { settingsStore.settings.deadZone },
                        set: { value in settingsStore.update { $0.deadZone = value } }
                    ),
                    in: ControllerSettings.minimumDeadZone...ControllerSettings.maximumDeadZone
                )
                .tint(Palette.accent)
                Text("How far a stick must move before the console sees it. Raise it if a worn stick drifts.")
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Sensitivity")
                        .font(.system(size: 15))
                        .foregroundStyle(Palette.textSecondary)
                    Spacer()
                    Text(String(format: "%.2f×", settingsStore.settings.sensitivity))
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Palette.accent)
                }
                Slider(
                    value: Binding(
                        get: { settingsStore.settings.sensitivity },
                        set: { value in settingsStore.update { $0.sensitivity = value } }
                    ),
                    in: ControllerSettings.minimumSensitivity...ControllerSettings.maximumSensitivity
                )
                .tint(Palette.accent)
            }

            Toggle(
                isOn: Binding(
                    get: { settingsStore.settings.invertVertical },
                    set: { value in settingsStore.update { $0.invertVertical = value } }
                )
            ) {
                Text("Invert vertical look")
                    .font(.system(size: 15))
                    .foregroundStyle(Palette.textPrimary)
            }
            .tint(Palette.accent)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 18, cornerRadius: 24)
    }

    private var remapSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("BUTTON MAPPING")
                .font(Typography.micro)
                .tracking(1.5)
                .foregroundStyle(Palette.textSecondary)

            ForEach(ControllerButton.allCases) { button in
                Button {
                    remappingButton = button
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: button.symbolName)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Palette.textSecondary)
                            .frame(width: 22)

                        Text(button.title)
                            .font(.system(size: 15))
                            .foregroundStyle(Palette.textPrimary)

                        Spacer(minLength: 8)

                        Text(settingsStore.settings.remapped(button).title)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(
                                settingsStore.settings.hasRemapping
                                    && settingsStore.settings.remapped(button) != button
                                    ? Palette.accent
                                    : Palette.textSecondary
                            )
                    }
                    .padding(.vertical, 7)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if button != ControllerButton.allCases.last {
                    DividerLine()
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 18, cornerRadius: 24)
    }

    /// The way to prove a pad works before a stream is opened.
    private var testSection: some View {
        NavigationLink {
            ControllerTestView()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "gauge.with.dots.needle.bottom.50percent")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Palette.accent)
                    .frame(width: 24)

                VStack(alignment: .leading, spacing: 2) {
                    Text("Controller test")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Palette.textPrimary)

                    Text(
                        controllers.connected.isEmpty
                            ? "No controller connected"
                            : "Every button, stick and trigger as you press them"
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

    private var inputNote: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(controllers.isTransportAvailable ? "Input reaches the console." : "Input stays on this iPhone.")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Palette.textSecondary)
            Text(
                controllers.isTransportAvailable
                    ? "Every button, stick and trigger you press is sent to the console as it is reported."
                    : "No transport is linked into this build, so the mapping is applied and then nothing is sent. The values are kept analog all the way to that point."
            )
            .font(.system(size: 12))
            .foregroundStyle(Palette.textTertiary)
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 2)
    }

    private var resetButton: some View {
        Button {
            settingsStore.reset()
        } label: {
            Text("Reset controller settings")
        }
        .buttonStyle(SecondaryActionButtonStyle(tint: Palette.danger))
    }
}

#Preview {
    NavigationStack {
        ControllerSettingsView()
    }
    .environmentObject(AppServices.live.controllerSettings)
    .environmentObject(AppServices.live.controllers)
    .preferredColorScheme(.dark)
}
