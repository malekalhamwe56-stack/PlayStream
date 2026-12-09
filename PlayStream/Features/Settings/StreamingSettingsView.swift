//
//  StreamingSettingsView.swift
//  PlayStream
//

import SwiftUI

/// The quality a stream asks the console for.
///
/// Only the options the linked engine reports are drawn, and a section whose option
/// the engine does not honour is absent rather than disabled. Under each control is
/// the one line that says what the choice costs.
struct StreamingSettingsView: View {
    /// The console whose settings are edited, or nil for the global default.
    var consoleID: UUID?
    var consoleName: String?

    @EnvironmentObject private var store: StreamQualityStore
    @Environment(\.dismiss) private var dismiss

    private let options: StreamQualityOptions

    @State private var isEditingAllConsoles = false

    init(consoleID: UUID?, consoleName: String?, options: StreamQualityOptions = AppServices.live.streamEngine.qualityOptions) {
        self.consoleID = consoleID
        self.consoleName = consoleName
        self.options = options
    }

    private var scopeID: UUID? {
        guard !isEditingAllConsoles, let consoleID else { return nil }
        return consoleID
    }

    private var settings: StreamQualitySettings {
        store.settings(for: scopeID)
    }

    private var displayName: String {
        guard !isEditingAllConsoles, let consoleName else { return "All consoles" }
        return consoleName
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()

                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        if consoleID != nil {
                            scopePicker
                        }
                        capabilityCard
                        if !options.supportedResolutions.isEmpty {
                            resolutionCard
                        }
                        if !options.supportedFrameRates.isEmpty {
                            frameRateCard
                        }
                        if options.bitrateRange != nil {
                            bitrateCard
                        }
                        if options.supportsHDR {
                            toggleCard(
                                title: "HDR",
                                isOn: Binding(
                                    get: { settings.isHDR },
                                    set: { value in update { $0.isHDR = value } }
                                ),
                                note: StreamQualityCost.hdr(settings.isHDR)
                            )
                        }
                        if options.supportsHardwareDecodingToggle {
                            hardwareCard
                        }
                        if options.supportsNetworkSmoothing {
                            smoothingCard
                        }
                        if !options.hiddenNotes.isEmpty {
                            hiddenCard
                        }
                        resetButton
                        persistenceNote
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    .padding(.bottom, 28)
                }
                .scrollIndicators(.hidden)
            }
            .navigationTitle("Streaming")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                        .foregroundStyle(Palette.textSecondary)
                }
            }
        }
    }

    // MARK: - Scope

    private var scopePicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            Picker("Applies to", selection: Binding(
                get: { isEditingAllConsoles },
                set: { value in isEditingAllConsoles = value }
            )) {
                Text(consoleName ?? "This console").tag(false)
                Text("All consoles").tag(true)
            }
            .pickerStyle(.segmented)

            Text(
                scopeID == nil
                    ? "These settings are the default for every console, and for the next console you save."
                    : "These settings are kept for \(consoleName ?? "this console") only."
            )
            .font(.system(size: 12))
            .foregroundStyle(Palette.textTertiary)
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 18, cornerRadius: 24)
    }

    // MARK: - What the engine reports

    private var capabilityCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 9) {
                Image(systemName: options.hasAnyOption ? "checkmark.seal" : "exclamationmark.triangle")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(options.hasAnyOption ? Palette.accent : Palette.warning)
                Text(options.headline)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Palette.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Text(options.summary)
                .font(Typography.body)
                .foregroundStyle(Palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 18, cornerRadius: 24)
    }

    // MARK: - Resolution

    private var resolutionCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("RESOLUTION")
                .font(Typography.micro)
                .tracking(1.5)
                .foregroundStyle(Palette.textSecondary)

            HStack(spacing: 8) {
                ForEach(options.supportedResolutions) { resolution in
                    choice(
                        title: resolution.label,
                        isSelected: settings.resolution == resolution
                    ) {
                        update { $0.resolution = resolution }
                    }
                }
            }

            Text(StreamQualityCost.resolution(settings.resolution))
                .font(.system(size: 12))
                .foregroundStyle(Palette.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 18, cornerRadius: 24)
    }

    private var frameRateCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("FRAME RATE")
                .font(Typography.micro)
                .tracking(1.5)
                .foregroundStyle(Palette.textSecondary)

            HStack(spacing: 8) {
                ForEach(options.supportedFrameRates) { rate in
                    choice(
                        title: "\(rate.label) fps",
                        isSelected: settings.frameRate == rate
                    ) {
                        update { $0.frameRate = rate }
                    }
                }
            }

            Text(StreamQualityCost.frameRate(settings.frameRate))
                .font(.system(size: 12))
                .foregroundStyle(Palette.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 18, cornerRadius: 24)
    }

    // MARK: - Bitrate

    private var bitrateCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("BITRATE")
                .font(Typography.micro)
                .tracking(1.5)
                .foregroundStyle(Palette.textSecondary)

            HStack(spacing: 8) {
                choice(
                    title: BitrateMode.automatic.title,
                    isSelected: settings.bitrateMode == .automatic
                ) {
                    update { $0.bitrateMode = .automatic }
                }
                choice(
                    title: BitrateMode.manual.title,
                    isSelected: settings.bitrateMode == .manual
                ) {
                    update { $0.bitrateMode = .manual }
                }
            }

            if settings.bitrateMode == .manual, let range = options.bitrateRange {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Manual bitrate")
                            .font(.system(size: 15))
                            .foregroundStyle(Palette.textSecondary)
                        Spacer()
                        Text("\(settings.manualBitrateMbps) Mb/s")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Palette.accent)
                    }
                    Slider(
                        value: Binding(
                            get: { Double(settings.manualBitrateMbps) },
                            set: { value in
                                update { $0.manualBitrateMbps = Int(value.rounded()) }
                            }
                        ),
                        in: Double(range.lowerBound)...Double(range.upperBound),
                        step: 1
                    )
                    .tint(Palette.accent)

                    Text("The engine accepts \(range.lowerBound)–\(range.upperBound) Mb/s.")
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.textTertiary)
                }
            }

            Text(StreamQualityCost.bitrate(mode: settings.bitrateMode, manual: settings.manualBitrateMbps))
                .font(.system(size: 12))
                .foregroundStyle(Palette.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 18, cornerRadius: 24)
    }

    // MARK: - Hardware decoding

    private var hardwareCard: some View {
        toggleCard(
            title: "Hardware decoding",
            isOn: Binding(
                get: { settings.usesHardwareDecoding },
                set: { value in update { $0.usesHardwareDecoding = value } }
            ),
            note: StreamQualityCost.hardwareDecoding(settings.usesHardwareDecoding),
            warning: settings.usesHardwareDecoding
                ? nil
                : "With hardware decoding off, this iPhone decodes on its processor: expect dropped frames and a warmer phone."
        )
    }

    /// The picture's short buffer, which rides out a burst of lost packets.
    private var smoothingCard: some View {
        toggleCard(
            title: "Smooth out packet loss",
            isOn: Binding(
                get: { settings.networkSmoothing },
                set: { value in update { $0.networkSmoothing = value } }
            ),
            note: StreamQualityCost.networkSmoothing(settings.networkSmoothing)
        )
    }

    private func toggleCard(
        title: String,
        isOn: Binding<Bool>,
        note: String,
        warning: String? = nil
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(isOn: isOn) {
                Text(title)
                    .font(.system(size: 15))
                    .foregroundStyle(Palette.textPrimary)
            }
            .tint(Palette.accent)

            Text(note)
                .font(.system(size: 12))
                .foregroundStyle(Palette.textTertiary)
                .fixedSize(horizontal: false, vertical: true)

            if let warning {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.warning)
                    Text(warning)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Palette.warning)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 18, cornerRadius: 24)
    }

    // MARK: - Hidden options

    private var hiddenCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("NOT OFFERED")
                .font(Typography.micro)
                .tracking(1.5)
                .foregroundStyle(Palette.textSecondary)

            ForEach(options.hiddenNotes, id: \.self) { note in
                HStack(alignment: .top, spacing: 8) {
                    Circle()
                        .fill(Palette.textTertiary)
                        .frame(width: 4, height: 4)
                        .padding(.top, 7)
                    Text(note)
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 18, cornerRadius: 24)
    }

    // MARK: - Actions

    private var resetButton: some View {
        Button {
            store.resetToRecommended(for: scopeID, options: options)
        } label: {
            Text("Reset to recommended")
        }
        .buttonStyle(SecondaryActionButtonStyle())
    }

    private var persistenceNote: some View {
        Text(
            scopeID == nil
                ? "The default is kept on this iPhone for every console."
                : "Kept on this iPhone for \(displayName). The other consoles keep their own settings."
        )
        .font(.system(size: 12))
        .foregroundStyle(Palette.textTertiary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: - Helpers

    private func update(_ change: (inout StreamQualitySettings) -> Void) {
        store.update(change, for: scopeID)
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
    StreamingSettingsView(consoleID: UUID(), consoleName: "Living room")
        .environmentObject(AppServices.live.streamQuality)
        .preferredColorScheme(.dark)
}
