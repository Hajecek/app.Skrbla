//
//  OnboardingWorlds.swift
//  Skrbla
//
//  Pozadí scén a vlna barvy, která je přelévá. Každá scéna má jednu barvu a jeden tichý vzor.
//  Stejnou barvu má tlačítko, které do ní vede, takže vlna vypadá, jako by z něj vytekla.
//

import SwiftUI

struct OnboardingWorld {
    let base: Color
    /// Písmo a čáry na pozadí.
    let ink: Color
}

extension OnboardingPlay.Step {
    var world: OnboardingWorld {
        switch self {
        case .hello, .finale: OnboardingWorld(base: SkrblaTheme.lime, ink: SkrblaTheme.ink)
        case .payday: OnboardingWorld(base: Color(hex: 0xFF9CCB), ink: SkrblaTheme.ink)
        // Oranžová patří v aplikaci jídlu.
        case .expense: OnboardingWorld(base: ExpenseCategory.food.color, ink: SkrblaTheme.ink)
        case .receipt: OnboardingWorld(base: Color(hex: 0x0A5566), ink: .white)
        case .split: OnboardingWorld(base: Color(hex: 0x7B3FF2), ink: .white)
        case .lineup: OnboardingWorld(base: Color(hex: 0xFFC629), ink: SkrblaTheme.ink)
        case .assistant: OnboardingWorld(base: Color(hex: 0x141B5C), ink: .white)
        case .lock: OnboardingWorld(base: Color(hex: 0xC4213D), ink: .white)
        case .budget: OnboardingWorld(base: Color(hex: 0x62BDFF), ink: SkrblaTheme.ink)
        }
    }
}

/// Pozadí scény přes celou obrazovku.
struct WorldView: View {
    let step: OnboardingPlay.Step
    let play: OnboardingPlay
    /// Kde je na obrazovce jeviště.
    let stage: StageFrame
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            step.world.base
            switch step {
            case .hello, .finale: Sunburst(center: stage.point(180, 232))
            case .payday: PaydaySky(chase: play.chase, caught: play.caught.count)
            case .expense: Tablecloth()
            case .receipt: Barcode()
            case .split:
                FriendsHalf(share: play.isShared || reduceMotion ? 1 : play.isOverPizza ? 0.14 : 0, seam: stage.point(180, 0).x)
                    .fill(Color(hex: 0xCF2378))
                    .opacity(play.isShared || !reduceMotion ? 1 : 0)
                    .animation(.spring(response: 0.6, dampingFraction: 0.74), value: play.isShared)
                    .animation(.spring(response: 0.35, dampingFraction: 0.7), value: play.isOverPizza)
            case .lineup: MugshotWall(stage: stage)
            case .assistant:
                NightSky(pull: play.pull, isAwake: play.talk > .asleep, stage: stage.frame)
                AssistantGlow(strength: glow)
            case .lock: AlarmRoom(isLocked: play.isLocked, stage: stage)
            case .budget: BudgetSky(comfort: play.comfort)
            }
        }
        .accessibilityHidden(true)
    }

    private var glow: Double {
        switch play.talk {
        case .asleep: 0
        case .awake: 0.45
        case .asked, .thinking: 1
        case .answered: 0.3
        }
    }
}

/// Převod bodů jeviště na body obrazovky.
struct StageFrame: Equatable {
    var frame = CGRect(x: 0, y: 120, width: 400, height: 430)

    static let size = CGSize(width: 360, height: 430)

    var scale: CGFloat { Self.scale(for: frame.size) }

    static func scale(for space: CGSize) -> CGFloat {
        max(0.2, min(space.width / size.width, space.height / size.height, 1.5))
    }

    func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
        CGPoint(x: frame.midX + (x - Self.size.width / 2) * scale, y: frame.midY + (y - Self.size.height / 2) * scale)
    }
}

/// Náhoda, která při každém kreslení vyjde stejně.
func scatter(_ index: Int, _ salt: Double) -> Double {
    let value = sin(Double(index) * 127.1 + salt * 311.7) * 43758.5453
    return value - value.rounded(.down)
}

// MARK: - Vlna

