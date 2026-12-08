//
//  AboutView.swift
//  PlayStream
//

import SwiftUI
import UIKit

struct AboutView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()

                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        header
                        statusCard
                        disclaimerCard
                        linksCard
                        supportCard
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    .padding(.bottom, 28)
                }
                .scrollIndicators(.hidden)
            }
            .navigationTitle("About")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                        .foregroundStyle(Palette.textSecondary)
                }
            }
        }
    }

    private var header: some View {
        HStack(spacing: 16) {
            AppMark(size: 62)

            VStack(alignment: .leading, spacing: 4) {
                Text("PlayStream")
                    .font(.system(size: 24, weight: .bold))
                    .tracking(-0.6)
                    .foregroundStyle(Palette.textPrimary)
                Text("Version \(Self.versionLabel)")
                    .font(.system(size: 14))
                    .foregroundStyle(Palette.textSecondary)
            }

            Spacer(minLength: 0)
        }
    }

    private var statusCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("WHAT THIS BUILD DOES")
                .font(Typography.micro)
                .tracking(1.5)
                .foregroundStyle(Palette.textSecondary)

            InfoRow(label: "Console discovery", value: "Working")
            DividerLine()
            InfoRow(label: "Console library", value: "Working")
            DividerLine()
            InfoRow(label: "Stream quality and audio", value: "Working, once a stream runs")
            DividerLine()
            InfoRow(
                label: "Pairing",
                value: engineIsLinked ? "Account ID and console code" : "Engine not in this build",
                valueTint: engineIsLinked ? Palette.accent : Palette.textSecondary
            )
            DividerLine()
            InfoRow(
                label: "Streaming",
                value: engineLabel,
                valueTint: engineIsLinked ? Palette.accent : Palette.textSecondary
            )

            Text(engineNote)
                .font(.system(size: 12))
                .foregroundStyle(Palette.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 18, cornerRadius: 24)
    }

    private var engineIsLinked: Bool {
        AppServices.live.streamEngine.capability.isAvailable
    }

    private var engineLabel: String {
        engineIsLinked ? "chiaki-ng linked" : "Engine not in this build"
    }

    private var engineNote: String {
        engineIsLinked
            ? "PlayStream streams through chiaki-ng, the open-source PlayStation Remote Play engine. Pair a console with your PSN account ID and the code the console shows."
            : "This build was made without the chiaki-ng engine library, so streaming reports that plainly rather than pretending to reach a console."
    }

    private var disclaimerCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "shield.lefthalf.filled")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Palette.accent)
                Text("Independent by design")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Palette.textPrimary)
            }

            Text("PlayStream is an independent third-party app. It is not affiliated with, endorsed by or sponsored by Sony Interactive Entertainment. PlayStation is a trademark of Sony Interactive Entertainment Inc.")
                .font(.system(size: 12))
                .foregroundStyle(Palette.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 18, cornerRadius: 24)
    }

    private var linksCard: some View {
        settingsCard(title: "LEGAL") {
            NavigationLink {
                PrivacyPolicyView()
            } label: {
                linkRow(title: "Privacy policy", subtitle: "What is kept on this iPhone")
            }
            .buttonStyle(.plain)

            DividerLine()

            NavigationLink {
                LicensesView()
            } label: {
                linkRow(title: "Open-source licences", subtitle: "What PlayStream uses")
            }
            .buttonStyle(.plain)

            DividerLine()

            NavigationLink {
                ManifestView()
            } label: {
                linkRow(title: "Source of this build", subtitle: "What this app is made of")
            }
            .buttonStyle(.plain)
        }
    }

    private var supportCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("SUPPORT")
                .font(Typography.micro)
                .tracking(1.5)
                .foregroundStyle(Palette.textSecondary)

            if let url = SupportContact.mailtoURL, let email = SupportContact.email {
                Link(destination: url) {
                    HStack(spacing: 10) {
                        Image(systemName: "envelope")
                            .font(.system(size: 15, weight: .semibold))
                        Text(email)
                            .font(.system(size: 16, weight: .semibold))
                    }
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
            } else {
                Text(SupportContact.missingAddressNote)
                    .font(Typography.body)
                    .foregroundStyle(Palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 18, cornerRadius: 24)
    }

    private func linkRow(title: String, subtitle: String) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Palette.textPrimary)
                Text(subtitle)
                    .font(.system(size: 13))
                    .foregroundStyle(Palette.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Palette.textTertiary)
        }
        .padding(.vertical, 4)
    }

    private func settingsCard<Content: View>(
        title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(Typography.micro)
                .tracking(1.5)
                .foregroundStyle(Palette.textSecondary)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 18, cornerRadius: 24)
    }

    private static var versionLabel: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(version) (\(build))"
    }
}

