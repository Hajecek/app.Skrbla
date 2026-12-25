//
//  MascotCharacter.swift
//  SkrblaWidget
//
//  Kreslená podoba maskota. Skládá se ze samostatných částí, aby systém mezi dvěma
//  snímky widgetu animoval ruce, oči i tělo zvlášť. Kreslí se na plátno 200 × 200.
//

import SwiftUI
import WidgetKit

// MARK: - Barvy

struct MascotPalette {
    var light = Color(hex: 0x6BF0A4)
    var base = Color(hex: 0x2FCB7A)
    var deep = Color(hex: 0x0E9A50)
    var ink = Color(hex: 0x1E1931)
    var paper = Color.white
    var tongue = Color(hex: 0xFF7A8A)

    /// Tónovaná plocha zná jen průhlednost, barvy by splynuly do jedné skvrny.
    static let tinted = MascotPalette(
        light: .white.opacity(0.4), base: .white.opacity(0.34), deep: .white.opacity(0.26),
        ink: .white, paper: .white.opacity(0.35), tongue: .white.opacity(0.4)
    )
}

private struct MascotPaletteKey: EnvironmentKey {
    static let defaultValue = MascotPalette()
}

extension EnvironmentValues {
    var mascotPalette: MascotPalette {
        get { self[MascotPaletteKey.self] }
        set { self[MascotPaletteKey.self] = newValue }
    }
}

// MARK: - Tvary

/// Chlupatý obrys. S pěti laloky je to tělo maskota, bez nich tlapka.
struct FurShape: Shape {
    var lobes = 0
    var depth: CGFloat = 0
    var teeth = 60
    var fur: CGFloat = 1.6

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let count = teeth * 2
        for step in 0..<count {
            let angle = Double(step) / Double(count) * 2 * .pi
            // Pravidelné zuby by vypadaly jako pila, délka chlupů proto kolísá.
            let wave = abs(sin(Double(step) * 12.9898) * 43_758.5453).truncatingRemainder(dividingBy: 1)
            let tuft = step.isMultiple(of: 2) ? fur * (0.4 + CGFloat(wave)) : 0
            let shape = 1 + depth * CGFloat(cos(Double(lobes) * angle))
            let x = (rect.width / 2 / (1 + depth) - fur) * shape + tuft
            let y = (rect.height / 2 / (1 + depth) - fur) * shape + tuft
            // Úhel se měří od vrcholu, první lalok míří nahoru.
            let point = CGPoint(x: rect.midX + x * CGFloat(sin(angle)), y: rect.midY - y * CGFloat(cos(angle)))
            if step == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.closeSubpath()
        return path
    }
}

/// Oblouk: kladné prohnutí je úsměv, záporné smutek.
struct ArcLine: Shape {
    var bend: CGFloat
    var animatableData: CGFloat {
        get { bend }
        set { bend = newValue }
    }

    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.midY - bend / 2))
            path.addQuadCurve(
                to: CGPoint(x: rect.maxX, y: rect.midY - bend / 2),
                control: CGPoint(x: rect.midX, y: rect.midY + bend * 1.5)
            )
        }
    }
}

/// Otevřená pusa jako na ikoně aplikace.
private struct GrinShape: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: rect.origin)
            path.addQuadCurve(
                to: CGPoint(x: rect.maxX, y: rect.minY), control: CGPoint(x: rect.midX, y: rect.minY + rect.height * 0.18)
            )
            path.addCurve(
                to: CGPoint(x: rect.midX, y: rect.maxY),
                control1: CGPoint(x: rect.maxX, y: rect.minY + rect.height * 0.6),
                control2: CGPoint(x: rect.midX + rect.width * 0.3, y: rect.maxY)
            )
            path.addCurve(
                to: rect.origin,
                control1: CGPoint(x: rect.midX - rect.width * 0.3, y: rect.maxY),
                control2: CGPoint(x: rect.minX, y: rect.minY + rect.height * 0.6)
            )
        }
    }
}

struct DropShape: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.midX, y: rect.minY))
            path.addCurve(
                to: CGPoint(x: rect.midX, y: rect.maxY),
                control1: CGPoint(x: rect.maxX, y: rect.midY), control2: CGPoint(x: rect.maxX + rect.width * 0.15, y: rect.maxY)
            )
            path.addCurve(
                to: CGPoint(x: rect.midX, y: rect.minY),
                control1: CGPoint(x: rect.minX - rect.width * 0.15, y: rect.maxY), control2: CGPoint(x: rect.minX, y: rect.midY)
            )
        }
    }
}

