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
                Text("Jen přes mou srst!")
                    .font(.system(size: 28, weight: .black).width(.expanded))
                    .foregroundStyle(SkrblaTheme.text(scheme))
                Text("Na tyhle peníze nikdo nesáhne.")
                    .font(.system(.subheadline, weight: .medium).width(.expanded))
                    .foregroundStyle(SkrblaTheme.text(scheme).opacity(0.7))
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { thieves }
        .background(SkrblaTheme.background(scheme))
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    /// Zlodějíčci vykukují z rohů a pokukují po agentovi.
    private var thieves: some View {
        ZStack {
            ThiefMascot(size: 190, hue: .degrees(120), look: CGSize(width: 16, height: -14))
                .rotationEffect(.degrees(24))
                .offset(x: -44, y: 34)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
            ThiefMascot(size: 160, hue: .degrees(-115), look: CGSize(width: -16, height: 14))
                .rotationEffect(.degrees(-38))
                .offset(x: 58, y: 120)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            ThiefMascot(size: 130, hue: .degrees(60), look: CGSize(width: -12, height: -16))
                .rotationEffect(.degrees(-20))
                .offset(x: 22, y: 46)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
        }
    }
}

/// Zlodějíček s maskou přes oči a pruhovaným kulichem.
struct ThiefMascot: View {
    let size: CGFloat
    let hue: Angle
    /// Kam se dívá.
    let look: CGSize
    /// Přistižený zlodějíček místo úšklebku vykřikne.
    var isCaught = false

    private static let ink = Color(hex: 0x1E1931)

    var body: some View {
        PlushMascot(size: size, hue: hue) {
            beanie
            mask
            if isCaught {
                MascotMouth(feeling: .shocked)
            } else {
                Smirk()
                    .stroke(Self.ink, style: StrokeStyle(lineWidth: 28, lineCap: .round))
                    .frame(width: 150, height: 40)
                    .offset(y: 180)
            }
        }
    }

    private var mask: some View {
        ZStack {
            // Uzel masky na straně.
            ForEach([-28.0, 24.0], id: \.self) { angle in
                Capsule()
                    .fill(Self.ink)
                    .frame(width: 150, height: 48)
                    .rotationEffect(.degrees(angle), anchor: .leading)
                    .offset(x: 370, y: 0)
            }
            Capsule()
                .fill(Self.ink)
                .frame(width: 640, height: 190)
            ForEach([-1.0, 1.0], id: \.self) { side in
                Ellipse()
                    .fill(.white)
                    .frame(width: 120, height: 130)
                    .overlay { Circle().fill(Self.ink).frame(width: 62, height: 62).offset(look) }
                    .offset(x: 122 * side)
            }
        }
    }

    private var beanie: some View {
        ZStack {
            UnevenRoundedRectangle(topLeadingRadius: 190, topTrailingRadius: 190)
                .fill(Color(hex: 0x2B2740))
                .overlay {
                    VStack(spacing: 34) {
                        ForEach(0..<4, id: \.self) { _ in
                            Rectangle().fill(Color(hex: 0xF1F1F6)).frame(height: 34)
                        }
                    }
                }
                .clipShape(UnevenRoundedRectangle(topLeadingRadius: 190, topTrailingRadius: 190))
                .frame(width: 430, height: 270)
                .offset(y: -330)
            Capsule()
                .fill(Color(hex: 0x443D63))
                .frame(width: 500, height: 84)
                .offset(y: -196)
        }
        .offset(x: 10)
    }
}

/// Agent z ochranky.
struct AgentMascot: View {
    var size: CGFloat = 230
    /// Bez nálady se jen ušklíbá.
    var feeling: Feeling?
    /// Kdo kouká přes hranu, tomu by z odznaku zbyl jen růžek.
    var hasBadge = true
    /// 0 = brýle na očích, 1 = stažené na nos, aby si člověka prohlédl.
    var glassesDrop: CGFloat = 0

    private static let ink = Color(hex: 0x1E1931)

    var body: some View {
        PlushMascot(size: size) {
            earpiece
            // Pod brýlemi na očích nejsou vidět, kreslí se pořád, aby při stažení neproblikly.
            eyes
            brows.offset(y: -34 * glassesDrop)
            glasses
                .rotationEffect(.degrees(4 * glassesDrop))
                .offset(y: 104 * glassesDrop)
            if let feeling {
                MascotMouth(feeling: feeling)
            } else {
                Smirk()
                    .stroke(Self.ink, style: StrokeStyle(lineWidth: 26, lineCap: .round))
                    .frame(width: 130, height: 26)
                    .offset(x: 4, y: 176)
            }
            if hasBadge { badge.offset(x: -170, y: 292) }
        }
    }

    private var eyes: some View {
        ForEach([-1.0, 1.0], id: \.self) { side in
            Ellipse()
                .fill(Self.ink)
                .frame(width: 88, height: 116)
                .overlay { Circle().fill(.white.opacity(0.9)).frame(width: 28, height: 28).offset(x: -14, y: 22) }
                .offset(x: 112 * side, y: 12)
        }
    }

    /// Obočí nad brýlemi se přísně mračí.
    private var brows: some View {
        ForEach([-1.0, 1.0], id: \.self) { side in
            Capsule()
                .fill(Self.ink)
                .frame(width: 130, height: 28)
                .rotationEffect(.degrees(-12 * side))
                .offset(x: 128 * side, y: -112)
        }
    }

    private var glasses: some View {
        ZStack {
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

/// Úšklebek: skoro rovná pusa s jedním koutkem nahoru.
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

struct ShieldShape: Shape {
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
            path.closeSubpath()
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
