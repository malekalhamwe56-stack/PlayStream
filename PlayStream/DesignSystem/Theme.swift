//
//  Theme.swift
//  PlayStream
//

import SwiftUI

/// The app's palette: deep navy surfaces, one cyan accent used for the primary
/// action and live status, and nothing else.
enum Palette {
    static let background = Color(hex: 0x05070F)
    static let backgroundDeep = Color(hex: 0x03050B)

    static let card = Color(hex: 0x0E1626)
    static let cardElevated = Color(hex: 0x121C2E)
    static let well = Color(hex: 0x0A111E)
    static let border = Color(hex: 0x1C2A44)

    static let accent = Color(hex: 0x22D3EE)
    static let accentBright = Color(hex: 0x5CE9FA)
    static let accentDeep = Color(hex: 0x0B9FBE)

    static let textPrimary = Color(hex: 0xF3F7FC)
    static let textSecondary = Color(hex: 0x8FA3BF)
    static let textTertiary = Color(hex: 0x5F7189)

    static let warning = Color(hex: 0xF5B94A)
    static let danger = Color(hex: 0xF2645C)
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        let red = Double((hex >> 16) & 0xFF) / 255
        let green = Double((hex >> 8) & 0xFF) / 255
        let blue = Double(hex & 0xFF) / 255
        self.init(.sRGB, red: red, green: green, blue: blue, opacity: opacity)
    }
}

enum Typography {
    static let wordmark = Font.system(size: 34, weight: .bold)
    static let screenTitle = Font.system(size: 26, weight: .bold)
    static let sectionTitle = Font.system(size: 22, weight: .bold)
    static let cardTitle = Font.system(size: 20, weight: .semibold)
    static let body = Font.system(size: 15)
    static let caption = Font.system(size: 13)
    static let micro = Font.system(size: 11, weight: .semibold)
}

struct AppBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Palette.background, Palette.backgroundDeep],
                startPoint: .top,
                endPoint: .bottom
            )
            RadialGradient(
                colors: [Palette.accent.opacity(0.14), Color.clear],
                center: .topTrailing,
                startRadius: 4,
                endRadius: 460
            )
        }
        .ignoresSafeArea()
    }
}

/// The app mark: a rounded tile with the play glyph. Used by the splash screen
/// and the onboarding pages.
struct AppMark: View {
    var size: CGFloat = 64

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Palette.accentBright, Palette.accentDeep],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            Image(systemName: "play.fill")
                .font(.system(size: size * 0.36, weight: .black))
                .foregroundStyle(Color(hex: 0x00131A))
                .offset(x: size * 0.03)
        }
        .frame(width: size, height: size)
        .shadow(color: Palette.accent.opacity(0.45), radius: size * 0.32, y: size * 0.1)
        .accessibilityHidden(true)
    }
}

/// A plain, stylised console shape drawn in the app's accent. It is deliberately
/// abstract: no product artwork and no manufacturer branding.
struct ConsoleSilhouette: View {
    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let height = proxy.size.height

            ZStack {
                Ellipse()
                    .fill(Palette.accent.opacity(0.22))
                    .frame(width: width * 0.9, height: height * 0.55)
                    .blur(radius: 26)
                    .offset(x: width * 0.12, y: height * 0.06)

                RoundedRectangle(cornerRadius: width * 0.09, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(hex: 0xEEF6FF), Color(hex: 0x7A9FBF)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: width * 0.46, height: height * 0.78)
                    .rotationEffect(.degrees(-5))
                    .offset(x: width * 0.16, y: -height * 0.03)
                    .shadow(color: Color.black.opacity(0.55), radius: 14, y: 10)

                RoundedRectangle(cornerRadius: width * 0.09, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.35), lineWidth: 0.8)
                    .frame(width: width * 0.46, height: height * 0.78)
                    .rotationEffect(.degrees(-5))
                    .offset(x: width * 0.16, y: -height * 0.03)

                Capsule(style: .continuous)
                    .fill(Color(hex: 0x0B1220, opacity: 0.55))
                    .frame(width: width * 0.16, height: height * 0.07)
                    .rotationEffect(.degrees(-5))
                    .offset(x: width * 0.08, y: height * 0.26)
            }
            .frame(width: width, height: height)
        }
        .accessibilityHidden(true)
    }
}
