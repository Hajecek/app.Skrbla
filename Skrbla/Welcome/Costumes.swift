//
//  Costumes.swift
//  Skrbla
//
//  Maskot ze startu a dva maskoti z tunelu času: rytíř a maskot z budoucnosti. Tělo je
//  společný plyš, obličeje a kostýmy se kreslí v bodech plátna 1024 × 1024 s počátkem mezi očima.
//

import SwiftUI

/// Co se maskotovi zrovna honí hlavou.
enum Feeling: Equatable {
    case calm, straining, shocked, puzzled, happy, beaten
    /// Odhodlaný do boje.
    case fierce
}

/// Vše, co se na maskotovi hýbe.
struct CostumePose: Equatable {
    var feeling = Feeling.calm
    /// Kam kouká, -1 až 1 na každé ose.
    var look = CGPoint.zero
    /// Rytíř má sklopené hledí, budoucnost zatemněný vizor.
    var isCovered = false
    /// Oči zavřené mrknutím.
    var isBlinking = false
    /// 1 když drží zbraň v ruce, mezi tím se tasí.
    var armed = 0.0
    /// Náklon čepele ve stupních, 0 míří vzhůru a kladný úhel na soupeře.
    var blade = 26.0
    /// 1 když se kryje štítem.
    var guarding = 0.0
    /// Čas pro vlání, blikání a svícení.
    var time: Double = 0
}

private let ink = Color(hex: 0x1E1931)

// MARK: - Maskot ze startu

/// V klidu se nesmí poznat od obrázku `Mascot`, který ukazuje start aplikace.
struct PlainMascot: View {
    let size: CGFloat
    var hue = Angle.zero
    var pose = CostumePose()

    var body: some View {
        PlushMascot(size: size, hue: hue) {
            Group {
                if pose.feeling == .calm {
                    ForEach([-1.0, 1.0], id: \.self) { side in
                        RoundedRectangle(cornerRadius: 48, style: .continuous)
                            .frame(width: 104, height: pose.isBlinking ? 22 : 148)
                            .offset(x: side * 122 + pose.look.x * 34, y: pose.look.y * 30)
                    }
                    OpenSmile()
                        .frame(width: 186, height: 118)
                        .offset(x: pose.look.x * 20, y: 206 + pose.look.y * 18)
                } else {
                    Group {
                        MascotEyes(pose: pose)
                        MascotMouth(feeling: pose.feeling)
                    }
                    .scaleEffect(1.14)
                    .offset(x: pose.look.x * 14, y: pose.look.y * 14)
                }
            }
            .foregroundStyle(ink)
        }
    }
}

// MARK: - Rytíř

struct KnightMascot: View {
    let size: CGFloat
    var pose = CostumePose()

    /// Kde drží provaz, od středu obrázku v násobcích velikosti.
    static let hand = CGPoint(x: 0.43, y: -0.035)

    var body: some View {
        ZStack {
            PlushCanvas(size: size) {
                KnightPlume(sway: sin(pose.time * 2.6))
                if pose.armed < 0.5 { KnightSword() }
            }
            PlushMascot(size: size) {
                KnightTabard()
                Group {
                    MascotEyes(pose: pose)
                    MascotMouth(feeling: pose.feeling)
                }
                .offset(x: 6 + pose.look.x * 8, y: pose.look.y * 8)
                KnightHelmet()
                KnightVisor(isDown: pose.isCovered)
                KnightShield(raised: pose.guarding).zIndex(pose.guarding > 0.3 ? 1 : 0)
                if pose.armed > 0 {
                    HeldSword()
                        .scaleEffect(min(1, pose.armed * 1.2))
                        .rotationEffect(.degrees(pose.blade + 5.6))
                        .offset(x: 452, y: 36)
                }
                KnightGauntlet()
            }
        }
        .frame(width: size, height: size)
    }
}

private enum Steel {
    static let plate = LinearGradient(
        stops: [
            .init(color: Color(hex: 0x76839A), location: 0),
            .init(color: Color(hex: 0xC9D3E0), location: 0.22),
            .init(color: Color(hex: 0xF7FAFD), location: 0.38),
            .init(color: Color(hex: 0xAFBBCB), location: 0.62),
            .init(color: Color(hex: 0x5D6980), location: 1)
        ],
        startPoint: .leading, endPoint: .trailing
    )
    static let gold = LinearGradient(
        colors: [Color(hex: 0xFFE68A), Color(hex: 0xF2B632), Color(hex: 0xB87512)],
        startPoint: .top, endPoint: .bottom
    )
    static let goldEdge = Color(hex: 0x7A4700)
}

