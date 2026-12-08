//
//  Components.swift
//  PlayStream
//

import SwiftUI

struct CardSurface: ViewModifier {
    var padding: CGFloat = 20
    var cornerRadius: CGFloat = 28

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(Palette.card)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(Palette.border, lineWidth: 1)
            )
    }
}

extension View {
    func cardSurface(padding: CGFloat = 20, cornerRadius: CGFloat = 28) -> some View {
        modifier(CardSurface(padding: padding, cornerRadius: cornerRadius))
    }
}

struct PrimaryActionButtonStyle: ButtonStyle {
    var isEnabled: Bool = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 19, weight: .semibold))
            .foregroundStyle(Color.white)
            .frame(maxWidth: .infinity, minHeight: 58)
            .background(
                Capsule(style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Palette.accentBright, Palette.accentDeep],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
            )
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(Color.white.opacity(0.20), lineWidth: 1)
            )
            .shadow(color: Palette.accent.opacity(configuration.isPressed ? 0.22 : 0.42), radius: 18, y: 8)
            .opacity(isEnabled ? 1 : 0.45)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.75), value: configuration.isPressed)
    }
}

struct SecondaryActionButtonStyle: ButtonStyle {
    var tint: Color = Palette.textPrimary

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(tint)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(
                Capsule(style: .continuous)
                    .fill(Palette.cardElevated)
            )
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(Palette.border, lineWidth: 1)
            )
            .opacity(configuration.isPressed ? 0.7 : 1)
            .scaleEffect(configuration.isPressed ? 0.99 : 1)
    }
}

struct GlassCircleButton: View {
    var systemImage: String
    var accessibilityLabel: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Palette.textSecondary)
                .frame(width: 44, height: 44)
                .background(Circle().fill(Palette.card))
                .overlay(Circle().strokeBorder(Palette.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel)
    }
}

struct StatusDot: View {
    var color: Color
    var isPulsing: Bool = false

    @State private var pulse = false

    var body: some View {
        ZStack {
            if isPulsing {
                Circle()
                    .fill(color.opacity(0.4))
                    .frame(width: 22, height: 22)
                    .scaleEffect(pulse ? 1.1 : 0.65)
                    .opacity(pulse ? 0.05 : 0.55)
            }
            Circle()
                .fill(color)
                .frame(width: 10, height: 10)
                .shadow(color: color.opacity(0.85), radius: 5)
        }
        .frame(width: 22, height: 22)
        .onAppear {
            guard isPulsing else { return }
            withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) {
                pulse = true
            }
        }
        .accessibilityHidden(true)
    }
}

struct QualityRingView: View {
    var quality: ConnectionQuality
    var subtitle: String

    private var tint: Color {
        switch quality {
        case .excellent: return Palette.accent
        case .playable: return Palette.warning
        case .poor: return Palette.danger
        case .unknown: return Palette.textTertiary
        }
    }

    private var progress: Double {
        switch quality {
        case .excellent: return 1
        case .playable: return 0.66
        case .poor: return 0.33
        case .unknown: return 0
        }
    }

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                Circle()
                    .stroke(Palette.border, lineWidth: 2.5)
                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(tint, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.easeOut(duration: 0.5), value: progress)
                Image(systemName: "cellularbars")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(tint)
            }
            .frame(width: 44, height: 44)
            .shadow(color: tint.opacity(0.35), radius: 6)

            Text(quality.title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Palette.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)

            Text(subtitle)
                .font(.system(size: 11))
                .foregroundStyle(Palette.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Connection quality \(quality.title), \(subtitle)")
    }
}

struct QuickChip: View {
    var icon: String
    var title: String
    var caption: String

    var body: some View {
        HStack(spacing: 11) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .regular))
                .foregroundStyle(Palette.textSecondary)
                .frame(width: 22)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(Palette.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(caption)
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Palette.card)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(Palette.border, lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
    }
}

struct EmptyStateCard: View {
    var icon: String
    var title: String
    var message: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 20, weight: .regular))
                .foregroundStyle(Palette.textSecondary)

            Text(title)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Palette.textPrimary)

            Text(message)
                .font(Typography.body)
                .foregroundStyle(Palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Palette.accent)
                    .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 18, cornerRadius: 24)
    }
}

struct RadarView: View {
    var isScanning: Bool

    @State private var sweep: Double = 0

    var body: some View {
        ZStack {
            ForEach(0..<3, id: \.self) { index in
                Circle()
                    .strokeBorder(Palette.border, lineWidth: 1)
                    .frame(
                        width: 118 + CGFloat(index) * 56,
                        height: 118 + CGFloat(index) * 56
                    )
            }

            if isScanning {
                Circle()
                    .trim(from: 0, to: 0.24)
                    .stroke(
                        AngularGradient(
                            colors: [Palette.accent.opacity(0), Palette.accent],
                            center: .center
                        ),
                        style: StrokeStyle(lineWidth: 2.5, lineCap: .round)
                    )
                    .frame(width: 200, height: 200)
                    .rotationEffect(.degrees(sweep))
                    .onAppear {
                        withAnimation(.linear(duration: 2.4).repeatForever(autoreverses: false)) {
                            sweep = 360
                        }
                    }
            }

            Circle()
                .fill(Palette.accent.opacity(0.16))
                .frame(width: 64, height: 64)
                .blur(radius: 12)

            Image(systemName: isScanning ? "dot.radiowaves.left.and.right" : "wifi.slash")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(isScanning ? Palette.accent : Palette.textTertiary)
        }
        .frame(width: 230, height: 230)
        .accessibilityHidden(true)
    }
}

struct SectionTitleRow: View {
    var title: String
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(Typography.sectionTitle)
                .tracking(-0.4)
                .foregroundStyle(Palette.textPrimary)

            Spacer()

            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Palette.accent)
            }
        }
    }
}

struct InfoRow: View {
    var label: String
    var value: String
    var valueTint: Color = Palette.textPrimary

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(label)
                .font(.system(size: 15))
                .foregroundStyle(Palette.textSecondary)
            Spacer(minLength: 12)
            Text(value)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(valueTint)
                .multilineTextAlignment(.trailing)
        }
        .accessibilityElement(children: .combine)
    }
}

struct DividerLine: View {
    var body: some View {
        Rectangle()
            .fill(Palette.border)
            .frame(height: 1)
    }
}
