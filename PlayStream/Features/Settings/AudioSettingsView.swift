//
//  AudioSettingsView.swift
//  PlayStream
//

import AVFoundation
import SwiftUI

struct AudioSettingsView: View {
    @EnvironmentObject private var store: AudioSettingsStore
    @Environment(\.dismiss) private var dismiss

    private let output: AudioOutput

    init(output: AudioOutput = AudioOutput()) {
        self.output = output
    }

    private var settings: AudioSettings {
        store.settings
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()

                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        outputCard
                        volumeCard
                        channelsCard
                        backgroundCard
                        latencyCard
                        resetButton
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    .padding(.bottom, 28)
                }
                .scrollIndicators(.hidden)
            }
            .navigationTitle("Audio")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                        .foregroundStyle(Palette.textSecondary)
                }
            }
        }
    }

    // MARK: - Output

    private var outputCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("PLAYING THROUGH")
                .font(Typography.micro)
                .tracking(1.5)
                .foregroundStyle(Palette.textSecondary)

            InfoRow(label: "iOS route", value: output.outputName)

            DividerLine()

            HStack(spacing: 8) {
                ForEach(AudioOutputDestination.allCases) { destination in
                    choice(
                        title: destination.title,
                        isSelected: settings.destination == destination
                    ) {
                        store.update { $0.destination = destination }
                        output.apply(destination: destination)
                    }
                }
            }

            Text(settings.destination.explanation)
                .font(.system(size: 12))
                .foregroundStyle(Palette.textTertiary)
                .fixedSize(horizontal: false, vertical: true)

            Text("iOS decides the route that is actually used, so this is a request. The route above is read from the audio session rather than assumed.")
                .font(.system(size: 12))
                .foregroundStyle(Palette.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 18, cornerRadius: 24)
    }

    // MARK: - Volume

    private var volumeCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("MASTER VOLUME")
                .font(Typography.micro)
                .tracking(1.5)
                .foregroundStyle(Palette.textSecondary)

            HStack {
                Text("Volume")
                    .font(.system(size: 15))
                    .foregroundStyle(Palette.textSecondary)
                Spacer()
                Text("\(Int((settings.masterVolume * 100).rounded()))%")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Palette.accent)
            }

            Slider(
                value: Binding(
                    get: { settings.masterVolume },
                    set: { value in
                        store.update { $0.masterVolume = value }
                        applyAudio()
                    }
                ),
                in: AudioSettings.minimumVolume...AudioSettings.maximumVolume
            )
            .tint(Palette.accent)

            Text("The master volume scales both channels of the console's sound.")
                .font(.system(size: 12))
                .foregroundStyle(Palette.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 18, cornerRadius: 24)
    }

    private var channelsCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("CHANNELS")
                .font(Typography.micro)
                .tracking(1.5)
                .foregroundStyle(Palette.textSecondary)

            channelSlider(
                title: "Left",
                value: settings.leftVolume
            ) { value in
                store.update { $0.leftVolume = value }
                applyAudio()
            }

            channelSlider(
                title: "Right",
                value: settings.rightVolume
            ) { value in
                store.update { $0.rightVolume = value }
                applyAudio()
            }

            Text("The audio engine exposes a stereo balance rather than two independent gains, so the two volumes are applied as a balance with the stronger channel setting the gain.")
                .font(.system(size: 12))
                .foregroundStyle(Palette.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 18, cornerRadius: 24)
    }

    private func channelSlider(
        title: String,
        value: Double,
        onChange: @escaping (Double) -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title)
                    .font(.system(size: 15))
                    .foregroundStyle(Palette.textSecondary)
                Spacer()
                Text("\(Int((value * 100).rounded()))%")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Palette.accent)
            }
            Slider(
                value: Binding(get: { value }, set: onChange),
                in: AudioSettings.minimumVolume...AudioSettings.maximumVolume
            )
            .tint(Palette.accent)
        }
    }

    // MARK: - Background

    private var backgroundCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(
                isOn: Binding(
                    get: { settings.isMutedInBackground },
                    set: { value in store.update { $0.isMutedInBackground = value } }
                )
            ) {
                Text("Mute when the app goes to the background")
                    .font(.system(size: 15))
                    .foregroundStyle(Palette.textPrimary)
            }
            .tint(Palette.accent)

            Text("Leaving PlayStream silences the console's sound. Coming back brings it back, unless the stream has stopped in the meantime.")
                .font(.system(size: 12))
                .foregroundStyle(Palette.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 18, cornerRadius: 24)
    }

    // MARK: - Latency

    private var latencyCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("LATENCY OFFSET")
                .font(Typography.micro)
                .tracking(1.5)
                .foregroundStyle(Palette.textSecondary)

            HStack {
                Text("Audio clock")
                    .font(.system(size: 15))
                    .foregroundStyle(Palette.textSecondary)
                Spacer()
                Text(settings.latencyOffsetLabel)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Palette.accent)
            }

            Slider(
                value: Binding(
                    get: { settings.bluetoothLatencyOffset },
                    set: { value in
                        store.update { $0.bluetoothLatencyOffset = value }
                        applyAudio()
                    }
                ),
                in: AudioSettings.minimumLatencyOffset...AudioSettings.maximumLatencyOffset,
                step: 0.01
            )
            .tint(Palette.accent)

            Text("Raise it when the sound trails the picture on a Bluetooth or AirPlay route. The audio clock is shifted by this much before the pictures are lined up against it.")
                .font(.system(size: 12))
                .foregroundStyle(Palette.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 18, cornerRadius: 24)
    }

    private var resetButton: some View {
        Button {
            store.reset()
            output.apply(destination: AudioSettings.default.destination)
            output.setVolume(AudioSettings.default.gain)
            output.setBalance(AudioSettings.default.balance)
        } label: {
            Text("Reset audio settings")
        }
        .buttonStyle(SecondaryActionButtonStyle(tint: Palette.danger))
    }

    // MARK: - Helpers

    private func applyAudio() {
        let settings = store.settings
        output.setVolume(settings.gain)
        output.setBalance(settings.balance)
    }

    private func choice(
        title: String,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(isSelected ? Palette.textPrimary : Palette.textSecondary)
                .frame(maxWidth: .infinity, minHeight: 38)
                .background(
                    Capsule(style: .continuous)
                        .fill(isSelected ? Palette.accent.opacity(0.28) : Palette.well)
                )
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(
                            isSelected ? Palette.accent.opacity(0.7) : Palette.border,
                            lineWidth: 1
                        )
                )
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    AudioSettingsView()
        .environmentObject(AppServices.live.audioSettings)
        .preferredColorScheme(.dark)
}
