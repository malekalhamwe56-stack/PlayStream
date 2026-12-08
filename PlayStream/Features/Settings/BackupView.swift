//
//  BackupView.swift
//  PlayStream
//

import SwiftUI
import UniformTypeIdentifiers

/// Moves the app's own data to another iPhone, and reads it back.
///
/// The file can be shared, so it holds only what a person could read themselves:
/// the consoles, the session history and the settings. A pairing key is never
/// written to it.
struct BackupView: View {
    @Environment(\.dismiss) private var dismiss

    @State private var exportedFile: URL?
    @State private var plan: PlayStreamBackup.Plan?
    @State private var errorText: String?
    @State private var isShowingImporter = false
    @State private var importedMessage: String?

    private let service: BackupService

    init(service: BackupService = AppServices.live.backup) {
        self.service = service
    }

    var body: some View {
        ZStack {
            AppBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    explanationCard
                    contentCard
                    exportSection
                    restoreSection
                    if let plan {
                        importCard(plan)
                    }
                    if let errorText {
                        messageCard(icon: "exclamationmark.circle", text: errorText, tint: Palette.danger)
                    }
                    if let importedMessage {
                        messageCard(icon: "checkmark.circle", text: importedMessage, tint: Palette.accent)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
            .scrollIndicators(.hidden)
        }
        .navigationTitle("Back up")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button("Remove the exported file", role: .destructive) {
                        removeExport()
                    }
                    .disabled(exportedFile == nil)
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Palette.textSecondary)
                }
                .accessibilityLabel("More")
            }
        }
        .fileImporter(
            isPresented: $isShowingImporter,
            allowedContentTypes: [.json],
            allowsMultipleSelection: false
        ) { result in
            readFile(result)
        }
    }

    // MARK: - What the file is

    private var explanationCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("One file, no secrets")
                .font(.system(size: 19, weight: .bold))
                .foregroundStyle(Palette.textPrimary)

            Text("The file holds your consoles, your session history and your settings. Pairing keys stay in this iPhone's Keychain and are never written to it.")
                .font(Typography.body)
                .foregroundStyle(Palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 18, cornerRadius: 24)
    }

    private var contentCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("THIS IPHONE")
                .font(Typography.micro)
                .tracking(1.5)
                .foregroundStyle(Palette.textSecondary)

            row(icon: "gamecontroller", label: "Consoles", value: "\(service.consoleCount)")
            DividerLine()
            row(icon: "clock", label: "Sessions", value: "\(service.sessionCount)")
            DividerLine()
            row(icon: "gearshape", label: "Settings", value: "\(service.settingsGroupCount) groups")
            DividerLine()
            row(
                icon: "key",
                label: "Pairing keys",
                value: "not included",
                valueTint: Palette.textSecondary
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 18, cornerRadius: 24)
    }

    private func row(
        icon: String,
        label: String,
        value: String,
        valueTint: Color = Palette.textPrimary
    ) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 17, weight: .regular))
                .foregroundStyle(Palette.textSecondary)
                .frame(width: 26)

            Text(label)
                .font(.system(size: 16))
                .foregroundStyle(Palette.textSecondary)

            Spacer(minLength: 12)

            Text(value)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(valueTint)
                .lineLimit(1)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: - Export

    private var exportSection: some View {
        VStack(spacing: 8) {
            if let exportedFile {
                ShareLink(item: exportedFile) {
                    HStack(spacing: 10) {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 17, weight: .semibold))
                        Text("Export a backup")
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(PrimaryActionButtonStyle())
            } else {
                Button {
                    exportBackup()
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 17, weight: .semibold))
                        Text("Export a backup")
                    }
                }
                .buttonStyle(PrimaryActionButtonStyle())
            }

            Text("Opens the iOS share sheet.")
                .font(.system(size: 11))
                .foregroundStyle(Palette.textTertiary)
        }
    }

    private func exportBackup() {
        errorText = nil
        importedMessage = nil

        do {
            exportedFile = try service.exportFile()
        } catch {
            errorText = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }

    private func removeExport() {
        guard let exportedFile else { return }
        try? FileManager.default.removeItem(at: exportedFile)
        self.exportedFile = nil
        importedMessage = "The exported file was removed from this iPhone."
    }

    // MARK: - Restore

    private var restoreSection: some View {
        VStack(spacing: 8) {
            Button {
                errorText = nil
                importedMessage = nil
                isShowingImporter = true
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "folder")
                        .font(.system(size: 16, weight: .semibold))
                    Text("Restore from a file")
                }
            }
            .buttonStyle(SecondaryActionButtonStyle())

            Text("The file is read by PlayStream and nothing is sent anywhere else.")
                .font(.system(size: 12))
                .foregroundStyle(Palette.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func readFile(_ result: Result<[URL], Error>) {
        errorText = nil
        importedMessage = nil

        do {
            guard let url = try result.get().first else { return }
            let accessed = url.startAccessingSecurityScopedResource()
            defer {
                if accessed { url.stopAccessingSecurityScopedResource() }
            }

            let data = try Data(contentsOf: url)
            plan = try service.plan(from: data)
        } catch {
            plan = nil
            errorText = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }

    /// What the file holds, and the choice between merging and replacing.
    private func importCard(_ plan: PlayStreamBackup.Plan) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("THIS FILE")
                .font(Typography.micro)
                .tracking(1.5)
                .foregroundStyle(Palette.textSecondary)

            row(icon: "gamecontroller", label: "Consoles in the file", value: "\(plan.backup.consoles.count)")
            DividerLine()
            row(icon: "clock", label: "Sessions in the file", value: "\(plan.backup.sessions.count)")
            DividerLine()
            row(
                icon: "plus.circle",
                label: "New here",
                value: plan.summary,
                valueTint: Palette.accent
            )

            if plan.consolesAlreadySaved > 0 {
                Text("\(plan.consolesAlreadySaved) of them are already saved on this iPhone and would keep the names and the pairing they have.")
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(spacing: 10) {
                Button {
                    service.merge(plan)
                    finishImport(with: "Merged. Everything this iPhone already had is still here.")
                } label: {
                    Text("Merge")
                }
                .buttonStyle(PrimaryActionButtonStyle())

                Button {
                    service.replace(plan)
                    finishImport(with: "Replaced. The consoles and the history now come from the file. Pairing was left alone, so a restored console has to be paired again.")
                } label: {
                    Text("Replace everything")
                }
                .buttonStyle(SecondaryActionButtonStyle(tint: Palette.danger))

                Button("Cancel") {
                    self.plan = nil
                }
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Palette.textSecondary)
            }
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 18, cornerRadius: 24)
    }

    private func finishImport(with message: String) {
        plan = nil
        importedMessage = message
    }

    private func messageCard(icon: String, text: String, tint: Color) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(tint)
            Text(text)
                .font(.system(size: 13))
                .foregroundStyle(Palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 16, cornerRadius: 20)
    }
}

#Preview {
    NavigationStack {
        BackupView()
    }
    .preferredColorScheme(.dark)
}