private struct KnightHelmet: View {
    var body: some View {
        ZStack {
            HelmetShell()
                .fill(Steel.plate)
                .overlay {
                    // Spodek helmy je ve stínu, vršek chytá světlo.
                    HelmetShell().fill(LinearGradient(
                        colors: [.white.opacity(0.45), .clear, Color(hex: 0x2A3350).opacity(0.38)],
                        startPoint: .top, endPoint: .bottom
                    ))
                }
                .overlay { HelmetShell().stroke(ink, style: StrokeStyle(lineWidth: 13, lineJoin: .round)) }
            crest
            BrowTrim()
                .stroke(ink, style: StrokeStyle(lineWidth: 50, lineCap: .round))
            BrowTrim()
                .stroke(Steel.gold, style: StrokeStyle(lineWidth: 32, lineCap: .round))
            ForEach([-1.0, 1.0], id: \.self) { side in
                ForEach([20.0, 105, 185], id: \.self) { y in
                    Circle()
                        .fill(Steel.gold)
                        .stroke(ink, lineWidth: 6)
                        .frame(width: 26, height: 26)
                        .offset(x: side * (248 - y * 0.05), y: y)
                }
            }
        }
    }

    /// Hřeben přes střed helmy.
    private var crest: some View {
        Capsule()
            .fill(Steel.gold)
            .stroke(ink, lineWidth: 11)
            .frame(width: 58, height: 300)
            .offset(y: -330)
    }
}

/// Helma s otvorem pro obličej a lícnicemi po stranách.
private struct HelmetShell: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: -268, y: 232))
            path.addCurve(to: CGPoint(x: -282, y: -140), control1: CGPoint(x: -316, y: 110), control2: CGPoint(x: -304, y: -30))
            path.addCurve(to: CGPoint(x: 0, y: -482), control1: CGPoint(x: -262, y: -350), control2: CGPoint(x: -140, y: -478))
            path.addCurve(to: CGPoint(x: 282, y: -140), control1: CGPoint(x: 140, y: -478), control2: CGPoint(x: 262, y: -350))
            path.addCurve(to: CGPoint(x: 268, y: 232), control1: CGPoint(x: 304, y: -30), control2: CGPoint(x: 316, y: 110))
            path.addQuadCurve(to: CGPoint(x: 196, y: 214), control: CGPoint(x: 226, y: 262))
            path.addCurve(to: CGPoint(x: 206, y: -96), control1: CGPoint(x: 176, y: 110), control2: CGPoint(x: 190, y: 0))
            path.addQuadCurve(to: CGPoint(x: -206, y: -96), control: CGPoint(x: 0, y: -170))
            path.addCurve(to: CGPoint(x: -196, y: 214), control1: CGPoint(x: -190, y: 0), control2: CGPoint(x: -176, y: 110))
            path.addQuadCurve(to: CGPoint(x: -268, y: 232), control: CGPoint(x: -226, y: 262))
            path.closeSubpath()
        }
        .offsetBy(dx: rect.midX, dy: rect.midY)
    }
}

private struct BrowTrim: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: -262, y: -96))
            path.addQuadCurve(to: CGPoint(x: 262, y: -96), control: CGPoint(x: 0, y: -196))
        }
        .offsetBy(dx: rect.midX, dy: rect.midY)
    }
}

private struct KnightVisor: View {
    let isDown: Bool

    var body: some View {
        ZStack {
            VisorShape()
                .fill(Steel.plate)
                .overlay {
                    VisorShape().fill(LinearGradient(
                        colors: [.white.opacity(0.35), .clear, Color(hex: 0x2A3350).opacity(0.45)],
                        startPoint: .top, endPoint: .bottom
                    ))
                }
                .overlay { VisorShape().stroke(ink, style: StrokeStyle(lineWidth: 13, lineJoin: .round)) }
            // Průzor, za sklopeným hledím z něj svítí oči.
            Capsule()
                .fill(ink)
                .frame(width: 400, height: 58)
                .overlay {
                    HStack(spacing: 150) {
                        ForEach(0..<2, id: \.self) { _ in
                            Capsule().fill(.white).frame(width: 52, height: 24)
                        }
                    }
                    .opacity(isDown ? 1 : 0)
                }
                .offset(y: -44)
            HStack(spacing: 34) {
                ForEach(0..<5, id: \.self) { _ in Capsule().fill(ink).frame(width: 18, height: 64) }
            }
            .offset(y: 62)
        }
        .frame(width: 560, height: 300)
        // Zvednuté hledí leží na čele, vidět je z něj jen zmáčknutý pruh.
        .scaleEffect(x: isDown ? 1 : 0.86, y: isDown ? 1 : 0.56)
        .offset(y: isDown ? 34 : -262)
        .overlay {
            ForEach([-1.0, 1.0], id: \.self) { side in
                Circle()
                    .fill(Steel.gold)
                    .stroke(ink, lineWidth: 10)
                    .frame(width: 66, height: 66)
                    .offset(x: side * 282, y: -96)
            }
        }
        .animation(.spring(response: 0.32, dampingFraction: 0.55), value: isDown)
    }
}