/// Barva, která se rozlije přes celou obrazovku.
struct FloodShape: Shape {
    /// 0 nikde, 1 všude.
    var progress: Double
    /// Odkud vytéká. Tlačítko se nejdřív nafoukne celé, z bodu vyrazí kapka.
    let source: CGRect

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        guard progress < 1 else { return Path(rect.insetBy(dx: -2, dy: -2)) }
        guard progress > 0 else { return Path() }
        let corners = [(rect.minX, rect.minY), (rect.maxX, rect.minY), (rect.minX, rect.maxY), (rect.maxX, rect.maxY)]
        let reach = (corners.map { hypot($0.0 - source.midX, $0.1 - source.midY) }.max() ?? 0) + 40
        let round = source.height / 2, spread = max(0, reach - round) * progress, radius = round + spread
        // Rovný prostředek kapsle se cestou ztratí a zbude kulatá vlna.
        let straight = max(0, source.width / 2 - round) * (1 - Ease.inOut(progress / 0.35))
        // Okraj se rozvlní, až když se vlna rozjede, a u konce se uklidní.
        let wave = min(spread * 0.12, 32) * (1 - progress * 0.5)
        // Body jdou po obvodu stejně daleko od sebe, jinak by se vlnky nahustily do rohů kapsle.
        let quarter = straight + radius * .pi / 2
        return Path { path in
            path.addLines((0..<144).map { step in
                let turn = Double(step) * .pi / 72
                let edge = radius + wave * (sin(turn * 5 + progress * 5) + 0.5 * sin(turn * 3 - progress * 8))
                // Od boku vede oblouk a za ním rovina, zbylé tři čtvrtiny jsou zrcadlové.
                let way = quarter * (1 - abs(Double(step % 72) / 36 - 1))
                let angle = min(way / radius, .pi / 2)
                let x = straight - (way - angle * radius) + cos(angle) * edge, y = sin(angle) * edge
                return CGPoint(x: source.midX + (cos(turn) < 0 ? -x : x), y: source.midY + (sin(turn) < 0 ? -y : y))
            })
            path.closeSubpath()
        }
    }
}

// MARK: - Vzory

/// Paprsky, které se pomalu točí za maskotem.
private struct Sunburst: View {
    let center: CGPoint
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate
            Canvas { context, size in
                let turn = reduceMotion ? 0 : (time * 0.05).truncatingRemainder(dividingBy: 2 * .pi)
                let reach = hypot(size.width, size.height)
                var rays = Path()
                for index in 0..<14 {
                    let angle = Double(index) * .pi / 7 + turn
                    rays.move(to: center)
                    for side in [-1.0, 1] {
                        rays.addLine(to: CGPoint(
                            x: center.x + cos(angle + side * .pi / 28) * reach, y: center.y + sin(angle + side * .pi / 28) * reach
                        ))
                    }
                    rays.closeSubpath()
                }
                context.fill(rays, with: .color(Color(hex: 0xB3DE07)))
                // Těsně kolem maskota paprsky zmizí, ať je kolem něj klid.
                context.fill(Path(CGRect(origin: .zero, size: size)), with: .radialGradient(
                    Gradient(colors: [Color(hex: 0xDCFF5C), SkrblaTheme.lime.opacity(0)]), center: center, startRadius: 40, endRadius: 250
                ))
            }
        }
    }
}

/// Růžová nálada v den výplaty. Fouká vítr a s každou korunou, která uletí, svět zešedne.
private struct PaydaySky: View {
    let chase: OnboardingPlay.Chase
    let caught: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var gloom: Double {
        switch chase {
        case .waiting: 0
        case .flying: 0.45
        case .over: 1 - Double(caught) / Double(OnboardingStory.runaways.count)
        }
    }

    var body: some View {
        ZStack {
            Color(hex: 0xFF9CCB).mix(with: Color(hex: 0xB7ACB6), by: gloom)
            TimelineView(.animation(minimumInterval: 1 / 40, paused: reduceMotion || chase == .over)) { timeline in
                let time = timeline.date.timeIntervalSinceReferenceDate
                Canvas { context, size in
                    for index in 0..<9 {
                        let length = 2.2 + scatter(index, 1) * 1.6
                        // Bez pohybu zůstane každá čára stát jinde, jinak by se srovnaly pod sebe.
                        let share = reduceMotion
                            ? 0.2 + 0.6 * (Double(index) * 0.62).truncatingRemainder(dividingBy: 1)
                            : ((time + scatter(index, 2) * 9) / length).truncatingRemainder(dividingBy: 1)
                        let y = size.height * (0.12 + 0.86 * (Double(index) + 0.5) / 9), rise = 90 + scatter(index, 3) * 120
                        let gust = Path { path in
                            path.move(to: CGPoint(x: -60, y: y))
                            path.addCurve(
                                to: CGPoint(x: size.width + 80, y: y - rise),
                                control1: CGPoint(x: size.width * 0.4, y: y - rise * 0.9), control2: CGPoint(x: size.width * 0.6, y: y + 40)
                            )
                        }
                        // Čára proletí po dráze zleva doprava.
                        context.stroke(
                            gust.trimmedPath(from: max(0, share * 1.3 - 0.3), to: min(1, share * 1.3)),
                            with: .color(.white.opacity(0.42 * sin(share * .pi))), style: StrokeStyle(lineWidth: 4, lineCap: .round)
                        )
                    }
                }
            }
            .opacity(chase == .flying ? 1 : chase == .waiting ? 0.5 : 0)
        }
        .animation(chase == .flying ? .easeIn(duration: PaydayFlight.length) : .easeOut(duration: 0.7), value: gloom)
        .animation(.easeOut(duration: 0.4), value: chase)
    }
}

