//
//  OnboardingOutfits.swift
//  Skrbla
//
//  Do čeho se maskot v úvodu převléká. Kreslí se v bodech plátna 1024 × 1024
//  s počátkem mezi očima, stejně jako kostýmy z přihlášení.
//

import SwiftUI

private let ink = Color(hex: 0x1E1931)
private let outline = StrokeStyle(lineWidth: 14, lineCap: .round, lineJoin: .round)
private let gold = LinearGradient(
    colors: [Color(hex: 0xFFE68A), Color(hex: 0xF2B632), Color(hex: 0xB87512)], startPoint: .top, endPoint: .bottom
)

/// Maskot v kostýmu dané scény.
struct HostFigure: View {
    let step: OnboardingPlay.Step
    let size: CGFloat
    var pose = CostumePose()
    /// Jen v noční scéně.
    var isAsleep = false

    var body: some View {
        switch step {
        case .hello, .split:
            PlainMascot(size: size, pose: pose)
        case .payday:
            dressed { PithHelmet(sway: sin(pose.time * 2.2)) }
        case .expense:
            dressed { ChefHat(sway: sin(pose.time * 2.2)) }
        case .receipt:
            ScannerMascot(size: size, pose: pose, light: SkrblaTheme.lime)
        case .lineup:
            dressed {
                Deerstalker(sway: sin(pose.time * 1.8))
                Magnifier(look: pose.look)
            }
        case .assistant:
            if isAsleep {
                PlushMascot(size: size) {
                    SleepyFace(breath: sin(pose.time * 1.9))
                    Nightcap(sway: sin(pose.time * 1.9))
                }
            } else {
                dressed { Nightcap(sway: sin(pose.time * 3)) }
            }
        case .lock:
            AgentMascot(size: size)
        case .budget:
            dressed {
                TopHat()
                Monocle(look: pose.look)
            }
        case .finale:
            dressed { Crown() }
        }
    }

    private func dressed(@ViewBuilder _ costume: () -> some View) -> some View {
        PlainMascot(size: size, pose: pose)
            .overlay { PlushCanvas(size: size, content: costume) }
    }
}

/// Kamarádka, se kterou se dělí pizza.
struct FriendMascot: View {
    let size: CGFloat
    var pose = CostumePose()

    var body: some View {
        PlainMascot(size: size, hue: .degrees(-122), pose: pose)
            .overlay { PlushCanvas(size: size) { Daisy().offset(x: -150, y: -300) } }
    }
}

private extension View {
    /// Nakloní čepici nad lemem. Tvar s přechodem se sám měnit nesmí, kreslil by se v každém snímku znovu.
    func leaning(_ degrees: Double, over brim: CGFloat) -> some View {
        rotationEffect(.degrees(degrees), anchor: UnitPoint(x: 0.5 + 26 / 1024, y: 0.5 + brim / 1024))
    }
}

// MARK: - Lovec bankovek

private struct PithHelmet: View {
    let sway: Double