// MARK: - Maskot

struct MascotCharacter: View {
    /// Výška, ve které sedící maskot dosedá na podložku. Nohy visí pod ní.
    static let seatLine: CGFloat = 172

    let mood: MascotMood
    /// Snímek pohybu. 0 je klid, 2 mrknutí.
    let frame: Int
    let size: CGFloat

    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        MascotFigure(mood: mood, frame: frame)
            .environment(\.mascotPalette, renderingMode == .fullColor ? MascotPalette() : .tinted)
            .frame(width: 200, height: 200)
            .scaleEffect(size / 200)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

private struct MascotFigure: View {
    let mood: MascotMood
    let frame: Int
    @Environment(\.mascotPalette) private var palette

    /// Naklonění −1 až 1.
    private var sway: CGFloat { [0, 1, 0, -1][frame % 4] }
    private var isBlinking: Bool { frame % 4 == 2 }
    private var isUp: Bool { !frame.isMultiple(of: 2) }

    var body: some View {
        ZStack {
            if hasPawsBehind { paws }
            figure
            if !hasPawsBehind { paws }
            props
        }
        .rotationEffect(.degrees(tilt), anchor: .bottom)
        .offset(y: lift)
    }

    private var tilt: Double {
        switch mood {
        case .asleep: 4 + 2 * sway
        case .over: 3 * sway
        case .nervous: 1.5 * sway
        case .broke: -3 + sway
        case .noBudget: -5 + sway
        default: 4 * sway
        }
    }

    private var lift: CGFloat {
        switch mood {
        case .fresh: isUp ? -12 : 0
        case .over: isUp ? -5 : 0
        case .asleep, .broke: isUp ? 2 : 0
        case .noBudget: 0
        default: isUp ? -4 : 0
        }
    }

    // MARK: Tělo

    private var figure: some View {
        ZStack {
            FurShape(lobes: 5, depth: 0.095, teeth: 78, fur: 3)
                .fill(LinearGradient(
                    colors: [palette.light, palette.base, palette.deep],
                    startPoint: .init(x: 0.25, y: 0.05), endPoint: .init(x: 0.8, y: 1)
                ))
            tufts
            face.rotationEffect(.degrees(-4))
        }
        .frame(width: 172, height: 172)
        // Spící maskot klidně oddechuje, čekající vzdychá.
        .scaleEffect(x: isBreathing && isUp ? 1.03 : 1, y: isBreathing && isUp ? 0.97 : 1, anchor: .bottom)
        .position(x: 100, y: 106)
    }

    private var isBreathing: Bool { mood == .asleep || mood == .noBudget }

    /// Pár chomáčků srsti, ať tělo není hladké.
    private var tufts: some View {
        ForEach(Array(Self.tuftSpots.enumerated()), id: \.offset) { index, spot in
            ArcLine(bend: 4)
                .stroke(
                    index.isMultiple(of: 2) ? palette.light.opacity(0.9) : palette.deep.opacity(0.5),
                    style: StrokeStyle(lineWidth: 2.4, lineCap: .round)
                )
                .frame(width: 9, height: 6)
                .rotationEffect(.degrees(Double(index * 37 % 50) - 25))
                .position(spot)
        }
    }

    private static let tuftSpots: [CGPoint] = [
        .init(x: 72, y: 24), .init(x: 98, y: 34), .init(x: 22, y: 72), .init(x: 148, y: 78),
        .init(x: 36, y: 104), .init(x: 134, y: 112), .init(x: 48, y: 142), .init(x: 122, y: 146), .init(x: 84, y: 152)
    ]

    // MARK: Obličej

    private var face: some View {
        ZStack {
            eyes
            mouth
        }
    }