private struct VisorShape: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.minY + 40))
            path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY + 40), control: CGPoint(x: rect.midX, y: rect.minY - 40))
            path.addCurve(
                to: CGPoint(x: rect.midX, y: rect.maxY),
                control1: CGPoint(x: rect.maxX + 6, y: rect.midY + 40),
                control2: CGPoint(x: rect.midX + 170, y: rect.maxY - 6)
            )
            path.addCurve(
                to: CGPoint(x: rect.minX, y: rect.minY + 40),
                control1: CGPoint(x: rect.midX - 170, y: rect.maxY - 6),
                control2: CGPoint(x: rect.minX - 6, y: rect.midY + 40)
            )
            path.closeSubpath()
        }
    }
}

/// Červený chochol, který vlaje dozadu.
private struct KnightPlume: View {
    let sway: Double

    var body: some View {
        ZStack {
            ForEach(0..<3, id: \.self) { index in
                let feather = Feather(bend: CGFloat(sway) * (26 + CGFloat(index) * 12))
                feather
                    .fill(LinearGradient(
                        colors: [Color(hex: 0xFF6B5E), Color(hex: 0xC9203A)], startPoint: .topLeading, endPoint: .bottomTrailing
                    ))
                    .overlay { feather.stroke(ink, style: StrokeStyle(lineWidth: 12, lineJoin: .round)) }
                    .rotationEffect(.degrees(Double(index) * 21 - 6 + sway * 2), anchor: .bottomTrailing)
                    .frame(width: 300, height: 250)
            }
        }
        .offset(x: -138, y: -560)
    }
}

private struct Feather: Shape {
    var bend: CGFloat

    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addCurve(
                to: CGPoint(x: rect.minX, y: rect.midY + bend),
                control1: CGPoint(x: rect.maxX - 10, y: rect.minY - 30),
                control2: CGPoint(x: rect.minX + 50, y: rect.minY - 20 + bend)
            )
            path.addCurve(
                to: CGPoint(x: rect.maxX, y: rect.maxY),
                control1: CGPoint(x: rect.minX + 110, y: rect.midY + 20 + bend * 0.5),
                control2: CGPoint(x: rect.maxX - 130, y: rect.maxY - 40)
            )
            path.closeSubpath()
        }
    }
}

/// Meč na zádech, za tělem je z něj vidět jílec a špička.
private struct KnightSword: View {
    var body: some View {
        ZStack {
            Capsule().fill(Steel.plate).stroke(ink, lineWidth: 12).frame(width: 62, height: 900).offset(y: 210)
            Capsule().fill(Color(hex: 0x8A4B22)).stroke(ink, lineWidth: 12).frame(width: 50, height: 170).offset(y: -320)
            Capsule().fill(Steel.gold).stroke(ink, lineWidth: 12).frame(width: 250, height: 54).offset(y: -226)
            Circle().fill(Steel.gold).stroke(ink, lineWidth: 12).frame(width: 84, height: 84).offset(y: -420)
        }
        .rotationEffect(.degrees(-42))
        .offset(x: -190, y: 20)
    }
}

/// Tasený meč, počátek má v rukojeti.
private struct HeldSword: View {
    var body: some View {
        ZStack {
            SwordBlade()
                .fill(Steel.plate)
                .stroke(ink, style: StrokeStyle(lineWidth: 13, lineJoin: .round))
                .frame(width: 78, height: 520)
                .overlay { Capsule().fill(.white.opacity(0.75)).frame(width: 12, height: 380).offset(x: -10, y: 20) }
                .offset(y: -350)
            Capsule().fill(Color(hex: 0x8A4B22)).stroke(ink, lineWidth: 12).frame(width: 48, height: 170)
            Capsule().fill(Steel.gold).stroke(ink, lineWidth: 12).frame(width: 230, height: 52).offset(y: -92)
            Circle().fill(Steel.gold).stroke(ink, lineWidth: 12).frame(width: 76, height: 76).offset(y: 96)
        }
    }
}

private struct SwordBlade: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX + 4, y: rect.minY + 70))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX - 4, y: rect.minY + 70))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.closeSubpath()
        }
    }
}

/// Červený varkoč přes spodek těla, ořízne se podle plyše.
private struct KnightTabard: View {
    var body: some View {
        ZStack {
            TabardShape()
                .fill(LinearGradient(
                    colors: [Color(hex: 0xE5384A), Color(hex: 0x9E1530)], startPoint: .top, endPoint: .bottom
                ))
            ForEach([-190.0, -60, 80, 210], id: \.self) { x in
                Capsule()
                    .fill(.black.opacity(0.13))
                    .frame(width: 24, height: 260)
                    .rotationEffect(.degrees(x * -0.03))
                    .offset(x: x, y: 420)
            }
            TabardEdge().stroke(ink, style: StrokeStyle(lineWidth: 50, lineCap: .round))
            TabardEdge().stroke(Steel.gold, style: StrokeStyle(lineWidth: 30, lineCap: .round))
        }
        .frame(width: 1024, height: 1024)
        .mask { BodyMask() }
        .overlay { CoinFace(size: 150).offset(x: 24, y: 392) }
    }
}

