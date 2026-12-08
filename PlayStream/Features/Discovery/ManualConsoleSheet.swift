//
//  ManualConsoleSheet.swift
//  PlayStream
//

import SwiftUI
import UIKit

struct ManualConsoleSheet: View {
    @EnvironmentObject private var consoleStore: ConsoleStore
    @Environment(\.dismiss) private var dismiss

    @State private var address = ""
    @State private var port = String(ConsoleProfile.defaultRemotePlayPort)
    @State private var name = ""
    @State private var errorText: String?
    @State private var checkText: String?
    @State private var isChecking = false

    private let inspector = NetworkInspector()

    /// Where the address points from here: on this network, or the long way round.
    private var detectedRoute: ConsoleRoute {
        let trimmed = address.trimmingCharacters(in: .whitespaces)
        guard NetworkAddress.isValidIPv4(trimmed) else { return .unknown }
        return inspector.route(to: trimmed)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()

                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        Text("Enter the address of a console on your network. PlayStream checks it before saving so you know whether it answers.")
                            .font(Typography.body)
                            .foregroundStyle(Palette.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)

                        field(
                            label: "IP ADDRESS",
                            placeholder: "192.168.1.42",
                            text: $address,
                            keyboard: .numbersAndPunctuation
                        )

                        field(
                            label: "REMOTE PLAY PORT",
                            placeholder: "9295",
                            text: $port,
                            keyboard: .numberPad
                        )

                        field(
                            label: "NAME (OPTIONAL)",
                            placeholder: "Living room console",
                            text: $name,
                            keyboard: .default
                        )

                        if detectedRoute != .unknown {
                            routeRow
                        }

                        if let errorText {
                            messageRow(icon: "exclamationmark.circle", text: errorText, tint: Palette.danger)
                        }

                        if let checkText {
                            messageRow(icon: "checkmark.circle", text: checkText, tint: Palette.textSecondary)
                        }

                        VStack(spacing: 10) {
                            Button {
                                addConsole()
                            } label: {
                                Text("Add console")
                            }
                            .buttonStyle(PrimaryActionButtonStyle())

                            Button {
                                Task { await checkConnection() }
                            } label: {
                                if isChecking {
                                    HStack(spacing: 10) {
                                        ProgressView()
                                            .tint(Palette.textPrimary)
                                        Text("Checking")
                                    }
                                } else {
                                    Text("Check connection")
                                }
                            }
                            .buttonStyle(SecondaryActionButtonStyle())
                            .disabled(isChecking)
                        }
                        .padding(.top, 6)
                    }
                    .padding(20)
                }
                .scrollIndicators(.hidden)
            }
            .navigationTitle("Add a console")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .foregroundStyle(Palette.textSecondary)
                }
            }
        }
    }

    /// Which way round the address is reached, and what that means here.
    private var routeRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: detectedRoute == .remoteNetwork ? "globe" : "house.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(detectedRoute == .remoteNetwork ? Palette.warning : Palette.accent)
                Text(detectedRoute == .remoteNetwork ? "Reached over the internet" : "On this network")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Palette.textPrimary)
            }

            if detectedRoute == .remoteNetwork {
                Text(RemoteConnectionNotice.text)
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Palette.well)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Palette.border, lineWidth: 1)
        )
    }

    private func field(
        label: String,
        placeholder: String,
        text: Binding<String>,
        keyboard: UIKeyboardType
    ) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(label)
                .font(Typography.micro)
                .tracking(1.5)
                .foregroundStyle(Palette.textSecondary)

            TextField(placeholder, text: text)
                .keyboardType(keyboard)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(Palette.textPrimary)
                .padding(.horizontal, 14)
                .padding(.vertical, 14)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Palette.well)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(Palette.border, lineWidth: 1)
                )
        }
    }

    private func messageRow(icon: String, text: String, tint: Color) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(tint)
            Text(text)
                .font(.system(size: 13))
                .foregroundStyle(Palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func validatedEntry() -> (host: String, port: UInt16)? {
        errorText = nil
        checkText = nil

        let host = address.trimmingCharacters(in: .whitespaces)
        guard NetworkAddress.isValidIPv4(host) else {
            errorText = "Enter an IPv4 address, such as 192.168.1.42."
            return nil
        }
        guard let portValue = UInt16(port.trimmingCharacters(in: .whitespaces)), portValue > 0 else {
            errorText = "Enter the Remote Play port. It is 9295 unless you changed it."
            return nil
        }
        return (host, portValue)
    }

    private func addConsole() {
        guard let entry = validatedEntry() else { return }
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        consoleStore.add(
            ConsoleProfile(
                name: trimmedName.isEmpty ? "PlayStation console" : trimmedName,
                model: .unknown,
                host: entry.host,
                remotePlayPort: entry.port
            )
        )
        dismiss()
    }

    private func checkConnection() async {
        guard let entry = validatedEntry() else { return }
        isChecking = true
        let result = await AppServices.live.probe.probe(
            host: entry.host,
            port: entry.port,
            timeout: 4
        )
        isChecking = false

        if result.isReachable, let latency = result.latency {
            checkText = "The console answered in \(Int((latency * 1000).rounded())) ms."
        } else {
            checkText = result.failureReason ?? "The console did not answer."
        }
    }
}

#Preview {
    ManualConsoleSheet()
        .environmentObject(AppServices.live.consoles)
        .preferredColorScheme(.dark)
}