    var body: some View {
        ZStack {
            Ellipse()
                .fill(LinearGradient(colors: [Color(hex: 0xF7EBC9), Color(hex: 0xCDB184)], startPoint: .top, endPoint: .bottom))
                .stroke(ink, lineWidth: 14)
                .frame(width: 560, height: 124)
                .offset(x: 26, y: -312)
            HelmetDome()
                .fill(LinearGradient(colors: [Color(hex: 0xFFF7DF), Color(hex: 0xDCC498)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay {
                    // Švy od knoflíku dolů a pod nimi stuha.
                    ZStack {
                        HelmetSeams().stroke(Color(hex: 0xB99A68), style: StrokeStyle(lineWidth: 9, lineCap: .round))
                        Rectangle().fill(Color(hex: 0x0E7048)).frame(height: 54).offset(y: 88)
                    }
                    .mask { HelmetDome() }
                }
                .overlay { HelmetDome().stroke(ink, style: outline) }
                .frame(width: 400, height: 232)
                .offset(x: 26, y: -428)
            Capsule()
                .fill(Color(hex: 0xDCC498))
                .stroke(ink, lineWidth: 13)
                .frame(width: 70, height: 42)
                .offset(x: 26, y: -548)
        }
        .leaning(sway * 1.6 - 5, over: -312)
    }
}

private struct HelmetDome: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.addCurve(
                to: CGPoint(x: rect.midX, y: rect.minY),
                control1: CGPoint(x: rect.minX + 14, y: rect.minY + 74), control2: CGPoint(x: rect.minX + 88, y: rect.minY)
            )
            path.addCurve(
                to: CGPoint(x: rect.maxX, y: rect.maxY),
                control1: CGPoint(x: rect.maxX - 88, y: rect.minY), control2: CGPoint(x: rect.maxX - 14, y: rect.minY + 74)
            )
            path.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.maxY), control: CGPoint(x: rect.midX, y: rect.maxY + 44))
            path.closeSubpath()
        }
    }
}

private struct HelmetSeams: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            for side in [-1.0, 0, 1] {
                path.move(to: CGPoint(x: rect.midX, y: rect.minY))
                path.addQuadCurve(
                    to: CGPoint(x: rect.midX + side * rect.width * 0.34, y: rect.maxY + 20),
                    control: CGPoint(x: rect.midX + side * rect.width * 0.3, y: rect.minY + rect.height * 0.3)
                )
            }
        }
    }
}

// MARK: - Detektiv

private struct Deerstalker: View {
    let sway: Double

    private static let tweed = LinearGradient(colors: [Color(hex: 0xC99A63), Color(hex: 0x8C5B31)], startPoint: .top, endPoint: .bottom)

    var body: some View {
        ZStack {
            // Kšilt dozadu a dopředu.
            ForEach([-1.0, 1.0], id: \.self) { side in
                Ellipse()
                    .fill(Self.tweed)
                    .stroke(ink, lineWidth: 14)
                    .frame(width: 236, height: 92)
                    .rotationEffect(.degrees(side * 11))
                    .offset(x: 26 + side * 176, y: -300)
            }
            HelmetDome()
                .fill(Self.tweed)
                .overlay { Plaid().frame(width: 416, height: 250).mask { HelmetDome() } }
                .overlay { HelmetDome().stroke(ink, style: outline) }
                .frame(width: 416, height: 250)
                .offset(x: 26, y: -420)
            // Lem přes čelo, který kšilty spojí.
            Capsule()
                .fill(Color(hex: 0x7A4A25))
                .stroke(ink, lineWidth: 14)
                .frame(width: 440, height: 66)
                .offset(x: 26, y: -298)
            // Klapky na uši svázané nahoře do mašle.
            ForEach([-1.0, 1.0], id: \.self) { side in
                Ellipse()
                    .fill(Color(hex: 0x7A4A25))
                    .stroke(ink, lineWidth: 13)
                    .frame(width: 104, height: 58)
                    .rotationEffect(.degrees(side * -20 + sway * 3))
                    .offset(x: 26 + side * 56, y: -560)
            }
            Circle()
                .fill(Color(hex: 0x5F3718))
                .stroke(ink, lineWidth: 12)
                .frame(width: 44, height: 44)
                .offset(x: 26, y: -550)
        }
        .leaning(sway * 1.4, over: -300)
    }
}

/// Kostkovaný tvíd.
private struct Plaid: View {
    var body: some View {
        ZStack {
            HStack(spacing: 46) { ForEach(0..<9, id: \.self) { _ in Rectangle().frame(width: 16) } }
            VStack(spacing: 46) { ForEach(0..<6, id: \.self) { _ in Rectangle().frame(height: 16) } }
        }
        .foregroundStyle(Color(hex: 0x5F3718).opacity(0.5))
        .rotationEffect(.degrees(8))
        .scaleEffect(1.2)
    }
}