    @ViewBuilder
    private var eyes: some View {
        switch mood {
        case .chill:
            sunglasses
        case .asleep:
            pair { _ in
                ArcLine(bend: 9)
                    .stroke(palette.ink, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .frame(width: 24, height: 12)
            }
        case .over:
            brows(-22, y: 48)
            pair { wideEye(pupil: 9, look: CGSize(width: 5 * sway, height: isUp ? -2 : 3), diameter: 42, isLeft: $0) }
        case .nervous:
            brows(-14, y: 50)
            pair { wideEye(pupil: 14, look: CGSize(width: 7 * sway, height: 2), diameter: 36, isLeft: $0) }
        case .careful:
            pair { _ in
                pill.offset(x: 4 + 2 * sway, y: 5)
            }
            brows(12, y: 57)
        case .broke:
            brows(-18, y: 58)
            pair { _ in pill.scaleEffect(0.86) }
        case .noBudget:
            brows(-24, y: 52)
            pair { _ in sadEye }
        case .fresh, .away:
            pair { _ in pill }
        }
    }

    private func pair(@ViewBuilder _ eye: @escaping (_ isLeft: Bool) -> some View) -> some View {
        ForEach([true, false], id: \.self) { isLeft in
            eye(isLeft).position(x: isLeft ? 62 : 110, y: 80)
        }
    }

    private var pill: some View {
        Capsule()
            .fill(palette.ink)
            .frame(width: 20, height: isBlinking ? 5 : 30)
            .overlay(alignment: .top) {
                Circle()
                    .fill(palette.paper)
                    .frame(width: 6, height: 6)
                    .offset(x: 3, y: 5)
                    .opacity(isBlinking ? 0 : 1)
            }
    }

    private func wideEye(pupil: CGFloat, look: CGSize, diameter: CGFloat, isLeft: Bool) -> some View {
        Circle()
            .fill(palette.paper)
            .frame(width: diameter, height: diameter)
            .overlay {
                Circle().fill(palette.ink).frame(width: pupil, height: pupil).offset(look)
            }
            .scaleEffect(y: isBlinking ? 0.12 : 1)
            // Jedno oko je větší, výraz je tím vyděšenější.
            .scaleEffect(isLeft ? 1 : 0.9)
    }

    /// Velké lesklé oko jako před pláčem.
    private var sadEye: some View {
        Ellipse()
            .fill(palette.ink)
            .frame(width: 28, height: 34)
            .overlay {
                ZStack {
                    Circle().frame(width: 11, height: 11).offset(x: -4 + 2 * sway, y: -6)
                    Circle().frame(width: 6, height: 6).offset(x: 5 + 2 * sway, y: 7)
                }
                .foregroundStyle(palette.paper)
                .opacity(isBlinking ? 0 : 1)
            }
            .scaleEffect(y: isBlinking ? 0.16 : 1, anchor: .bottom)
    }

    private var brow: some View {
        Capsule().fill(palette.ink).frame(width: 22, height: 6)
    }

    /// Kladný úhel se mračí, záporný se bojí.
    private func brows(_ angle: Double, y: CGFloat) -> some View {
        ForEach([true, false], id: \.self) { isLeft in
            brow
                .rotationEffect(.degrees(isLeft ? angle : -angle))
                .position(x: isLeft ? 61 : 111, y: y - (isUp ? 3 : 0))
        }
    }

    private var sunglasses: some View {
        ZStack {
            Capsule().fill(palette.ink).frame(width: 112, height: 7).offset(y: -12)
            ForEach([-1.0, 1.0], id: \.self) { side in
                UnevenRoundedRectangle(
                    topLeadingRadius: 6, bottomLeadingRadius: 18, bottomTrailingRadius: 18, topTrailingRadius: 6
                )
                .fill(palette.ink)
                .overlay {
                    // Odlesk přejede přes skla.
                    Capsule()
                        .fill(palette.paper.opacity(0.55))
                        .frame(width: 5, height: 22)
                        .rotationEffect(.degrees(35))
                        .offset(x: -7 + 9 * sway, y: -1)
                }
                .clipped()
                .frame(width: 44, height: 32)
                .offset(x: 25 * side, y: 2)
            }
        }
        .position(x: 86, y: 80 - (isBlinking ? 7 : 0))
    }

    @ViewBuilder
    private var mouth: some View {
        Group {
            switch mood {
            case .fresh, .away:
                grin(width: 38, height: 25)
            case .chill:
                ArcLine(bend: 10)
                    .stroke(palette.ink, style: StrokeStyle(lineWidth: 5.5, lineCap: .round))
                    .frame(width: 32, height: 12)
                    .rotationEffect(.degrees(-8))
            case .careful:
                Capsule().fill(palette.ink).frame(width: 20, height: 5.5)
            case .nervous:
                // Zaťaté zuby.
                RoundedRectangle(cornerRadius: 8)
                    .fill(palette.paper)
                    .overlay {
                        Path { path in
                            path.move(to: CGPoint(x: 0, y: 9)); path.addLine(to: CGPoint(x: 40, y: 9))
                            for x in [10.0, 20, 30] {
                                path.move(to: CGPoint(x: x, y: 0)); path.addLine(to: CGPoint(x: x, y: 18))
                            }
                        }
                        .stroke(palette.ink, lineWidth: 2.5)
                    }
                    .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(palette.ink, lineWidth: 4) }
                    .frame(width: 40, height: 18)
            case .over:
                Ellipse()
                    .fill(palette.ink)
                    .overlay(alignment: .bottom) {
                        Ellipse().fill(palette.tongue).frame(width: 26, height: 16).offset(y: 5)
                    }
                    .clipShape(Ellipse())
                    .frame(width: 40, height: isUp ? 40 : 30)
            case .broke, .noBudget:
                ArcLine(bend: -10)
                    .stroke(palette.ink, style: StrokeStyle(lineWidth: 5.5, lineCap: .round))
                    .frame(width: 30, height: 12)
            case .asleep:
                Ellipse().fill(palette.ink).frame(width: isUp ? 13 : 9, height: isUp ? 15 : 9)
            }
        }
        // Minci ani peněženku pusa nepřekrývá.
        .position(x: 86, y: mood == .careful || mood == .broke ? 112 : 119)
    }

