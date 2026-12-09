//
//  PSNSignInView.swift
//  PlayStream
//

import SwiftUI
import WebKit

/// Sony's own sign-in page, shown in the app: the password is typed there and
/// never reaches PlayStream, which keeps only the account identifier the
/// registration handshake needs.
struct PSNSignInView: View {
    @EnvironmentObject private var psn: PSNAccountService
    @Environment(\.dismiss) private var dismiss

    @State private var pastedLink = ""
    @State private var failure: String?
    @State private var isSigningIn = false
    @State private var isLoading = true

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()

                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        introCard
                        webCard
                        pasteCard

                        if let failure {
                            failureCard(failure)
                        }

                        footnote
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    .padding(.bottom, 28)
                }
                .scrollIndicators(.hidden)
            }
            .navigationTitle("PlayStation Network")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                        .foregroundStyle(Palette.textSecondary)
                }
            }
        }
    }

    // MARK: - What is being asked

    private var introCard: some View {
        HStack(alignment: .top, spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Palette.card)
                Image(systemName: "person.badge.key")
                    .font(.system(size: 22, weight: .regular))
                    .foregroundStyle(Palette.accent)
            }
            .frame(width: 60, height: 60)
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Palette.border, lineWidth: 1)
            )

            VStack(alignment: .leading, spacing: 6) {
                Text("Sign in with Sony")
                    .font(.system(size: 20, weight: .bold))
                    .tracking(-0.4)
                    .foregroundStyle(Palette.textPrimary)

                Text("Sony's own page is shown below. Your password stays with Sony: PlayStream keeps only the account identifier the console's registration handshake needs, in this iPhone's Keychain.")
                    .font(Typography.body)
                    .foregroundStyle(Palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 18, cornerRadius: 24)
    }

    // MARK: - Sony's page

    private var webCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("SONY'S SIGN-IN PAGE")
                    .font(Typography.micro)
                    .tracking(1.5)
                    .foregroundStyle(Palette.textSecondary)

                Spacer(minLength: 0)

                if isSigningIn {
                    ProgressView()
                        .tint(Palette.accent)
                        .scaleEffect(0.8)
                }
            }

            PSNSignInWebView(url: PSNSignInService.signInURL) { code in
                handle(code)
            } onLoadingChange: { loading in
                isLoading = loading
            }
            .frame(height: 440)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Palette.border, lineWidth: 1)
            )
            .overlay {
                if isLoading {
                    ZStack {
                        Palette.well
                        VStack(spacing: 10) {
                            ProgressView()
                                .tint(Palette.accent)
                            Text("Opening Sony's page")
                                .font(.system(size: 12))
                                .foregroundStyle(Palette.textTertiary)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 16, cornerRadius: 24)
    }

    /// Sony's page can end somewhere the web view cannot follow, so the address
    /// it ends on can be pasted instead. It carries the same sign-in code.
    private var pasteCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("If the page cannot finish here")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Palette.textPrimary)

            Text("Open the same sign-in in Safari, then paste the address of the page it ends on. It has to be remoteplay.dl.playstation.net, the one that carries the code.")
                .font(.system(size: 12))
                .foregroundStyle(Palette.textTertiary)
                .fixedSize(horizontal: false, vertical: true)

            TextField("https://remoteplay.dl.playstation.net/…", text: $pastedLink)
                .font(.system(size: 13))
                .foregroundStyle(Palette.textPrimary)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.URL)
                .padding(12)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Palette.well)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Palette.border, lineWidth: 1)
                )

            Button {
                usePastLink()
            } label: {
                Text("Use this address")
            }
            .buttonStyle(SecondaryActionButtonStyle())
            .disabled(isSigningIn || pastedLink.trimmingCharacters(in: .whitespaces).isEmpty)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 18, cornerRadius: 24)
    }

    private func failureCard(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Palette.warning)
                .padding(.top, 1)

            Text(message)
                .font(.system(size: 13))
                .foregroundStyle(Palette.danger)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 16, cornerRadius: 20)
    }

    private var footnote: some View {
        Text("Nothing was stored until Sony's sign-in finished, and the account identifier is written to the Keychain with the same protection as a console's registration key.")
            .font(.system(size: 12))
            .foregroundStyle(Palette.textTertiary)
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: - Finishing

    private func usePastLink() {
        guard let code = PSNSignInService.code(fromLink: pastedLink) else {
            failure = PSNSignInError.noCodeInLink.errorDescription
            return
        }
        handle(code)
    }

    private func handle(_ code: String) {
        guard !isSigningIn else { return }
        Task { await finish(with: code) }
    }

    private func finish(with code: String) async {
        isSigningIn = true
        failure = nil
        defer { isSigningIn = false }

        do {
            try await psn.signIn(code: code)
            dismiss()
        } catch {
            failure = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }
}

/// Sony's page, loaded without keeping anything of it: no cookie survives the
/// sheet, so closing it leaves nothing behind on this iPhone.
private struct PSNSignInWebView: UIViewRepresentable {
    var url: URL
    var onCode: (String) -> Void
    var onLoadingChange: (Bool) -> Void

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()

        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.scrollView.backgroundColor = .clear
        webView.load(URLRequest(url: url))
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(onCode: onCode, onLoadingChange: onLoadingChange)
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        private let onCode: (String) -> Void
        private let onLoadingChange: (Bool) -> Void

        init(onCode: @escaping (String) -> Void, onLoadingChange: @escaping (Bool) -> Void) {
            self.onCode = onCode
            self.onLoadingChange = onLoadingChange
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
        ) {
            guard let url = navigationAction.request.url else {
                decisionHandler(.allow)
                return
            }

            if let code = PSNSignInService.code(from: url) {
                decisionHandler(.cancel)
                onCode(code)
                return
            }

            decisionHandler(.allow)
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            onLoadingChange(false)
        }

        func webView(
            _ webView: WKWebView,
            didFail navigation: WKNavigation!,
            withError error: Error
        ) {
            onLoadingChange(false)
        }

        func webView(
            _ webView: WKWebView,
            didFailProvisionalNavigation navigation: WKNavigation!,
            withError error: Error
        ) {
            onLoadingChange(false)
        }
    }
}
