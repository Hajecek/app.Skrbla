//
//  LaunchView.swift
//  Skrbla
//

import SwiftUI

struct LaunchView: View {
    var waiting = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @State private var appeared = false

    var body: some View {
        VStack(spacing: 28) {
            Spacer()
            VStack(spacing: 16) {
                SkrblaMark(size: 84)
                    .scaleEffect(appeared || reduceMotion ? 1 : 0.94)
                Text("Skrbla")
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .tracking(-0.6)
                    .foregroundStyle(SkrblaTheme.text(scheme))
            }
            Text("Správa peněz bez zbytečného chaosu.")
                .font(.subheadline)
                .multilineTextAlignment(.center)
                .foregroundStyle(SkrblaTheme.text(scheme).opacity(0.72))
            if waiting {
                ProgressView()
                    .tint(SkrblaTheme.primary)
            }
            Spacer()
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .skrblaBackground()
        .onAppear {
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.4)) {
                appeared = true
            }
        }
    }
}

#Preview {
    LaunchView()
}