private struct TabardShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = TabardEdge().path(in: rect)
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY + 100))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY + 100))
        path.closeSubpath()
        return path
    }
}

private struct TabardEdge: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: -460, y: 236))
            path.addQuadCurve(to: CGPoint(x: 460, y: 236), control: CGPoint(x: 0, y: 366))
        }
        .offsetBy(dx: rect.midX, dy: rect.midY)
    }
}

/// Obrys plyše v souřadnicích plátna, oblečení se podle něj ořízne i s chlupatým okrajem.
private struct BodyMask: View {
    var body: some View {
        Image("MascotBlank")
            .resizable()
            .frame(width: 1024, height: 1024)
            .offset(x: 17, y: 35)
            .rotationEffect(.degrees(5.6))
    }
}

private struct KnightShield: View {
    /// 0 visí na boku, 1 ho drží před sebou.
    let raised: Double

    var body: some View {
        ShieldShape()
            .fill(Steel.gold)
            .overlay {
                ShieldShape()
                    .fill(LinearGradient(colors: [Color(hex: 0xF4F1E4), Color(hex: 0xC9C2AC)], startPoint: .top, endPoint: .bottom))
                    .padding(26)
            }
            .overlay {
                // Kříž přes štít, červený jako varkoč.
                ZStack {
                    Rectangle().frame(width: 46)
                    Rectangle().frame(height: 46).offset(y: -34)
                }
                .foregroundStyle(Color(hex: 0xC9203A))
                .mask { ShieldShape().padding(26) }
            }
            .overlay { ShieldShape().stroke(ink, style: StrokeStyle(lineWidth: 13, lineJoin: .round)) }
            .frame(width: 270, height: 320)
            .scaleEffect(1 + 0.45 * raised)
            .rotationEffect(.degrees(-8 + 16 * raised))
            .offset(x: -372 + 760 * raised, y: 130 - 100 * raised)
    }
}

private struct KnightGauntlet: View {
    var body: some View {
        ZStack {
            Capsule()
                .fill(Steel.plate)
                .stroke(ink, lineWidth: 12)
                .frame(width: 96, height: 176)
                .offset(x: -76)
            RoundedRectangle(cornerRadius: 62)
                .fill(Steel.plate)
                .stroke(ink, lineWidth: 12)
                .frame(width: 150, height: 144)
            VStack(spacing: 24) {
                ForEach(0..<3, id: \.self) { _ in Capsule().fill(ink.opacity(0.7)).frame(width: 74, height: 9) }
            }
            .offset(x: 26)
        }
        .rotationEffect(.degrees(8))
        .offset(x: 430, y: 40)
    }
}

// MARK: - Maskot z budoucnosti

struct FutureMascot: View {
    let size: CGFloat
    var pose = CostumePose()

    static let hand = CGPoint(x: -0.46, y: 0.04)

    var body: some View {
        PlushMascot(size: size, hue: .degrees(118)) {
            FutureSuit(time: pose.time)
            MascotMouth(feeling: pose.feeling)
                .offset(x: -14 + pose.look.x * 10, y: 6)
            FutureHeadset(time: pose.time)
            FutureVisor(pose: pose)
            if pose.armed > 0 {
                LightBlade(length: pose.armed)
                    .rotationEffect(.degrees(5.6 - pose.blade))
                    .offset(x: -430, y: 36)
            }
            FutureGlove()
            if pose.guarding > 0 { EnergyDome(strength: pose.guarding, time: pose.time) }
        }
        .frame(width: size, height: size)
    }
}

private enum Neon {
    static let cyan = Color(hex: 0x3DF5FF)
    static let magenta = Color(hex: 0xFF4FD8)
    static let shell = LinearGradient(
        stops: [
            .init(color: Color(hex: 0xFFFFFF), location: 0),
            .init(color: Color(hex: 0xE4E9F7), location: 0.45),
            .init(color: Color(hex: 0x9AA4C8), location: 1)
        ],
        startPoint: .topLeading, endPoint: .bottomTrailing
    )
}

/// Světelný meč, čepel z rukojeti vyjede podle `length`.
private struct LightBlade: View {
    let length: Double