/// Lupa před jedním okem.
private struct Magnifier: View {
    let look: CGPoint

    var body: some View {
        ZStack {
            Capsule()
                .fill(LinearGradient(colors: [Color(hex: 0xA5652F), Color(hex: 0x6E3D16)], startPoint: .leading, endPoint: .trailing))
                .stroke(ink, lineWidth: 14)
                .frame(width: 58, height: 210)
                .offset(y: 232)
                .rotationEffect(.degrees(-38))
            Circle()
                .fill(.white.opacity(0.3))
                .overlay { Circle().trim(from: 0.55, to: 0.7).stroke(.white, style: StrokeStyle(lineWidth: 18, lineCap: .round)).padding(38) }
            Circle().stroke(ink, lineWidth: 48)
            Circle().stroke(gold, lineWidth: 24)
        }
        .frame(width: 262, height: 262)
        .offset(x: 126 + look.x * 22, y: 6 + look.y * 18)
    }
}

// MARK: - Kuchař

private struct ChefHat: View {
    let sway: Double

    var body: some View {
        ZStack {
            ZStack {
                ChefPuff()
                    .fill(LinearGradient(colors: [.white, Color(hex: 0xDCE1F0)], startPoint: .top, endPoint: .bottom))
                    .overlay { ChefPuff().stroke(ink, style: outline) }
                // Záhyby nad lemem.
                ForEach([-92.0, 0, 92], id: \.self) { x in
                    Capsule()
                        .fill(Color(hex: 0xB9C1DA))
                        .frame(width: 13, height: 84)
                        .rotationEffect(.degrees(x * 0.09))
                        .offset(x: x + 26, y: -424)
                }
            }
            .leaning(sway * 2, over: -330)
            RoundedRectangle(cornerRadius: 36)
                .fill(LinearGradient(colors: [.white, Color(hex: 0xE4E8F4)], startPoint: .top, endPoint: .bottom))
                .stroke(ink, lineWidth: 14)
                .frame(width: 366, height: 112)
                .offset(x: 26, y: -330)
        }
    }
}

private struct ChefPuff: Shape {
    func path(in rect: CGRect) -> Path {
        func ball(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat) -> Path {
            Path(ellipseIn: CGRect(x: rect.midX + 26 + x - radius, y: rect.midY + y - radius, width: radius * 2, height: radius * 2))
        }
        return Path(CGRect(x: rect.midX + 26 - 150, y: rect.midY - 490, width: 300, height: 170))
            .union(ball(-138, -478, 104))
            .union(ball(0, -546, 128))
            .union(ball(138, -478, 104))
    }
}

// MARK: - Spáč

private struct SleepyFace: View {
    /// -1 vydechl, 1 nadechl.
    let breath: Double

    var body: some View {
        ZStack {
            ForEach([-1.0, 1.0], id: \.self) { side in
                ClosedEye()
                    .stroke(ink, style: StrokeStyle(lineWidth: 28, lineCap: .round))
                    .frame(width: 118, height: 42)
                    .offset(x: side * 124, y: 30)
                Ellipse()
                    .fill(Color(hex: 0xFF6F7D).opacity(0.35))
                    .frame(width: 110, height: 62)
                    .offset(x: side * 226, y: 126)
            }
            Ellipse()
                .fill(ink)
                .frame(width: 58 + breath * 12, height: 64 + breath * 18)
                .offset(x: 6, y: 190)
            // Bublina, která se při nádechu nafoukne.
            Circle()
                .fill(Color(hex: 0xBFE8FF).opacity(0.5))
                .overlay { Circle().strokeBorder(.white.opacity(0.9), lineWidth: 9) }
                .overlay(alignment: .topLeading) { Circle().fill(.white).frame(width: 30, height: 30).offset(x: 34, y: 28) }
                .frame(width: 150, height: 150)
                .scaleEffect(0.72 + breath * 0.28, anchor: .bottomLeading)
                .offset(x: 128, y: 92)
        }
    }
}