/// Stěna, u které se fotí podezřelí. Místo výšky se na ní měří útrata.
private struct MugshotWall: View {
    let stage: StageFrame

    var body: some View {
        Canvas { context, size in
            let ground = stage.point(0, LineupSpots.floor).y, scale = stage.scale
            // Vedle jeviště na šířku jsou slova, před nimi se čáry vytratí.
            let edge = stage.frame.maxX > size.width * 0.8 ? size.width : stage.frame.maxX
            context.fill(Path(CGRect(x: 0, y: ground, width: size.width, height: size.height)), with: .color(Color(hex: 0xF7B500)))
            context.fill(Path(CGRect(x: 0, y: 0, width: size.width, height: ground)), with: .radialGradient(
                Gradient(colors: [Color(hex: 0xFFE27A), Color(hex: 0xFFC629).opacity(0)]), center: stage.point(180, 90), startRadius: 20, endRadius: 330 * scale
            ))
            for amount in stride(from: 250, through: 2_500, by: 250) {
                let y = stage.point(0, LineupSpots.y(Double(amount))).y, isMain = amount.isMultiple(of: 500)
                let ink = SkrblaTheme.ink.opacity(isMain ? 0.2 : 0.1), fade = Gradient(stops: [
                    .init(color: ink, location: 0.8), .init(color: edge < size.width ? ink.opacity(0) : ink, location: 1)
                ])
                context.fill(
                    Path(CGRect(x: 0, y: y, width: edge, height: isMain ? 2.5 : 1.2)),
                    with: .linearGradient(fade, startPoint: .zero, endPoint: CGPoint(x: edge, y: 0))
                )
                // Nejnižší částku by krajní hlavy stejně zakryly.
                guard isMain, (1_000...2_000).contains(amount) else { continue }
                let label = context.resolve(
                    Text(OnboardingStory.money(amount)).font(.system(size: 11.5 * scale, weight: .heavy, design: .rounded))
                        .foregroundStyle(SkrblaTheme.ink.opacity(0.55))
                )
                context.draw(label, at: CGPoint(x: max(10, stage.point(6, 0).x), y: y - 3), anchor: .bottomLeading)
                context.draw(label, at: CGPoint(x: min(edge - 10, stage.point(354, 0).x), y: y - 3), anchor: .bottomTrailing)
            }
        }
    }
}

/// Kostkovaný ubrus z pizzerie.
private struct Tablecloth: View {
    var body: some View {
        Canvas { context, size in
            let check: CGFloat = 46, reach = hypot(size.width, size.height) / 2 + check
            context.translateBy(x: size.width / 2, y: size.height / 2)
            context.rotate(by: .degrees(-9))
            for start in stride(from: -reach, to: reach, by: check * 2) {
                for stripe in [
                    CGRect(x: start, y: -reach, width: check, height: reach * 2), CGRect(x: -reach, y: start, width: reach * 2, height: check)
                ] {
                    context.fill(Path(stripe), with: .color(.white.opacity(0.11)))
                }
            }
        }
    }
}

/// Čárový kód přes celou stěnu.
private struct Barcode: View {
    var body: some View {
        Canvas { context, size in
            var x: CGFloat = -6
            var index = 0
            while x < size.width {
                let bar = 3 + scatter(index, 1) * 17
                context.fill(Path(CGRect(x: x, y: 0, width: bar, height: size.height)), with: .color(.white.opacity(0.045)))
                x += bar + 4 + scatter(index, 2) * 15
                index += 1
            }
        }
    }
}

/// Půlka stolu, kterou zabere Eva.
private struct FriendsHalf: Shape {
    /// 0 nic, 1 celá pravá strana.
    var share: CGFloat
    /// Kde leží střed pizzy.
    let seam: CGFloat

    var animatableData: CGFloat {
        get { share }
        set { share = newValue }
    }

