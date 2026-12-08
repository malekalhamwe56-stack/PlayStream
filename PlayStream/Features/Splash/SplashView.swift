//
//  SplashView.swift
//  PlayStream
//

import SwiftUI

struct SplashView: View {
    var onFinish: () -> Void

    @State private var appeared = false

    var body: some View {
        ZStack {
            AppBackground()

            VStack(spacing: 16) {
                AppMark(size: 92)
                    .scaleEffect(appeared ? 1 : 0.88)
                    .opacity(appeared ? 1 : 0)

                Text("PlayStream")
                    .font(.system(size: 30, weight: .bold))
                    .tracking(-0.9)
                    .foregroundStyle(Palette.textPrimary)
                    .opacity(appeared ? 1 : 0)
                    .offset(y: appeared ? 0 : 8)

                Text("Remote play for your console")
                    .font(.system(size: 14))
                    .foregroundStyle(Palette.textSecondary)
                    .opacity(appeared ? 1 : 0)
            }
        }
        .onAppear {
            withAnimation(.easeOut(duration: 0.7)) {
                appeared = true
            }
        }
        .task {
            try? await Task.sleep(nanoseconds: 1_150_000_000)
            onFinish()
        }
    }
}

#Preview {
    SplashView {}
}