private struct ClosedEye: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY), control: CGPoint(x: rect.midX, y: rect.maxY + rect.height))
        }
    }
}

private struct Nightcap: View {
    let sway: Double

    var body: some View {
        ZStack {
            ZStack {
                CapCone()
                    .fill(LinearGradient(colors: [Color(hex: 0x9C8BFF), Color(hex: 0x5B45D6)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .overlay {
                        CapCone()
                            .fill(.white.opacity(0.22))
                            .mask {
                                HStack(spacing: 62) { ForEach(0..<8, id: \.self) { _ in Rectangle().frame(width: 40) } }
                                    .rotationEffect(.degrees(24))
                                    .offset(x: 60, y: -420)
                            }
                    }
                    .overlay { CapCone().stroke(ink, style: outline) }
                // Bambule se rozhoupe o kousek víc než čepice.
                Circle()
                    .fill(.white)
                    .stroke(ink, lineWidth: 14)
                    .frame(width: 112, height: 112)
                    .offset(x: CapCone.tip.x + 6 - sway * 4, y: CapCone.tip.y + 34 + sway * 5)
            }
            .leaning(sway * 1.6, over: -292)
            Capsule()
                .fill(LinearGradient(colors: [.white, Color(hex: 0xDCE1F0)], startPoint: .top, endPoint: .bottom))
                .stroke(ink, lineWidth: 14)
                .frame(width: 420, height: 98)
                .offset(x: 26, y: -292)
        }
    }
}

/// Kužel čepice, který se ohne přes stranu.
private struct CapCone: Shape {
    static let tip = CGPoint(x: 402, y: -262)

    func path(in rect: CGRect) -> Path {
        let tip = Self.tip
        return Path { path in
            path.move(to: CGPoint(x: -160, y: -310))
            path.addCurve(to: tip, control1: CGPoint(x: -110, y: -640), control2: CGPoint(x: 330, y: -640))
            path.addCurve(
                to: CGPoint(x: 212, y: -310), control1: CGPoint(x: tip.x - 70, y: -400), control2: CGPoint(x: 280, y: -410)
            )
            path.closeSubpath()
        }
        .offsetBy(dx: rect.midX, dy: rect.midY)
    }
}

// MARK: - Bankéř

private struct TopHat: View {
    var body: some View {
        ZStack {
            HatCrown()
                .fill(LinearGradient(
                    colors: [Color(hex: 0x2A2542), Color(hex: 0x4A4370), Color(hex: 0x2A2542)], startPoint: .leading, endPoint: .trailing
                ))
                .overlay {
                    Rectangle()
                        .fill(SkrblaTheme.lime)
                        .frame(height: 62)
                        .offset(y: 96)
                        .mask { HatCrown() }
                }
                .overlay { HatCrown().stroke(ink, style: outline) }
                .frame(width: 300, height: 300)
                .offset(x: 26, y: -462)
            Ellipse()
                .fill(LinearGradient(colors: [Color(hex: 0x4A4370), Color(hex: 0x2A2542)], startPoint: .top, endPoint: .bottom))
                .stroke(ink, lineWidth: 14)
                .frame(width: 500, height: 84)
                .offset(x: 26, y: -316)
        }
    }
}

private struct HatCrown: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX + 24, y: rect.maxY))
            path.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.minY + 20), control: CGPoint(x: rect.minX + 26, y: rect.midY))
            path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY + 20), control: CGPoint(x: rect.midX, y: rect.minY - 22))
            path.addQuadCurve(to: CGPoint(x: rect.maxX - 24, y: rect.maxY), control: CGPoint(x: rect.maxX - 26, y: rect.midY))
            path.closeSubpath()
        }
    }
}

private struct Monocle: View {
    let look: CGPoint