    func path(in rect: CGRect) -> Path {
        guard share > 0.001 else { return Path() }
        let edge = rect.maxX + 24 - (rect.maxX + 24 - seam) * share
        return Path { path in
            path.addLines(stride(from: rect.minY - 4, through: rect.maxY + 4, by: 6).map { y in
                CGPoint(x: edge + 9 * sin(y / 34) + 4 * sin(y / 13), y: y)
            })
            path.addLine(to: CGPoint(x: rect.maxX + 40, y: rect.maxY + 4))
            path.addLine(to: CGPoint(x: rect.maxX + 40, y: rect.minY - 4))
            path.closeSubpath()
        }
    }
}

/// Noc s hvězdami. Stažením se shora rozední.
private struct NightSky: View {
    let pull: CGFloat
    let isAwake: Bool
    /// Nad jevištěm a pod ním jsou slova, tam hvězdy skoro zhasnou.
    let stage: CGRect
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: 0x0E1346), Color(hex: 0x2A2C8C)], startPoint: .top, endPoint: .bottom)
            TimelineView(.animation(minimumInterval: 1 / 20, paused: reduceMotion)) { timeline in
                let time = timeline.date.timeIntervalSinceReferenceDate
                Canvas { context, size in
                    for index in 0..<54 {
                        let radius = 0.8 + scatter(index, 1) * 1.7
                        let glow = 0.35 + 0.65 * (0.5 + 0.5 * sin(time * (0.8 + scatter(index, 2) * 1.6) + Double(index) * 2.1))
                        let center = CGPoint(x: scatter(index, 3) * size.width, y: scatter(index, 4) * size.height)
                        let isCalm = center.y < stage.minY || center.y > stage.maxY || center.x > stage.maxX + 20
                        context.fill(
                            Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)),
                            with: .color(.white.opacity(isCalm ? glow * 0.2 : glow))
                        )
                    }
                }
            }
            .opacity(isAwake ? 0.35 : 1)
            GeometryReader { space in
                // Na šířku se rozední jen nad jevištěm, světlá slova vedle něj by nebyla čitelná.
                let isWide = space.size.width > space.size.height
                let reach = isWide ? stage.width * 0.55 : max(space.size.width, 400)
                Circle()
                    .fill(RadialGradient(
                        stops: [
                            .init(color: Color(hex: 0xFFE9C4), location: 0), .init(color: Color(hex: 0xFFB486).opacity(0.9), location: 0.2),
                            .init(color: Color(hex: 0xD978C8).opacity(0.6), location: 0.45), .init(color: Color(hex: 0x6A4BE0).opacity(0), location: 1)
                        ], center: .center, startRadius: 0, endRadius: reach
                    ))
                    .frame(width: reach * 2, height: reach * 2)
                    .scaleEffect(isAwake || reduceMotion ? 1.3 : 0.12 + pull / 190)
                    .opacity(isAwake ? 0.9 : min(1, pull / (reduceMotion ? 190 : 40)))
                    .position(x: isWide ? stage.midX : space.size.width / 2, y: 0)
            }
        }
        .animation(.spring(response: 0.7, dampingFraction: 0.8), value: isAwake)
        .animation(.interactiveSpring, value: pull)
    }
}

/// Místnost s houkajícím alarmem. Zamčením se od štítu rozlije klidná zelená.
private struct AlarmRoom: View {
    let isLocked: Bool
    let stage: StageFrame
    @State private var calm: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let safe = Color(hex: 0x0E7048)

    private var shield: CGPoint { stage.point(LockSpots.shield.x, LockSpots.shield.y) }

    init(isLocked: Bool, stage: StageFrame) {
        self.isLocked = isLocked
        self.stage = stage
        _calm = State(initialValue: isLocked ? 1 : 0)
    }

    var body: some View {
        ZStack {
            if calm < 1 {
                TimelineView(.animation(minimumInterval: 1 / 40, paused: reduceMotion)) { timeline in
                    let time = timeline.date.timeIntervalSinceReferenceDate
                    Canvas { context, size in
                        let turn = reduceMotion ? 0.5 : (time * 1.5).truncatingRemainder(dividingBy: 2 * .pi)
                        let reach = hypot(size.width, size.height)
                        for side in [0, Double.pi] {
                            var beam = Path()
                            beam.move(to: shield)
                            beam.addArc(
                                center: shield, radius: reach, startAngle: .radians(turn + side - 0.3), endAngle: .radians(turn + side + 0.3), clockwise: false
                            )
                            beam.closeSubpath()
                            context.fill(beam, with: .radialGradient(
                                Gradient(colors: [Color(hex: 0xFF7A6B).opacity(0.75), Color(hex: 0xFF5A5A).opacity(0)]),
                                center: shield, startRadius: 0, endRadius: reach * 0.75
                            ))
                        }
                        dimWords(context, size)
                    }
                }
            }
            Self.safe
                .clipShape(FloodShape(progress: reduceMotion ? 1 : calm, source: CGRect(origin: shield, size: .zero)))
                .opacity(reduceMotion ? calm : 1)
        }
        .onChange(of: isLocked) { _, isLocked in
            withAnimation(reduceMotion ? .easeInOut(duration: 0.3) : .timingCurve(0.3, 0, 0.2, 1, duration: 0.8)) { calm = isLocked ? 1 : 0 }
        }
    }