struct PrivacyPolicyView: View {
    var body: some View {
        ZStack {
            AppBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    section(
                        title: PrivacyPolicy.headline,
                        body: PrivacyPolicy.sharing
                    )

                    listSection(title: "KEPT ON THIS IPHONE", items: PrivacyPolicy.storedOnDevice)
                    listSection(title: "NOT KEPT", items: PrivacyPolicy.notStored)

                    section(title: "Deleting it", body: PrivacyPolicy.deleting)
                    section(title: "No tracking", body: PrivacyPolicy.contactNote)
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
            .scrollIndicators(.hidden)
        }
        .navigationTitle("Privacy")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func section(title: String, body: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Palette.textPrimary)
            Text(body)
                .font(Typography.body)
                .foregroundStyle(Palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 18, cornerRadius: 24)
    }

    private func listSection(title: String, items: [String]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(Typography.micro)
                .tracking(1.5)
                .foregroundStyle(Palette.textSecondary)

            ForEach(items, id: \.self) { item in
                HStack(alignment: .top, spacing: 8) {
                    Circle()
                        .fill(Palette.accent.opacity(0.8))
                        .frame(width: 4, height: 4)
                        .padding(.top, 7)
                    Text(item)
                        .font(.system(size: 13))
                        .foregroundStyle(Palette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 18, cornerRadius: 24)
    }
}

struct LicensesView: View {
    var body: some View {
        ZStack {
            AppBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text(Licenses.headline)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Palette.textPrimary)

                    ForEach(Licenses.entries) { entry in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(entry.name)
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(Palette.textPrimary)
                            Text(entry.note)
                                .font(.system(size: 13))
                                .foregroundStyle(Palette.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .cardSurface(padding: 18, cornerRadius: 24)
                    }

                    Text(Licenses.streamingEngineNote)
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
            .scrollIndicators(.hidden)
        }
        .navigationTitle("Licences")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct ManifestView: View {
        var body: some View {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    section(title: "WHAT THIS APP IS", body: sectionText("app"))
                    section(title: "LICENCE", body: sectionText("licence"))
                    section(title: "THIRD PARTY", body: sectionText("third"))
                    section(title: "WHAT A BUILD NEEDS", body: sectionText("build"))
                    section(title: "WHERE THE FILES LIVE", body: sectionText("files"))
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
            .scrollIndicators(.hidden)
        }

        private func section(title: String, body: String) -> some View {
            VStack(alignment: .leading, spacing: 8) {
                Text(title)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Palette.textPrimary)
                Text(body)
                    .font(Typography.body)
                    .foregroundStyle(Palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardSurface(padding: 18, cornerRadius: 24)
        }

        private func sectionText(_ key: String) -> String {
            switch key {
            case "app":
                return "PlayStream is a SwiftUI app for iPhone and iPad. It keeps the consoles you save, finds them on your network, remembers every session you stream, and shows how the link behaved — entirely from the records on this iPhone."
            case "licence":
                return "PlayStream is licensed under the GNU Affero General Public License v3.0 only (AGPL-3.0-only). The full text is in LICENSE at the top of the project. A build handed to someone else has to carry its source, or a written offer of it, under the same licence."
            case "third":
                return "It links chiaki-ng, the open-source PlayStation Remote Play engine (AGPL-3.0-only), built through iPlay5's ChiakiKit target, plus Mbed TLS, Opus, nanopb, Jerasure and GF-Complete. Each licence is listed in THIRD-PARTY-NOTICES.md."
            case "build":
                return "The app itself builds with Xcode. Streaming needs chiaki-ng built for iOS as ChiakiKit.xcframework: run Scripts/build-engine.sh, then add it to the PlayStream target once. Without it the app still runs and its streaming screens say so plainly."
            case "files":
                return "The app is PlayStream.xcodeproj, its screens under Features/, its models under Models/, its stores under Services/, its widget under PlayStreamWidgetExtension/, and its tests under PlayStreamTests/."
            default:
                return ""
            }
        }
    }

#Preview {
    AboutView()
        .preferredColorScheme(.dark)
}
