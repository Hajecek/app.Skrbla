//
//  PrivacyScreen.swift
//  Skrbla
//
//  Created by Michal Hájek on 26.08.2025.
//
//  Kryt obsahu mimo popředí: smutný maskot, kterému uživatel odchází.
//

import SwiftUI

struct PrivacyScreen: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        // Bez animace nástupu: systém si obrazovku vyfotí, jakmile aplikace odejde.
        VStack(spacing: 20) {
            SadMascot()
            VStack(spacing: 8) {
                Text("Už odcházíš?")
                    .font(.system(size: 28, weight: .black).width(.expanded))
                    .foregroundStyle(SkrblaTheme.text(scheme))
                Text("Peníze ti zatím pohlídám.")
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

/// Plyšový maskot se smutným obličejem. Tělo je obrázek z Bot/ikona/maskot.png
/// bez obličeje, míry obličeje jsou v bodech plátna 1024 × 1024.
private struct SadMascot: View {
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
            ForEach([-1.0, 1.0], id: \.self) { side in
                Capsule()
                    .fill(Self.ink)
                    .frame(width: 104, height: 140)
                    .overlay(alignment: .top) {
                        // Lesk dělá oči uslzené.
                        Circle().fill(.white).frame(width: 36, height: 36).offset(x: 14, y: 22)
                    }
                    .overlay(alignment: .bottom) {
                        Circle().fill(.white.opacity(0.7)).frame(width: 18, height: 18).offset(x: -16, y: -26)
                    }
                    .offset(x: 122 * side, y: 10)
                // Vnitřní konce obočí míří nahoru.
                Capsule()
                    .fill(Self.ink)
                    .frame(width: 104, height: 26)
                    .rotationEffect(.degrees(22 * side))
                    .offset(x: 128 * side, y: -104)
            }
            Frown()
                .stroke(Self.ink, style: StrokeStyle(lineWidth: 28, lineCap: .round))
                .frame(width: 136, height: 44)
                .offset(y: 186)
            Tear()
                .fill(LinearGradient(
                    colors: [Color(hex: 0xD9F6FF), Color(hex: 0x6CC8FF)], startPoint: .top, endPoint: .bottom
                ))
                .frame(width: 58, height: 86)
                .offset(x: -146, y: 134)
        }
        // Obličej na původním obrázku je mírně nakloněný a mimo střed.
        .rotationEffect(.degrees(-5.6))
        .offset(x: -17, y: -35)
    }
}

private struct Frown: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.addQuadCurve(
                to: CGPoint(x: rect.maxX, y: rect.maxY),
                control: CGPoint(x: rect.midX, y: rect.minY - rect.height)
            )
        }
    }
}

private struct Tear: Shape {
    func path(in rect: CGRect) -> Path {
        let radius = rect.width / 2
        return Path { path in
            path.move(to: CGPoint(x: rect.midX, y: rect.minY))
            path.addQuadCurve(
                to: CGPoint(x: rect.maxX, y: rect.maxY - radius),
                control: CGPoint(x: rect.midX + radius * 0.4, y: rect.midY - radius * 0.3)
            )
            path.addArc(
                center: CGPoint(x: rect.midX, y: rect.maxY - radius), radius: radius,
                startAngle: .zero, endAngle: .degrees(180), clockwise: false
            )
            path.addQuadCurve(
                to: CGPoint(x: rect.midX, y: rect.minY),
                control: CGPoint(x: rect.midX - radius * 0.4, y: rect.midY - radius * 0.3)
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