    private func grin(width: CGFloat, height: CGFloat) -> some View {
        GrinShape()
            .fill(palette.ink)
            .overlay(alignment: .bottom) {
                Ellipse().fill(palette.tongue).frame(width: width * 0.62, height: height * 0.6).offset(y: height * 0.22)
            }
            .clipShape(GrinShape())
            .frame(width: width, height: height)
    }

    // MARK: Tlapky

    /// Vykukující tlapky jsou za tělem, ostatní před ním.
    private var hasPawsBehind: Bool { mood == .fresh }

    private var pawSpots: (left: CGPoint, right: CGPoint, leftAngle: Double, rightAngle: Double) {
        switch mood {
        case .fresh:
            // Mává oběma.
            (.init(x: 18, y: isUp ? 46 : 62), .init(x: 182, y: isUp ? 44 : 58), -40, 40)
        case .chill:
            (.init(x: 32, y: 146), .init(x: 166, y: isUp ? 116 : 122), 20, -30)
        case .careful:
            // Objímá minci.
            (.init(x: 70, y: 176), .init(x: 132, y: 176), 25, -25)
        case .nervous:
            (.init(x: 78, y: 170 + 3 * sway), .init(x: 118, y: 170 - 3 * sway), 60, -60)
        case .over:
            // Drží se za hlavu.
            (.init(x: 30, y: 66 + 4 * sway), .init(x: 170, y: 62 - 4 * sway), 70, -70)
        case .broke:
            (.init(x: 52, y: 176), .init(x: 150, y: 176), 10, -10)
        case .asleep:
            (.init(x: 50, y: 174), .init(x: 78, y: 180), 10, 0)
        case .noBudget:
            // Jednou si podpírá tvář, druhou se opírá vedle sebe.
            (.init(x: 58, y: 146), .init(x: 170, y: 162), 52, 10)
        case .away:
            // Opírá se o okraj.
            (.init(x: 38, y: 176), .init(x: 158, y: isUp ? 168 : 176), 0, 0)
        }
    }

    private var paws: some View {
        let spots = pawSpots
        return ZStack {
            paw.rotationEffect(.degrees(spots.leftAngle)).position(spots.left)
            paw.rotationEffect(.degrees(spots.rightAngle)).position(spots.right)
        }
    }

    private var paw: some View {
        FurShape(teeth: 26, fur: 2.4)
            .fill(LinearGradient(colors: [palette.light, palette.base], startPoint: .top, endPoint: .bottom))
            .overlay {
                // Stín odlepí tlapku od těla stejné barvy.
                FurShape(teeth: 26, fur: 2.4).stroke(palette.deep.opacity(0.7), lineWidth: 1.8)
            }
            .frame(width: 44, height: 34)
    }

    // MARK: Rekvizity

    @ViewBuilder
    private var props: some View {
        switch mood {
        case .careful:
            coin.position(x: 101, y: 168 - (isUp ? 4 : 0))
        case .nervous, .over:
            sweat
        case .broke:
            wallet
        case .asleep:
            nightcap
        case .noBudget:
            legs
            tear
        case .fresh, .chill, .away:
            EmptyView()
        }
    }

