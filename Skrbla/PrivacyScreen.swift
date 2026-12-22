//
//  PrivacyScreen.swift
//  Skrbla
//
//  Created by Michal Hájek on 26.08.2025.
//
//  Kryt obsahu mimo popředí: maskot jako agent, který hlídá peníze před cizíma očima.
//

import SwiftUI

struct PrivacyScreen: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        // Bez animace nástupu: systém si obrazovku vyfotí, jakmile aplikace odejde.
        VStack(spacing: 20) {
            AgentMascot()
            VStack(spacing: 8) {
                Text("Tady nic není")
                    .font(.system(size: 28, weight: .black).width(.expanded))
                    .foregroundStyle(SkrblaTheme.text(scheme))
                Text("Peníze hlídám. Nikdo je neuvidí.")
                    .font(.system(.subheadline, weight: .medium).width(.expanded))
                    .foregroundStyle(SkrblaTheme.text(scheme).opacity(0.7))
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(SkrblaTheme.background(scheme))
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

/// Plyšový maskot jako agent z ochranky. Tělo je obrázek z Bot/ikona/maskot.png
/// bez obličeje, míry obličeje jsou v bodech plátna 1024 × 1024.
private struct AgentMascot: View {
    private static let canvas: CGFloat = 1024
    private static let size: CGFloat = 230
    private static let ink = Color(hex: 0x1E1931)

    var body: some View {
        Image("MascotBlank")
            .resizable()
            .frame(width: Self.size, height: Self.size)
            .overlay {
                face
                    .frame(width: Self.canvas, height: Self.canvas)
                    .scaleEffect(Self.size / Self.canvas)
                    .frame(width: Self.size, height: Self.size)
            }
    }

    private var face: some View {
        ZStack {
            earpiece
            glasses
            Smirk()
                .stroke(Self.ink, style: StrokeStyle(lineWidth: 26, lineCap: .round))
                .frame(width: 130, height: 26)
                .offset(x: 4, y: 176)
            badge
                .offset(x: -170, y: 292)
        }
        // Obličej na původním obrázku je mírně nakloněný a mimo střed.
        .rotationEffect(.degrees(-5.6))
        .offset(x: -17, y: -35)
    }

    private var glasses: some View {
        ZStack {
            // Obočí nad brýlemi se přísně mračí.
            ForEach([-1.0, 1.0], id: \.self) { side in
                Capsule()
                    .fill(Self.ink)
                    .frame(width: 130, height: 28)
                    .rotationEffect(.degrees(-12 * side))
                    .offset(x: 128 * side, y: -112)
            }
            Capsule()
                .fill(Self.ink)
                .frame(width: 560, height: 30)
                .offset(y: -44)
            ForEach([-1.0, 1.0], id: \.self) { side in
                let lens = UnevenRoundedRectangle(
                    topLeadingRadius: 28, bottomLeadingRadius: 84, bottomTrailingRadius: 84, topTrailingRadius: 28
                )
                lens
                    .fill(LinearGradient(
                        colors: [Color(hex: 0x37304F), Self.ink], startPoint: .top, endPoint: .bottom
                    ))
                    .overlay {
                        // Odlesk skel.
                        HStack(spacing: 14) {
                            Rectangle().frame(width: 34)
                            Rectangle().frame(width: 12)
                        }
                        .foregroundStyle(.white.opacity(0.35))
                        .frame(height: 300)
                        .rotationEffect(.degrees(32))
                        .offset(x: -28)
                    }
                    .clipShape(lens)
                    .overlay { lens.strokeBorder(Self.ink, lineWidth: 12) }
                    .frame(width: 216, height: 160)
                    .offset(x: 124 * side, y: 14)
            }
        }
    }

    /// Sluchátko s kroucenou šňůrkou.
    private var earpiece: some View {
        ZStack {
            Coil()
                .stroke(Color(hex: 0x1E1931), style: StrokeStyle(lineWidth: 24, lineCap: .round, lineJoin: .round))
                .frame(width: 44, height: 250)
            Coil()
                .stroke(Color(hex: 0xF1F1F6), style: StrokeStyle(lineWidth: 12, lineCap: .round, lineJoin: .round))
                .frame(width: 44, height: 250)
            Circle()
                .fill(Color(hex: 0xF1F1F6))
                .strokeBorder(Self.ink, lineWidth: 8)
                .frame(width: 66, height: 66)
                .offset(y: -140)
        }
        .offset(x: 312, y: 112)
    }

    private var badge: some View {
        ShieldShape()
            .fill(LinearGradient(
                colors: [Color(hex: 0xFFE07A), Color(hex: 0xE9A41C)], startPoint: .top, endPoint: .bottom
            ))
            .overlay { ShieldShape().stroke(Color(hex: 0xA86400), lineWidth: 10) }
            .overlay {
                Text("Kč")
                    .font(.system(size: 64, weight: .black, design: .rounded))
                    .foregroundStyle(Color(hex: 0x7A4700))
                    .offset(y: -8)
            }
            .frame(width: 136, height: 156)
    }
}

/// Skoro rovná pusa s jedním koutkem nahoru.
private struct Smirk: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.midY))
            path.addCurve(
                to: CGPoint(x: rect.maxX, y: rect.minY),
                control1: CGPoint(x: rect.midX, y: rect.midY + 6),
                control2: CGPoint(x: rect.maxX - rect.width * 0.2, y: rect.maxY)
            )
        }
    }
}