    var body: some View {
        let reach = 560 * min(1, length)
        ZStack {
            Capsule().fill(Neon.magenta.opacity(0.35)).frame(width: 112, height: reach + 40).offset(y: -92 - reach / 2)
            Capsule().fill(Neon.magenta).stroke(ink.opacity(0.55), lineWidth: 8).frame(width: 66, height: reach).offset(y: -92 - reach / 2)
            Capsule().fill(.white).frame(width: 26, height: max(0, reach - 34)).offset(y: -92 - reach / 2)
            RoundedRectangle(cornerRadius: 18).fill(Color(hex: 0x3B3566)).stroke(ink, lineWidth: 12).frame(width: 62, height: 200)
            Capsule().fill(Neon.cyan).frame(width: 22, height: 60).offset(y: 58)
            RoundedRectangle(cornerRadius: 12).fill(Neon.shell).stroke(ink, lineWidth: 11).frame(width: 96, height: 44).offset(y: -92)
        }
    }
}

/// Silové pole ze šestiúhelníků.
private struct EnergyDome: View {
    let strength: Double
    let time: Double

    var body: some View {
        ZStack {
            Circle().fill(RadialGradient(
                colors: [.clear, Neon.cyan.opacity(0.12), Neon.cyan.opacity(0.5)], center: .center, startRadius: 240, endRadius: 600
            ))
            HexGrid()
                .stroke(Neon.cyan.opacity(0.55 + 0.25 * sin(time * 17)), lineWidth: 9)
                .mask { RadialGradient(colors: [.clear, .white], center: .center, startRadius: 330, endRadius: 600).clipShape(Circle()) }
            Circle().stroke(ink.opacity(0.7), lineWidth: 40)
            Circle().stroke(Neon.cyan, lineWidth: 24)
            Circle().trim(from: 0.52, to: 0.66).stroke(.white, style: StrokeStyle(lineWidth: 18, lineCap: .round)).padding(44)
        }
        .frame(width: 1180, height: 1180)
        .scaleEffect(0.7 + 0.3 * strength)
        .opacity(strength)
        .offset(x: 0, y: 40)
    }
}

private struct HexGrid: Shape {
    func path(in rect: CGRect) -> Path {
        let side: CGFloat = 92, width = side * sqrt(3)
        return Path { path in
            for row in 0...Int(rect.height / side / 1.5) + 1 {
                for column in 0...Int(rect.width / width) + 1 {
                    let center = CGPoint(
                        x: rect.minX + CGFloat(column) * width + (row.isMultiple(of: 2) ? 0 : width / 2), y: rect.minY + CGFloat(row) * side * 1.5
                    )
                    // Stačí tři strany, zbytek dokreslí sousedé.
                    path.addLines((0...3).map { corner in
                        let angle = CGFloat(corner) * .pi / 3 + .pi / 6
                        return CGPoint(x: center.x + cos(angle) * side, y: center.y + sin(angle) * side)
                    })
                }
            }
        }
    }
}

private struct FutureVisor: View {
    let pose: CostumePose

    var body: some View {
        let glass = VisorGlass()
        ZStack {
            glass
                .fill(LinearGradient(
                    colors: [Color(hex: 0x2B1B6B), Color(hex: 0x0A0E2C), Color(hex: 0x05203A)],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                ))
                .overlay {
                    // Řádky displeje.
                    VStack(spacing: 10) {
                        ForEach(0..<14, id: \.self) { _ in Rectangle().fill(Neon.cyan.opacity(0.07)).frame(height: 6) }
                    }
                }
                .overlay { eyes }
                .overlay {
                    // Odlesk skla.
                    HStack(spacing: 22) {
                        Rectangle().frame(width: 58)
                        Rectangle().frame(width: 20)
                    }
                    .foregroundStyle(.white.opacity(0.2))
                    .frame(height: 400)
                    .rotationEffect(.degrees(28))
                    .offset(x: 176)
                }
                .overlay {
                    // Zatemnění při psaní hesla.
                    Rectangle()
                        .fill(Color(hex: 0x05060F))
                        .overlay { Capsule().fill(Neon.magenta).frame(width: 330, height: 16).shadow(color: Neon.magenta, radius: 24) }
                        .opacity(pose.isCovered ? 1 : 0)
                }
                .clipShape(glass)
            glass.stroke(ink, lineWidth: 34)
            glass.stroke(
                LinearGradient(colors: [Neon.cyan, Color(hex: 0x8D7BFF), Neon.magenta], startPoint: .leading, endPoint: .trailing),
                lineWidth: 16
            )
        }
        .frame(width: 610, height: 262)
        .offset(y: 4)
        .animation(.easeInOut(duration: 0.18), value: pose.isCovered)
    }

    private var eyes: some View {
        LedEyes(pose: pose)
            .offset(x: -16 + pose.look.x * 34, y: pose.look.y * 22)
    }
}

