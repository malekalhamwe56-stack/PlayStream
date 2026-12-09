//
//  PairingSheet.swift
//  PlayStream
//

import SwiftUI

struct PairingSheet: View {
    let consoleID: UUID

    @Environment(\.dismiss) private var dismiss

    @StateObject private var model: PairingViewModel
    @State private var showingForget = false

    init(consoleID: UUID) {
        self.consoleID = consoleID
        _model = StateObject(wrappedValue: PairingViewModel(consoleID: consoleID))
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()

                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        headerCard
                        capabilityCard
                        accountCard
                        codeCard
                        stepsCard
                        if model.credentialSummary != nil || model.pairingState.isPaired {
                            credentialCard
                        }
                        footnote
                        actionArea
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    .padding(.bottom, 28)
                }
                .scrollIndicators(.hidden)
            }
            .navigationTitle("Pairing")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                        .foregroundStyle(Palette.textSecondary)
                }
            }
            .confirmationDialog(
                "Forget this console?",
                isPresented: $showingForget,
                titleVisibility: .visible
            ) {
                Button("Forget console", role: .destructive) {
                    model.forget()
                }
                Button("Keep it", role: .cancel) {}
            } message: {
                Text("The registration saved in the Keychain for this console is deleted and the console returns to unpaired. Nothing changes on the console itself.")
            }
            .sheet(isPresented: $model.showingSignIn) {
                PSNSignInView()
            }
        }
    }

    private var headerCard: some View {
        HStack(spacing: 16) {
            ZStack {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Palette.card)
                Image(systemName: "lock.shield")
                    .font(.system(size: 24, weight: .regular))
                    .foregroundStyle(isCapabilityPositive ? Palette.accent : Palette.warning)
            }
            .frame(width: 68, height: 68)
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(Palette.border, lineWidth: 1)
            )

            VStack(alignment: .leading, spacing: 4) {
                Text(model.console?.name ?? "This console")
                    .font(.system(size: 22, weight: .bold))
                    .tracking(-0.5)
                    .foregroundStyle(Palette.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(model.console?.addressLabel ?? "No longer saved on this iPhone")
                    .font(.system(size: 14))
                    .foregroundStyle(Palette.textSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 0)
        }
    }

    private var capabilityCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 9) {
                Image(systemName: isCapabilityPositive ? "checkmark.seal" : "exclamationmark.triangle")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(isCapabilityPositive ? Palette.accent : Palette.warning)

                Text(model.capability.headline)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Palette.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Text(model.capability.summary)
                .font(Typography.body)
                .foregroundStyle(Palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            if !model.capability.reasons.isEmpty {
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
                .padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 18, cornerRadius: 24)
    }

    // MARK: - Account and code

    /// The account the handshake registers against, with the way to sign in.
    private var accountCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("PLAYSTATION NETWORK")
                .font(Typography.micro)
                .tracking(1.5)
                .foregroundStyle(Palette.textSecondary)

            HStack(alignment: .top, spacing: 9) {
                Image(systemName: model.isSignedIn ? "checkmark.seal.fill" : "person.badge.key")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(model.isSignedIn ? Palette.accent : Palette.warning)
                    .padding(.top, 1)

                Text(model.accountSummary)
                    .font(.system(size: 14))
                    .foregroundStyle(Palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Text("chiaki-ng's registration handshake needs the account identifier Sony issues. PlayStream keeps only that, in the Keychain, and sends it nowhere but this console's registration.")
                .font(.system(size: 12))
                .foregroundStyle(Palette.textTertiary)
                .fixedSize(horizontal: false, vertical: true)

            Button {
                model.showingSignIn = true
            } label: {
                Text(model.isSignedIn ? "Sign in with another account" : "Sign in to PlayStation Network")
            }
            .buttonStyle(SecondaryActionButtonStyle())
            .disabled(model.isRunning)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 18, cornerRadius: 24)
    }

    /// The eight digits, typed as the console shows them.
    private var codeCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("THE CODE ON YOUR CONSOLE")
                .font(Typography.micro)
                .tracking(1.5)
                .foregroundStyle(Palette.textSecondary)

            Text("On \(model.console?.name ?? "the console"): Settings › System › Remote Play › Link Device. It shows eight digits while it waits.")
                .font(Typography.body)
                .foregroundStyle(Palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            TextField("12345678", text: $model.code)
                .font(.system(size: 26, weight: .bold, design: .monospaced))
                .tracking(6)
                .foregroundStyle(Palette.textPrimary)
                .keyboardType(.numberPad)
                .multilineTextAlignment(.center)
                .padding(.vertical, 14)
                .frame(maxWidth: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Palette.well)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(Palette.border, lineWidth: 1)
                )
                .disabled(!model.isAvailable || model.isRunning)
                .onChange(of: model.code) { value in
                    let digits = String(value.filter(\.isNumber).prefix(8))
                    if digits != model.code {
                        model.code = digits
                    }
                }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 18, cornerRadius: 24)
    }

    private var stepsCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("PAIRING STEPS")
                .font(Typography.micro)
                .tracking(1.5)
                .foregroundStyle(Palette.textSecondary)

            if model.stepStates.isEmpty {
                Text("No pairing step can run in this build, so none is listed. PlayStream does not invent the steps a console expects.")
                    .font(Typography.body)
                    .foregroundStyle(Palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ForEach(model.stepStates) { stepState in
                    stepRow(stepState)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 18, cornerRadius: 24)
    }

    private func stepRow(_ stepState: PairingStepState) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: 10) {
                stepGlyph(for: stepState.status)
                    .frame(width: 20, height: 20)

                Text(stepState.step.title)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(stepState.status == .pending ? Palette.textSecondary : Palette.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: 8)
            }

            if let detail = stepDetail(for: stepState.status) {
                Text(detail)
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, 30)
            }
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func stepGlyph(for status: PairingStepStatus) -> some View {
        switch status {
        case .pending:
            Circle()
                .strokeBorder(Palette.textTertiary, lineWidth: 1.5)
        case .running:
            ProgressView()
                .tint(Palette.accent)
        case .succeeded:
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 16))
                .foregroundStyle(Palette.accent)
        case .failed:
            Image(systemName: "xmark.circle.fill")
                .font(.system(size: 16))
                .foregroundStyle(Palette.danger)
        case .skipped:
            Image(systemName: "minus.circle")
                .font(.system(size: 16))
                .foregroundStyle(Palette.textTertiary)
        }
    }

    private func stepDetail(for status: PairingStepStatus) -> String? {
        switch status {
        case .failed(let message), .skipped(let message):
            return message
        case .pending, .running, .succeeded:
            return nil
        }
    }

    private var credentialCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("SAVED REGISTRATION")
                .font(Typography.micro)
                .tracking(1.5)
                .foregroundStyle(Palette.textSecondary)

            Text(model.credentialSummary ?? "No registration is saved for this console.")
                .font(Typography.body)
                .foregroundStyle(Palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            if model.pairingState.isPaired {
                InfoRow(label: "Stored in", value: "Keychain · this device only")
            }

            Button {
                showingForget = true
            } label: {
                Text("Forget console")
            }
            .buttonStyle(SecondaryActionButtonStyle(tint: Palette.danger))
            .padding(.top, 2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 18, cornerRadius: 24)
    }

    private var footnote: some View {
        Text("PlayStream keeps a registration only in this iPhone's Keychain. It never writes one to a preference file, a backup or a log.")
            .font(.system(size: 12))
            .foregroundStyle(Palette.textTertiary)
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private var actionArea: some View {
        switch model.phase {
        case .running:
            HStack(spacing: 10) {
                ProgressView()
                    .tint(Palette.textPrimary)
                Text("Pairing")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Palette.textSecondary)
            }
            .frame(maxWidth: .infinity)
        case .failed(let message):
            VStack(spacing: 10) {
                Text(message)
                    .font(.system(size: 13))
                    .foregroundStyle(Palette.danger)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Button {
                    Task { await model.start() }
                } label: {
                    Text("Try pairing again")
                }
                .buttonStyle(SecondaryActionButtonStyle())
                .disabled(!model.canStart)
            }
        default:
            if model.isAvailable {
                VStack(spacing: 10) {
                    Button {
                        Task { await model.start() }
                    } label: {
                        Text(model.phase == .finished ? "Paired" : "Pair this console")
                    }
                    .buttonStyle(PrimaryActionButtonStyle(isEnabled: model.canStart && model.phase != .finished))
                    .disabled(!model.canStart || model.phase == .finished)

                    Text(readinessHint)
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.textTertiary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                Button("Close") { dismiss() }
                    .buttonStyle(SecondaryActionButtonStyle())
            }
        }
    }

    /// What is still missing before a pairing can start, in one line.
    private var readinessHint: String {
        if !model.isSignedIn {
            return "Sign in above first: the handshake has no account to register with otherwise."
        }
        if !model.isCodeComplete {
            return "Type the eight digits the console shows to start."
        }
        return "The code is sent to \(model.console?.name ?? "the console") only, and nothing is stored unless it accepts it."
    }

    private var isCapabilityPositive: Bool {
        model.capability.isAvailable
    }
}

#Preview {
    PairingSheet(consoleID: UUID())
        .environmentObject(AppServices.live.consoles)
        .environmentObject(AppServices.live.pairing)
        .environmentObject(AppServices.live.psn)
        .preferredColorScheme(.dark)
}