private struct Coil: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            for step in 0...120 {
                let share = CGFloat(step) / 120
                let point = CGPoint(
                    x: rect.midX + rect.width / 2 * sin(share * 5 * 2 * .pi),
                    y: rect.minY + rect.height * share
                )
                if step == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
        }
    }
}

private struct ShieldShape: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.midX, y: rect.minY))
            path.addQuadCurve(
                to: CGPoint(x: rect.maxX, y: rect.minY + rect.height * 0.14),
                control: CGPoint(x: rect.midX + rect.width * 0.25, y: rect.minY + rect.height * 0.14)
            )
            path.addCurve(
                to: CGPoint(x: rect.midX, y: rect.maxY),
                control1: CGPoint(x: rect.maxX, y: rect.minY + rect.height * 0.65),
                control2: CGPoint(x: rect.midX + rect.width * 0.3, y: rect.maxY - rect.height * 0.1)
            )
            path.addCurve(
                to: CGPoint(x: rect.minX, y: rect.minY + rect.height * 0.14),
                control1: CGPoint(x: rect.midX - rect.width * 0.3, y: rect.maxY - rect.height * 0.1),
                control2: CGPoint(x: rect.minX, y: rect.minY + rect.height * 0.65)
            )
            path.addQuadCurve(
                to: CGPoint(x: rect.midX, y: rect.minY),
                control: CGPoint(x: rect.midX - rect.width * 0.25, y: rect.minY + rect.height * 0.14)
            )
        }
    }
}

// MARK: - Okno

/// Drží kryt ve vlastním okně, aby ležel i nad systémovými panely.
@MainActor
final class PrivacyCover {
    static let shared = PrivacyCover()

    private var window: UIWindow?

    func setVisible(_ isVisible: Bool) {
        guard isVisible else {
            window?.isHidden = true
            window = nil
            return
        }
        guard window == nil,
              let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first
        else { return }

        let cover = UIWindow(windowScene: scene)
        // Vzhled zvolený v nastavení platí jen pro hlavní okno.
        cover.overrideUserInterfaceStyle = scene.keyWindow?.traitCollection.userInterfaceStyle ?? .unspecified
        cover.windowLevel = .alert + 1
        cover.rootViewController = UIHostingController(rootView: PrivacyScreen())
        // Schválně ne makeKey: klávesnice a rozepsaný text zůstanou, kde byly.
        cover.isHidden = false
        window = cover
    }
}

#Preview {
    PrivacyScreen()
}