struct VisorGlass: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.midY - 20))
            path.addCurve(
                to: CGPoint(x: rect.maxX, y: rect.midY - 20),
                control1: CGPoint(x: rect.minX + 20, y: rect.minY - 40), control2: CGPoint(x: rect.maxX - 20, y: rect.minY - 40)
            )
            path.addCurve(
                to: CGPoint(x: rect.midX + 60, y: rect.maxY - 18),
                control1: CGPoint(x: rect.maxX + 6, y: rect.maxY - 10), control2: CGPoint(x: rect.midX + 180, y: rect.maxY + 4)
            )
            path.addQuadCurve(to: CGPoint(x: rect.midX - 60, y: rect.maxY - 18), control: CGPoint(x: rect.midX, y: rect.maxY - 52))
            path.addCurve(
                to: CGPoint(x: rect.minX, y: rect.midY - 20),
                control1: CGPoint(x: rect.midX - 180, y: rect.maxY + 4), control2: CGPoint(x: rect.minX - 6, y: rect.maxY - 10)
            )
            path.closeSubpath()
        }
    }
}

/// Oči svítící na vizoru.
struct LedEyes: View {
    let pose: CostumePose
    var light = Neon.cyan

    var body: some View {
        ZStack {
            ForEach([-1.0, 1.0], id: \.self) { side in
                eye(side).offset(x: side * 122)
            }
        }
        .foregroundStyle(light)
        .shadow(color: light.opacity(0.9), radius: 26)
    }

    @ViewBuilder
    private func eye(_ side: Double) -> some View {
        let line = StrokeStyle(lineWidth: 30, lineCap: .round, lineJoin: .round)
        if pose.isBlinking, pose.feeling != .beaten {
            Capsule().frame(width: 96, height: 18)
        } else {
            switch pose.feeling {
            case .calm:
                Capsule().frame(width: 76, height: 118)
            case .shocked:
                Circle().stroke(style: StrokeStyle(lineWidth: 26)).frame(width: 110, height: 110)
            case .straining:
                // > <
                Chevron(pointsRight: side < 0).stroke(style: line).frame(width: 74, height: 88)
            case .happy:
                Arc().stroke(style: line).frame(width: 104, height: 54)
            case .fierce:
                Glare(slopesRight: side < 0).frame(width: 92, height: 108)
            case .beaten:
                ZStack {
                    Capsule().frame(width: 28, height: 124).rotationEffect(.degrees(45))
                    Capsule().frame(width: 28, height: 124).rotationEffect(.degrees(-45))
                }
            case .puzzled:
                if side < 0 {
                    Capsule().frame(width: 76, height: 118)
                } else {
                    Text("?").font(.system(size: 170, weight: .black, design: .rounded))
                }
            }
        }
    }
}

/// Sluchátka přes hlavu s anténou.
private struct FutureHeadset: View {
    let time: Double

    var body: some View {
        ZStack {
            Capsule().fill(Neon.shell).stroke(ink, lineWidth: 10)
                .frame(width: 26, height: 190)
                .rotationEffect(.degrees(16))
                .offset(x: 322, y: -230)
            Circle()
                .fill(Neon.magenta)
                .stroke(ink, lineWidth: 10)
                .frame(width: 66, height: 66)
                .shadow(color: Neon.magenta, radius: 14 + 26 * (0.5 + 0.5 * sin(time * 5)))
                .offset(x: 350, y: -330)
            HeadBand().stroke(ink, style: StrokeStyle(lineWidth: 76, lineCap: .round))
            HeadBand().stroke(Neon.shell, style: StrokeStyle(lineWidth: 52, lineCap: .round))
            HeadBand().stroke(Neon.cyan, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                .shadow(color: Neon.cyan, radius: 14)
            ForEach([-1.0, 1.0], id: \.self) { side in
                RoundedRectangle(cornerRadius: 56)
                    .fill(Neon.shell)
                    .stroke(ink, lineWidth: 12)
                    .frame(width: 118, height: 220)
                    .overlay {
                        Circle()
                            .fill(Color(hex: 0x141433))
                            .overlay { Circle().strokeBorder(Neon.cyan, lineWidth: 13).shadow(color: Neon.cyan, radius: 14) }
                            .frame(width: 80, height: 80)
                    }
                    .offset(x: side * 316, y: -6)
            }
        }
    }
}

private struct HeadBand: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: -312, y: -90))
            path.addCurve(to: CGPoint(x: 312, y: -90), control1: CGPoint(x: -250, y: -510), control2: CGPoint(x: 250, y: -510))
        }
        .offsetBy(dx: rect.midX, dy: rect.midY)
    }
}

/// Bílý skafandr s neonovými švy a hologramem mince.
private struct FutureSuit: View {
    let time: Double