    /// Nohy visí přes hranu a střídavě se houpou.
    private var legs: some View {
        ForEach([-1.0, 1.0], id: \.self) { side in
            FurShape(teeth: 30, fur: 2.4)
                .fill(LinearGradient(colors: [palette.deep, palette.base, palette.light], startPoint: .top, endPoint: .bottom))
                .overlay { FurShape(teeth: 30, fur: 2.4).stroke(palette.deep.opacity(0.7), lineWidth: 1.8) }
                .frame(width: 40, height: 56)
                .rotationEffect(.degrees(-6 * side + 14 * sway * side), anchor: .top)
                .position(x: 102 + 26 * side, y: 190)
        }
    }

    private var tear: some View {
        DropShape()
            .fill(Color(hex: 0x8FD3FF))
            .frame(width: 11, height: 16)
            .opacity(isUp ? 0.9 : 0)
            .position(x: 134, y: isUp ? 140 : 116)
    }

    private var coin: some View {
        Circle()
            .fill(Color(hex: 0xFFC531))
            .overlay { Circle().strokeBorder(Color(hex: 0xE39A12), lineWidth: 4) }
            .overlay {
                Text("Kč")
                    .font(.system(size: 18, weight: .black, design: .rounded))
                    .foregroundStyle(Color(hex: 0xA86400))
            }
            .frame(width: 46, height: 46)
            .rotationEffect(.degrees(10 * sway))
    }

    private var sweat: some View {
        let spots: [(CGFloat, CGFloat, CGFloat)] = [(44, 52, 13), (160, 60, 15), (150, 116, 11), (36, 100, 10)]
        return ForEach(spots.indices, id: \.self) { index in
            let spot = spots[index]
            // Kapky stékají, každá v jiný okamžik.
            let isLow = (frame + index).isMultiple(of: 2)
            DropShape()
                .fill(Color(hex: 0xBFF1FF))
                .frame(width: spot.2, height: spot.2 * 1.4)
                .opacity(isLow ? 1 : 0.65)
                .position(x: spot.0, y: spot.1 + (isLow ? 12 : 0))
        }
    }

    private var wallet: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 9)
                .fill(Color(hex: 0x6E3F22))
                .frame(width: 78, height: 40)
                .position(x: 101, y: 170)
            RoundedRectangle(cornerRadius: 9)
                .fill(Color(hex: 0x93582F))
                .frame(width: 78, height: 32)
                .position(x: 101, y: 178)
            Circle()
                .fill(Color(hex: 0xFFC531))
                .frame(width: 9, height: 9)
                .position(x: 128, y: 176)
            // Z prázdné peněženky vyletí mol.
            ZStack {
                ForEach([-1.0, 1.0], id: \.self) { side in
                    Ellipse()
                        .fill(Color(hex: 0xE9DFC9))
                        .frame(width: 17, height: isUp ? 12 : 20)
                        .rotationEffect(.degrees(28 * side))
                        .offset(x: 9 * side, y: -3)
                }
                Capsule().fill(Color(hex: 0x8A7A5C)).frame(width: 5, height: 17)
            }
            .rotationEffect(.degrees(18 * sway))
            .position(x: 164 + 9 * sway, y: isUp ? 42 : 58)
        }
    }

    private var nightcap: some View {
        ZStack {
            Path { path in
                path.move(to: CGPoint(x: 58, y: 46))
                path.addQuadCurve(to: CGPoint(x: 160, y: 22), control: CGPoint(x: 92, y: -20))
                path.addQuadCurve(to: CGPoint(x: 172, y: 62), control: CGPoint(x: 176, y: 36))
                path.addQuadCurve(to: CGPoint(x: 136, y: 42), control: CGPoint(x: 154, y: 36))
                path.closeSubpath()
            }
            .fill(LinearGradient(
                colors: [Color(hex: 0x8D7BFF), Color(hex: 0x5B45D6)], startPoint: .topLeading, endPoint: .bottomTrailing
            ))
            Capsule()
                .fill(palette.paper)
                .frame(width: 88, height: 17)
                .rotationEffect(.degrees(-4))
                .position(x: 97, y: 44)
            Circle()
                .fill(palette.paper)
                .frame(width: 21, height: 21)
                .position(x: 173 + 3 * sway, y: 66)
        }
    }
}
