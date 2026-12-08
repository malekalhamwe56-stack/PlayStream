//
//  OnboardingView.swift
//  PlayStream
//

import SwiftUI

struct OnboardingView: View {
    var onFinish: () -> Void

    @State private var page = 0
    @State private var isRequesting = false

    private let pageCount = 3

    var body: some View {
        ZStack {
            AppBackground()

            VStack(spacing: 0) {
                HStack {
                    Spacer()
                    if page < pageCount - 1 {
                        Button("Skip") { onFinish() }
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Palette.textSecondary)
                    }
                }
                .frame(height: 44)
                .padding(.horizontal, 20)

                TabView(selection: $page) {
                    introductionPage.tag(0)
                    independencePage.tag(1)
                    networkPage.tag(2)
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .animation(.easeInOut(duration: 0.3), value: page)

                pageIndicator
                    .padding(.bottom, 24)

                actionButton
                    .padding(.horizontal, 24)
                    .padding(.bottom, 12)
            }
        }
    }

    private var introductionPage: some View {
        OnboardingPage(
            content: AnyView(
                VStack(spacing: 18) {
                    AppMark(size: 76)
                    Text("Your console, on your phone")
                        .font(.system(size: 28, weight: .bold))
                        .tracking(-0.6)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(Palette.textPrimary)
                }
            ),

            message: "PlayStream finds the PlayStation consoles on your Wi-Fi and gets you ready to stream to this iPhone, with a controller layout built for touch.",
            footnote: AppServices.live.streamEngine.capability.isAvailable
                ? "Pair a console once with your PSN account ID and its code, then play it from this iPhone."
                : "Streaming itself is not part of this build yet: this milestone adds discovery and your console library."
        )
    }

    private var independencePage: some View {
        OnboardingPage(
            content: AnyView(
                VStack(spacing: 18) {
                    Image(systemName: "shield.lefthalf.filled")
                        .font(.system(size: 42, weight: .regular))
                        .foregroundStyle(Palette.accent)
                    Text("Independent by design")
                        .font(.system(size: 28, weight: .bold))
                        .tracking(-0.6)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(Palette.textPrimary)
                }
            ),

            message: "PlayStream is an independent third-party app. It is not affiliated with, endorsed by or sponsored by Sony Interactive Entertainment.",
            footnote: "PlayStation is a trademark of Sony Interactive Entertainment Inc. PlayStream is not an official Sony app."
        )
    }

    private var networkPage: some View {
        OnboardingPage(
            content: AnyView(
                VStack(spacing: 18) {
                    Image(systemName: "wifi")
                        .font(.system(size: 42, weight: .regular))
                        .foregroundStyle(Palette.accent)
                    Text("Local network access")
                        .font(.system(size: 28, weight: .bold))
                        .tracking(-0.6)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(Palette.textPrimary)
                }
            ),

            message: "To find a console, PlayStream sends a standard SSDP discovery request on the network your iPhone is on. iOS asks for local network permission the first time it scans.",
            footnote: "Nothing is sent outside your network, and no account of yours is used."
        )
    }

    private var pageIndicator: some View {
        HStack(spacing: 8) {
            ForEach(0..<pageCount, id: \.self) { index in
                Capsule(style: .continuous)
                    .fill(index == page ? Palette.accent : Palette.border)
                    .frame(width: index == page ? 22 : 8, height: 8)
                    .animation(.easeInOut(duration: 0.25), value: page)
            }
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var actionButton: some View {
        if page == pageCount - 1 {
            Button {
                requestLocalNetworkAccess()
            } label: {
                if isRequesting {
                    HStack(spacing: 10) {
                        ProgressView()
                            .tint(Palette.textPrimary)
                        Text("Looking for your console")
                    }
                } else {
                    Text("Turn on console discovery")
                }
            }
            .buttonStyle(PrimaryActionButtonStyle(isEnabled: !isRequesting))
            .disabled(isRequesting)
        } else {
            Button {
                withAnimation(.easeInOut(duration: 0.3)) {
                    page = min(page + 1, pageCount - 1)
                }
            } label: {
                Text("Continue")
            }
            .buttonStyle(PrimaryActionButtonStyle())
        }
    }

    /// Runs one short search so iOS can show its local network prompt, then
    /// finishes onboarding. The result of this search is thrown away: the
    /// dashboard runs its own scan and shows what it found.
    private func requestLocalNetworkAccess() {
        guard !isRequesting else { return }
        isRequesting = true
        Task {
            _ = await AppServices.live.discovery.scan(duration: 3)
            isRequesting = false
            onFinish()
        }
    }
}

struct OnboardingPage: View {
    var content: AnyView
    var message: String
    var footnote: String

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 12)
            content
            Text(message)
                .font(.system(size: 17))
                .foregroundStyle(Palette.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 22)
            Spacer(minLength: 12)
            Text(footnote)
                .font(.system(size: 12))
                .foregroundStyle(Palette.textTertiary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 32)
    }
}

#Preview {
    OnboardingView {}
}