    var body: some View {
        ZStack {
            TabardShape().fill(Neon.shell)
            TabardShape().fill(LinearGradient(colors: [.clear, Color(hex: 0x4B3FA0).opacity(0.45)], startPoint: .center, endPoint: .bottom))
            ForEach([-1.0, 1.0], id: \.self) { side in
                SuitSeam()
                    .stroke(Neon.cyan, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                    .shadow(color: Neon.cyan, radius: 12)
                    .scaleEffect(x: side)
            }
            TabardEdge().stroke(ink, style: StrokeStyle(lineWidth: 58, lineCap: .round))
            TabardEdge().stroke(Color(hex: 0x3B3566), style: StrokeStyle(lineWidth: 36, lineCap: .round))
            TabardEdge().stroke(Neon.magenta, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                .shadow(color: Neon.magenta, radius: 14)
        }
        .frame(width: 1024, height: 1024)
        .mask { BodyMask() }
        .overlay {
            Circle()
                .fill(Color(hex: 0x141433))
                .stroke(ink, lineWidth: 10)
                .overlay {
                    Text("Kč")
                        .font(.system(size: 64, weight: .black, design: .rounded))
                        .foregroundStyle(Neon.cyan)
                        .shadow(color: Neon.cyan, radius: 10 + 10 * (0.5 + 0.5 * sin(time * 3)))
                }
                .overlay { Circle().strokeBorder(Neon.cyan, lineWidth: 10).padding(8) }
                .frame(width: 146, height: 146)
                .offset(x: 24, y: 392)
        }
    }
}

private struct SuitSeam: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: 170, y: 330))
            path.addLine(to: CGPoint(x: 190, y: 400))
            path.addLine(to: CGPoint(x: 290, y: 430))
            path.addLine(to: CGPoint(x: 310, y: 560))
        }
        .offsetBy(dx: rect.midX, dy: rect.midY)
    }
}

private struct FutureGlove: View {
    var body: some View {
        ZStack {
            Capsule()
                .fill(Color(hex: 0x3B3566))
                .stroke(ink, lineWidth: 12)
                .frame(width: 74, height: 170)
                .offset(x: 78)
            RoundedRectangle(cornerRadius: 64)
                .fill(Neon.shell)
                .stroke(ink, lineWidth: 12)
                .frame(width: 148, height: 144)
            Circle()
                .fill(Neon.cyan)
                .stroke(ink, lineWidth: 9)
                .frame(width: 62, height: 62)
                .shadow(color: Neon.cyan, radius: 26)
                .offset(x: -30)
        }
        .rotationEffect(.degrees(4))
        .offset(x: -416, y: 36)
    }
}

// MARK: - Obličej

private struct MascotEyes: View {
    let pose: CostumePose

    var body: some View {
        ZStack {
            ForEach([-1.0, 1.0], id: \.self) { side in
                eye(side)
                    .offset(x: side * 100 + pose.look.x * 16, y: pose.look.y * 16)
                brow(side)
            }
        }
        .foregroundStyle(ink)
    }

    @ViewBuilder
    private func eye(_ side: Double) -> some View {
        let line = StrokeStyle(lineWidth: 30, lineCap: .round, lineJoin: .round)
        if pose.isBlinking, pose.feeling != .beaten {
            Capsule().frame(width: 96, height: 22).offset(y: 14)
        } else {
            switch pose.feeling {
            case .calm, .puzzled:
                bead(width: 96, height: 146)
            case .shocked:
                Circle()
                    .fill(.white)
                    .stroke(ink, lineWidth: 16)
                    .frame(width: 130, height: 130)
                    .overlay { Circle().fill(ink).frame(width: 54, height: 54).offset(x: pose.look.x * 26, y: pose.look.y * 24) }
            case .straining:
                Chevron(pointsRight: side < 0).stroke(style: line).frame(width: 78, height: 90)
            case .happy:
                Arc().stroke(style: line).frame(width: 106, height: 56)
            case .fierce:
                Glare(slopesRight: side < 0)
                    .frame(width: 104, height: 126)
                    .overlay(alignment: .center) { Circle().fill(.white.opacity(0.9)).frame(width: 28, height: 28).offset(x: -14, y: 4) }
            case .beaten:
                ZStack {
                    Capsule().frame(width: 28, height: 126).rotationEffect(.degrees(45))
                    Capsule().frame(width: 28, height: 126).rotationEffect(.degrees(-45))
                }
            }
        }
    }

    private func bead(width: CGFloat, height: CGFloat) -> some View {
        Capsule()
            .frame(width: width, height: height)
            .overlay(alignment: .topLeading) {
                Circle().fill(.white.opacity(0.9)).frame(width: 30, height: 30).offset(x: 20, y: 24)
            }
    }

    /// Jedno obočí nahoře, že tomu nerozumí.
    @ViewBuilder
    private func brow(_ side: Double) -> some View {
        if pose.feeling == .puzzled {
            Capsule()
                .frame(width: 116, height: 26)
                .rotationEffect(.degrees(side < 0 ? 12 : 10))
                .offset(x: side * 104, y: side < 0 ? -84 : -126)
        }
    }
}