    /// Cestou ke slovům maják pohasne, na světlém pruhu by se nedala číst.
    private func dimWords(_ context: GraphicsContext, _ size: CGSize) {
        let isWide = size.width > size.height, red = OnboardingPlay.Step.lock.world.base
        let edge = isWide ? stage.frame.maxX : stage.frame.maxY, start = edge - 130
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(
            Gradient(colors: [red.opacity(0), red.opacity(0.7)]),
            startPoint: isWide ? CGPoint(x: start, y: 0) : CGPoint(x: 0, y: start),
            endPoint: isWide ? CGPoint(x: edge, y: 0) : CGPoint(x: 0, y: edge)
        ))
    }
}

/// Počasí podle rozpočtu: s hubeným prší, s pohodlným svítí slunce.
private struct BudgetSky: View {
    let comfort: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let storm = max(0, 1 - comfort / 0.42)
        ZStack {
            Color(hex: 0x62BDFF).mix(with: Color(hex: 0x93A6BA), by: storm)
            GeometryReader { space in
                ZStack {
                    // Slunce vykoukne z rohu, až když je z čeho žít.
                    Circle()
                        .fill(Color(hex: 0xFFE05C))
                        .frame(width: 150, height: 150)
                        .background { Circle().fill(Color(hex: 0xFFF3B0).opacity(0.5)).frame(width: 220, height: 220) }
                        .position(x: space.size.width - 34, y: 96)
                        .offset(x: 170 * (1 - comfort), y: -150 * (1 - comfort))
                    TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { timeline in
                        let time = timeline.date.timeIntervalSinceReferenceDate
                        Canvas { context, size in
                            drawClouds(context, size, time: time, storm: storm)
                            drawRain(context, size, time: time, storm: storm)
                        }
                    }
                }
            }
        }
        .animation(.easeOut(duration: 0.4), value: comfort)
    }

    private func drawClouds(_ context: GraphicsContext, _ size: CGSize, time: Double, storm: Double) {
        for index in 0..<4 {
            let scale = 0.7 + scatter(index, 1) * 0.7, span = size.width + 260
            let x = (scatter(index, 2) * span + time * (5 + scatter(index, 3) * 6)).truncatingRemainder(dividingBy: span) - 130
            let y = size.height * (0.1 + 0.13 * Double(index))
            var cloud = Path(roundedRect: CGRect(x: x - 62 * scale, y: y, width: 124 * scale, height: 34 * scale), cornerRadius: 17 * scale)
            for (dx, dy, radius) in [(-24.0, 2.0, 24.0), (12, -8, 32), (38, 8, 18)] {
                cloud = cloud.union(Path(ellipseIn: CGRect(
                    x: x + (dx - radius) * scale, y: y + (dy - radius + 8) * scale, width: radius * 2 * scale, height: radius * 2 * scale
                )))
            }
            context.fill(cloud, with: .color(.white.opacity(0.5 - 0.2 * storm)))
        }
    }

    private func drawRain(_ context: GraphicsContext, _ size: CGSize, time: Double, storm: Double) {
        guard storm > 0.05 else { return }
        var drops = Path()
        for index in 0..<70 where scatter(index, 7) < storm {
            let length = 14 + scatter(index, 4) * 14, span = size.height + 60
            let y = (scatter(index, 5) * span + time * (430 + scatter(index, 6) * 240)).truncatingRemainder(dividingBy: span) - 40
            let x = scatter(index, 8) * (size.width + 60) - y * 0.12
            drops.move(to: CGPoint(x: x, y: y))
            drops.addLine(to: CGPoint(x: x - length * 0.12, y: y + length))
        }
        context.stroke(drops, with: .color(.white.opacity(0.5)), style: StrokeStyle(lineWidth: 2, lineCap: .round))
    }
}