    var body: some View {
        ZStack {
            Path { path in
                path.move(to: CGPoint(x: 0, y: 0))
                path.addCurve(to: CGPoint(x: 150, y: 330), control1: CGPoint(x: 96, y: 90), control2: CGPoint(x: 20, y: 270))
            }
            .stroke(ink, style: StrokeStyle(lineWidth: 24, lineCap: .round))
            .overlay {
                Path { path in
                    path.move(to: CGPoint(x: 0, y: 0))
                    path.addCurve(to: CGPoint(x: 150, y: 330), control1: CGPoint(x: 96, y: 90), control2: CGPoint(x: 20, y: 270))
                }
                .stroke(Color(hex: 0xF2B632), style: StrokeStyle(lineWidth: 11, lineCap: .round, dash: [2, 20]))
            }
            .frame(width: 1, height: 1)
            .offset(x: 96, y: 68)
            Circle()
                .fill(.white.opacity(0.24))
                .overlay { Circle().trim(from: 0.55, to: 0.68).stroke(.white, style: StrokeStyle(lineWidth: 14, lineCap: .round)).padding(28) }
            Circle().stroke(ink, lineWidth: 38)
            Circle().stroke(gold, lineWidth: 20)
        }
        .frame(width: 222, height: 222)
        .offset(x: 124 + look.x * 12, y: 2 + look.y * 10)
    }
}

// MARK: - Král

private struct Crown: View {
    var body: some View {
        ZStack {
            CrownShape()
                .fill(gold)
                .overlay { CrownShape().stroke(ink, style: outline) }
                .frame(width: 370, height: 220)
            ForEach([(-185.0, -84.0), (0, -128), (185, -84)], id: \.0) { x, y in
                Circle()
                    .fill(SkrblaTheme.lime)
                    .stroke(ink, lineWidth: 13)
                    .frame(width: 58, height: 58)
                    .offset(x: x, y: y)
            }
            RoundedRectangle(cornerRadius: 22)
                .fill(gold)
                .stroke(ink, lineWidth: 14)
                .frame(width: 366, height: 72)
                .overlay {
                    HStack(spacing: 34) {
                        ForEach(0..<4, id: \.self) { index in
                            Circle()
                                .fill(index.isMultiple(of: 2) ? Color(hex: 0xE5384A) : Color(hex: 0x3E8FD6))
                                .stroke(ink, lineWidth: 8)
                                .overlay(alignment: .topLeading) { Circle().fill(.white.opacity(0.8)).frame(width: 9, height: 9).offset(x: 7, y: 6) }
                                .frame(width: 34, height: 34)
                        }
                    }
                }
                .offset(y: 92)
        }
        .offset(x: 26, y: -420)
    }
}

private struct CrownShape: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX + 6, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + 36))
            path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.27, y: rect.midY + 8))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX - rect.width * 0.27, y: rect.midY + 8))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + 36))
            path.addLine(to: CGPoint(x: rect.maxX - 6, y: rect.maxY))
            path.closeSubpath()
        }
    }
}

// MARK: - Eva

private struct Daisy: View {
    var body: some View {
        ZStack {
            ForEach(0..<6, id: \.self) { index in
                Capsule()
                    .fill(.white)
                    .stroke(ink, lineWidth: 12)
                    .frame(width: 74, height: 118)
                    .offset(y: -62)
                    .rotationEffect(.degrees(Double(index) * 60))
            }
            Circle()
                .fill(Color(hex: 0xFFC531))
                .stroke(ink, lineWidth: 12)
                .frame(width: 82, height: 82)
        }
    }
}

#Preview {
    ScrollView {
        LazyVGrid(columns: [GridItem(), GridItem()], spacing: 60) {
            ForEach(OnboardingPlay.Step.allCases) { step in
                HostFigure(step: step, size: 160, pose: CostumePose(feeling: step == .finale ? .happy : .calm), isAsleep: true)
            }
            FriendMascot(size: 160)
        }
        .padding(.top, 60)
    }
    .background(Color(hex: 0x7B3FF2))
}