struct MascotMouth: View {
    let feeling: Feeling

    var body: some View {
        Group {
            switch feeling {
            case .calm:
                OpenSmile().fill(ink).frame(width: 150, height: 74)
            case .happy:
                OpenSmile().fill(ink)
                    .overlay { Ellipse().fill(Color(hex: 0xFF6F7D)).frame(width: 110, height: 80).offset(y: 52) }
                    .clipShape(OpenSmile())
                    .frame(width: 210, height: 124)
            case .straining, .fierce:
                // Zaťaté zuby.
                RoundedRectangle(cornerRadius: 30)
                    .fill(.white)
                    .overlay {
                        ZStack {
                            HStack(spacing: 30) { ForEach(0..<4, id: \.self) { _ in Rectangle().frame(width: 8) } }
                            Rectangle().frame(height: 8)
                        }
                        .foregroundStyle(ink)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 30))
                    .overlay { RoundedRectangle(cornerRadius: 30).stroke(ink, lineWidth: 14) }
                    .frame(width: 180, height: 76)
            case .shocked:
                Ellipse().fill(ink)
                    .overlay(alignment: .bottom) { Ellipse().fill(Color(hex: 0xFF6F7D)).frame(width: 54, height: 34).offset(y: -8) }
                    .frame(width: 88, height: 112)
            case .puzzled:
                Wiggle().stroke(ink, style: StrokeStyle(lineWidth: 26, lineCap: .round)).frame(width: 140, height: 30)
            case .beaten:
                Arc().stroke(ink, style: StrokeStyle(lineWidth: 26, lineCap: .round)).frame(width: 130, height: 46)
            }
        }
        .offset(y: 196)
    }
}

private struct OpenSmile: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            path.addCurve(
                to: CGPoint(x: rect.minX, y: rect.minY),
                control1: CGPoint(x: rect.maxX - 8, y: rect.maxY * 1.32), control2: CGPoint(x: rect.minX + 8, y: rect.maxY * 1.32)
            )
        }
    }
}

private struct Arc: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.maxY), control: CGPoint(x: rect.midX, y: rect.minY - rect.height))
        }
    }
}

private struct Chevron: Shape {
    let pointsRight: Bool

    func path(in rect: CGRect) -> Path {
        Path { path in
            let open = pointsRight ? rect.minX : rect.maxX
            path.move(to: CGPoint(x: open, y: rect.minY))
            path.addLine(to: CGPoint(x: pointsRight ? rect.maxX : rect.minX, y: rect.midY))
            path.addLine(to: CGPoint(x: open, y: rect.maxY))
        }
    }
}

/// Oko s víčkem šikmo dolů ke kořeni nosu.
private struct Glare: Shape {
    let slopesRight: Bool

    func path(in rect: CGRect) -> Path {
        let high = rect.minY, low = rect.minY + rect.height * 0.42
        let round = rect.width / 2
        return Path { path in
            path.move(to: CGPoint(x: rect.minX, y: slopesRight ? high : low))
            path.addLine(to: CGPoint(x: rect.maxX, y: slopesRight ? low : high))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - round))
            path.addArc(
                center: CGPoint(x: rect.midX, y: rect.maxY - round), radius: round, startAngle: .zero, endAngle: .degrees(180), clockwise: false
            )
            path.closeSubpath()
        }
    }
}

private struct Wiggle: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.midY))
            path.addCurve(
                to: CGPoint(x: rect.maxX, y: rect.midY),
                control1: CGPoint(x: rect.minX + rect.width * 0.35, y: rect.minY - rect.height),
                control2: CGPoint(x: rect.maxX - rect.width * 0.35, y: rect.maxY + rect.height)
            )
        }
    }
}

// MARK: - Mince

/// Líc zlaté mince, o kterou se přetahují.
struct CoinFace: View {
    let size: CGFloat

    var body: some View {
        Circle()
            .fill(Steel.gold)
            .overlay { Circle().strokeBorder(Color(hex: 0xFFF3B8).opacity(0.8), lineWidth: size * 0.05).padding(size * 0.09) }
            .overlay {
                Text("Kč")
                    .font(.system(size: size * 0.4, weight: .black, design: .rounded))
                    .foregroundStyle(Steel.goldEdge)
            }
            .overlay { Circle().stroke(ink, lineWidth: size * 0.07) }
            .frame(width: size, height: size)
    }
}

#Preview {
    VStack {
        ForEach([Feeling.calm, .fierce, .shocked, .puzzled], id: \.self) { feeling in
            HStack {
                KnightMascot(size: 170, pose: CostumePose(feeling: feeling, armed: feeling == .fierce ? 1 : 0))
                FutureMascot(size: 170, pose: CostumePose(feeling: feeling, armed: feeling == .fierce ? 1 : 0))
            }
        }
    }
}
