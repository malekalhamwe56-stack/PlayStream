//
//  VirtualControllerEditorView.swift
//  PlayStream
//

import SwiftUI

/// Where each control sits, how opaque the pad is and whether it is mirrored for
/// a left-handed player. Every change is saved for this console.
struct VirtualControllerEditorView: View {
    @ObservedObject var model: VirtualControllerViewModel

    @Environment(\.dismiss) private var dismiss

    @State private var dragOrigin: CGPoint?
    @State private var resizeStart: CGSize?
    @State private var selected: VirtualControlKind?
    @State private var presetName = ""
    @State private var showingNamePrompt = false
    @State private var presetToDelete: VirtualControllerPreset?

    private static let previewCorner: CGFloat = 20

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()

                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        preview
                        presetsCard
                        sliders
                        mirrorRow
                        resetButton
                        inputNote
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    .padding(.bottom, 28)
                }
                .scrollIndicators(.hidden)
            }
            .navigationTitle("Controller Layout")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") {
                        model.endEditing()
                        dismiss()
                    }
                    .foregroundStyle(Palette.textSecondary)
                }
            }
            .onAppear {
                model.beginEditing()
            }
            .alert("Name this preset", isPresented: $showingNamePrompt) {
                TextField("Name", text: $presetName)
                Button("Save") {
                    model.savePreset(named: presetName)
                    presetName = ""
                }
                Button("Cancel", role: .cancel) {
                    presetName = ""
                }
            } message: {
                Text(VirtualControllerPreset.nameNote)
            }
            .confirmationDialog(
                "Delete this preset?",
                isPresented: deletePromptBinding,
                titleVisibility: .visible,
                presenting: presetToDelete
            ) { preset in
                Button("Delete preset", role: .destructive) {
                    model.deletePreset(id: preset.id)
                }
                Button("Keep it", role: .cancel) {}
            } message: { preset in
                Text("“\(preset.name)” is removed from this iPhone. The layout on this console stays as it is.")
            }
        }
    }

    // MARK: - Preview

    private var preview: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("LAYOUT PREVIEW")
                .font(Typography.micro)
                .tracking(1.5)
                .foregroundStyle(Palette.textSecondary)

            GeometryReader { proxy in
                let size = proxy.size

                ZStack {
                    RoundedRectangle(cornerRadius: Self.previewCorner, style: .continuous)
                        .fill(Palette.well)

                    ForEach(model.layout.frames()) { frame in
                        control(frame, in: size)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: Self.previewCorner, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: Self.previewCorner, style: .continuous)
                        .strokeBorder(Palette.border, lineWidth: 1)
                )
            }
            .aspectRatio(16.0 / 9.0, contentMode: .fit)

            Text("Drag a control to move it, and drag its corner to resize it. The layout is saved when you tap Done.")
                .font(.system(size: 12))
                .foregroundStyle(Palette.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 18, cornerRadius: 24)
    }

    private func control(_ frame: VirtualControlFrame, in size: CGSize) -> some View {
        let rect = frame.rect(in: size)
        let isSelected = selected == frame.kind

        return ZStack(alignment: .bottomTrailing) {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Palette.card.opacity(0.55))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(
                            isSelected ? Palette.accent : Palette.border,
                            lineWidth: isSelected ? 2 : 1
                        )
                )
                .overlay(
                    Image(systemName: frame.kind.symbolName ?? "circle.dashed")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Palette.textSecondary)
                )
                .accessibilityLabel(frame.kind.title)

            if isSelected {
                Circle()
                    .fill(Palette.accent)
                    .frame(width: 14, height: 14)
                    .offset(x: 4, y: 4)
                    .gesture(resizeGesture(for: frame, in: size))
            }
        }
        .frame(width: rect.width, height: rect.height)
        .position(x: rect.midX, y: rect.midY)
        .gesture(moveGesture(for: frame, in: size))
        .onTapGesture {
            selected = isSelected ? nil : frame.kind
        }
    }

    private func moveGesture(for frame: VirtualControlFrame, in size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 1)
            .onChanged { value in
                selected = frame.kind
                let origin = dragOrigin ?? CGPoint(x: frame.x, y: frame.y)
                dragOrigin = origin

                let moved = CGPoint(
                    x: origin.x + value.translation.width / size.width,
                    y: origin.y + value.translation.height / size.height
                )
                model.move(frame.kind, toOrigin: baseOrigin(moved, for: frame))
            }
            .onEnded { _ in
                dragOrigin = nil
                model.save()
            }
    }

    private func resizeGesture(for frame: VirtualControlFrame, in size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 1)
            .onChanged { value in
                let start = resizeStart ?? CGSize(width: frame.width, height: frame.height)
                resizeStart = start

                let resized = CGSize(
                    width: start.width + value.translation.width / size.width,
                    height: start.height + value.translation.height / size.height
                )
                model.resize(frame.kind, to: resized)
            }
            .onEnded { _ in
                resizeStart = nil
                model.save()
            }
    }

    /// The editor draws the scaled controls, so a moved position is turned back
    /// into the stored position the scale is applied around.
    private func baseOrigin(_ displayOrigin: CGPoint, for frame: VirtualControlFrame) -> CGPoint {
        let factor = min(
            max(model.layout.scale, VirtualControllerLayout.minimumScale),
            VirtualControllerLayout.maximumScale
        )
        let displayWidth = min(frame.width * factor, 0.4)
        let displayHeight = min(frame.height * factor, 0.5)

        return CGPoint(
            x: displayOrigin.x - (frame.width - displayWidth) / 2,
            y: displayOrigin.y - (frame.height - displayHeight) / 2
        )
    }

    // MARK: - Presets

    /// The layouts saved under a name, ready to be put on another console. A list
    /// with nothing in it says so rather than showing a preset nobody saved.
    private var presetsCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("PRESETS")
                .font(Typography.micro)
                .tracking(1.5)
                .foregroundStyle(Palette.textSecondary)

            if model.savedPresets.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text(VirtualControllerPreset.emptyNote)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Palette.textPrimary)

                    Text(VirtualControllerPreset.emptyMessage)
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                ForEach(model.savedPresets) { preset in
                    presetRow(preset)
                }
            }

            Button {
                presetName = ""
                showingNamePrompt = true
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "square.and.arrow.down")
                        .font(.system(size: 15, weight: .bold))
                    Text("Save this layout as a preset")
                }
            }
            .buttonStyle(SecondaryActionButtonStyle())
            .padding(.top, 2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 18, cornerRadius: 24)
    }

    private func presetRow(_ preset: VirtualControllerPreset) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(preset.name)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Palette.textPrimary)
                    .lineLimit(1)

                Text(preset.detailLabel)
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.textTertiary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }

            Spacer(minLength: 8)

            Button {
                model.apply(preset)
                selected = nil
            } label: {
                Text("Apply")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Palette.accent)
                    .padding(.horizontal, 13)
                    .padding(.vertical, 6)
                    .background(
                        Capsule(style: .continuous)
                            .fill(Palette.accent.opacity(0.14))
                    )
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(Palette.accent.opacity(0.35), lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Apply \(preset.name) to this console")

            Button {
                presetToDelete = preset
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Palette.textSecondary)
                    .frame(width: 32, height: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Delete \(preset.name)")
        }
        .accessibilityElement(children: .contain)
    }

    private var deletePromptBinding: Binding<Bool> {
        Binding(
            get: { presetToDelete != nil },
            set: { isPresented in
                if !isPresented {
                    presetToDelete = nil
                }
            }
        )
    }

    // MARK: - Settings

    private var sliders: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Opacity")
                        .font(.system(size: 15))
                        .foregroundStyle(Palette.textSecondary)
                    Spacer()
                    Text("\(Int((model.layout.opacity * 100).rounded()))%")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Palette.accent)
                }
                Slider(
                    value: Binding(
                        get: { model.layout.opacity },
                        set: { value in model.setOpacity(value) }
                    ),
                    in: VirtualControllerLayout.minimumOpacity...VirtualControllerLayout.maximumOpacity
                )
                .tint(Palette.accent)
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Scale")
                        .font(.system(size: 15))
                        .foregroundStyle(Palette.textSecondary)
                    Spacer()
                    Text("\(Int((model.layout.scale * 100).rounded()))%")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Palette.accent)
                }
                Slider(
                    value: Binding(
                        get: { model.layout.scale },
                        set: { value in model.setScale(value) }
                    ),
                    in: VirtualControllerLayout.minimumScale...VirtualControllerLayout.maximumScale
                )
                .tint(Palette.accent)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 18, cornerRadius: 24)
    }

    private var mirrorRow: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(
                isOn: Binding(
                    get: { model.layout.isLeftHanded },
                    set: { value in model.setLeftHanded(value) }
                )
            ) {
                Text("Left-handed layout")
                    .font(.system(size: 15))
                    .foregroundStyle(Palette.textPrimary)
            }
            .tint(Palette.accent)

            Text("Mirrors every control across the middle, so the sticks sit under your other thumbs.")
                .font(.system(size: 12))
                .foregroundStyle(Palette.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 18, cornerRadius: 24)
    }

    private var resetButton: some View {
        Button {
            model.setLeftHanded(model.layout.isLeftHanded)
            selected = nil
        } label: {
            Text("Reset to default layout")
        }
        .buttonStyle(SecondaryActionButtonStyle())
    }

    private var inputNote: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(model.isInputDelivered ? "The pad sends input to the console." : "The pad stays on this iPhone.")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Palette.textSecondary)
            Text(
                model.isInputDelivered
                    ? "Every control you press is sent to the console as it is reported."
                    : "No transport is linked into this build, so a press is turned into input and then nothing is sent. The layout, the presses and the stick positions are all real."
            )
            .font(.system(size: 12))
            .foregroundStyle(Palette.textTertiary)
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 2)
    }
}

#Preview {
    VirtualControllerEditorView(
        model: VirtualControllerViewModel(consoleID: UUID())
    )
    .preferredColorScheme(.dark)
}
