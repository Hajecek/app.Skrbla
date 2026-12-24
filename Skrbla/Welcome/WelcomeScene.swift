//
//  WelcomeScene.swift
//  Skrbla
//
//  Animovaná scéna uvítací obrazovky: díra, která sežere maskota ze startu a vyprskne z něj dva,
//  jejich světy, přetahovaná a souboj. Co se děje, počítá WelcomeDirector, tady se to jen kreslí.
//

import SwiftUI

struct WelcomeScene: View {
    let director: WelcomeDirector

    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: reduceMotion ? 0.1 : 1.0 / 60)) { timeline in
            WelcomeStage(frame: director.frame(at: timeline.date))
        }
        .background(SkrblaTheme.background(scheme))
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { director.drag(to: $0.location) }
                .onEnded { director.endDrag(at: $0.location) }
        )
        .accessibilityHidden(true)
    }
}

/// Jeden snímek scény.
struct WelcomeStage: View {
    let frame: WelcomeFrame

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            scene
                // Otřes kamery. Přiblížení schová okraje, které by posun odkryl.
                .scaleEffect(1 + 0.05 * frame.punch)
                .offset(
                    x: sin(frame.time * 83) * 8 * frame.punch * frame.punch,
                    y: sin(frame.time * 67 + 1) * 8 * frame.punch * frame.punch
                )
            Color.white.opacity(frame.flash * 0.9)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
    }

    private var scene: some View {
        ZStack {
            if frame.worldFloor > 0 { worlds }
            if !frame.hasWorlds {
                // Světy se chystají už za úvodem, vidět je z něj ale jen pozadí.
                if frame.time == 0, WelcomeWarmUp.isNeeded { Rehearsal(center: CGPoint(x: frame.seam, y: frame.worldFloor * 0.4)).equatable() }
                SkrblaTheme.background(scheme)
            }
            CastLayer(frame: frame)
        }
    }

    @ViewBuilder
    private var worlds: some View {
        // Dokud nejsou vidět, stojí na místě, ať nezdržují.
        let time = frame.hasWorlds ? frame.time : 0
        MedievalWorld(floor: frame.worldFloor, time: time).offset(y: frame.worldShift)
        FutureWorld(floor: frame.worldFloor, time: time).offset(y: frame.worldShift)
            .clipShape(WorldSeam(x: frame.seam, time: time))
        SeamGlow(x: frame.seam, time: time).opacity(frame.seamGlow)
    }
}

/// Generálka: pár snímků se vším, co se ve scéně kdy objeví. Napoprvé se efekty a kostýmy
/// kreslí dlouho, tak ať se to stane za úvodem, kde maskot stojí a zásek nikdo nepozná.
/// Souboj tu není: stál by vteřinu čekání navíc a kreslí se plynule i napoprvé.
private struct Rehearsal: View, Equatable {
    let center: CGPoint

    var body: some View {
        ZStack {
            // Začátek příběhu: díra přijíždí a maskot na ni kouká.
            ForEach([Feeling.calm, .puzzled, .shocked], id: \.self) { feeling in
                CastLayer(frame: WelcomeFrame(
                    original: .init(center: center, size: LaunchView.mascotSize, pose: CostumePose(feeling: feeling, look: CGPoint(x: 1, y: 0.3))),
                    hole: .init(center: center, radius: 36, stretch: CGSize(width: 1.1, height: 0.9), wobble: 0.5),
                    particles: [.init(id: 0, kind: .streak, position: center, velocity: CGVector(dx: 200, dy: 90), age: 0.1, life: 0.5, size: 4, spin: 0)]
                ))
            }
            CastLayer(frame: finale)
        }
    }

    /// Všechno ostatní naráz.
    private var finale: WelcomeFrame {
        let shocked = CostumePose(feeling: .shocked)
        var frame = WelcomeFrame()
        frame.hasWorlds = true
        frame.seam = center.x
        frame.hole = .init(center: center, radius: 60, wobble: 1, hunger: 1, opacity: 0.5)
        frame.pull = .init(strength: 30, twist: 1)
        frame.tunnel = .init(center: center, radius: 80, split: 0.5)
        frame.years = [.init(year: 1386, center: center, scale: 1, opacity: 0.5), .init(year: 2387, center: center, scale: 0.5, opacity: 1)]
        frame.debris = WelcomeFrame.Debris.Kind.allCases.enumerated().map {
            .init(id: $0, kind: $1, center: center, scale: 1, rotation: 20, opacity: 0.8)
        }
        frame.original = .init(center: center, size: 120, pose: shocked)
        frame.knight = .init(center: center, size: 120, pose: shocked)
        frame.future = .init(center: center, size: 120, pose: shocked)
        frame.trails = [TugOfWar.Side.knight, .future].map {
            .init(side: $0, points: [center, CGPoint(x: center.x + 40, y: center.y + 60)], width: 50, opacity: 0.5)
        }
        frame.coin = .init(center: center, size: 40, spin: 30)
        frame.tension = 0.4
        frame.bubbles = WelcomeLine.meetings[0].enumerated().map { .init(id: $0, line: $1, opacity: 0.5, head: center) }
        let kinds: [WelcomeFrame.Particle.Kind] = [.coin, .dust, .star, .goo, .fur, .streak, .ring, .boom, .slash]
        frame.particles = kinds.enumerated().map { index, kind in
            .init(
                id: index, kind: kind, position: center, velocity: CGVector(dx: 200, dy: 200),
                age: 0.4, life: 0.6, size: 20, spin: 400
            )
        }
        return frame
    }
}

/// Všechno, co se hýbe před světy.
private struct CastLayer: View {
    let frame: WelcomeFrame

    var body: some View {
        ZStack {
            shots(isFar: true)
            if let hole = frame.hole { HungryHole(hole: hole, time: frame.time) }
            if let tunnel = frame.tunnel { TimeTunnel(tunnel: tunnel, time: frame.time) }
            if !frame.debris.isEmpty { DebrisLayer(items: frame.debris, time: frame.time) }
            ForEach(frame.years) { TunnelYear(year: $0) }
            GroundLayer(frame: frame)
            TrailLayer(trails: frame.trails)
            if let actor = frame.original { original(actor) }
            // Kostým má desítky tvarů s přechody. Vcelku ho nakreslí grafika, jinak by ho maloval procesor.
            if let actor = frame.knight {
                KnightMascot(size: actor.size, pose: actor.pose).flattened(margin: margin(actor)).modifier(Staged(actor: actor))
            }
            if let actor = frame.future {
                FutureMascot(size: actor.size, pose: actor.pose).flattened(margin: margin(actor)).modifier(Staged(actor: actor))
            }
            shots(isFar: false)
            FrontLayer(frame: frame)
            if let bars = frame.bars { DuelBars(bars: bars) }
            if let coin = frame.coin {
                CoinFace(size: coin.size)
                    .rotation3DEffect(.degrees(coin.spin), axis: (0, 1, 0), perspective: 0.3)
                    .position(coin.center)
            }
            ForEach(frame.bubbles) { SpeechBubble(bubble: $0) }
            if let card = frame.card { DuelCard(card: card) }
        }
    }

    @ViewBuilder
    private func shots(isFar: Bool) -> some View {
        let shots = frame.shots.filter { $0.isFar == isFar }
        if !shots.isEmpty { ShotLayer(shots: shots, seam: frame.seam, time: frame.time) }
    }

    /// Tasená zbraň a silové pole sahají daleko od těla.
    private func margin(_ actor: WelcomeFrame.Actor) -> CGFloat {
        actor.size * (actor.pose.armed > 0 ? 0.72 : 0.35)
    }

    /// Dokud maskot jen stojí, je to tentýž obrázek jako na úvodní obrazovce.
    @ViewBuilder
    private func original(_ actor: WelcomeFrame.Actor) -> some View {
        let mascot = Group {
            if actor.pose.feeling == .calm, actor.pose.look == .zero {
                Image("Mascot").resizable().scaledToFit()
            } else {
                PlainMascot(size: actor.size, pose: actor.pose)
            }
        }
        .modifier(Staged(actor: actor))
        if let pull = frame.pull, let hole = frame.hole {
            mascot.layerEffect(
                ShaderLibrary.holePull(
                    .float2(hole.center), .float(pull.strength), .float(pull.twist), .float(hole.radius * 0.5)
                ),
                maxSampleOffset: CGSize(width: 400, height: 400)
            )
        } else {
            mascot
        }
    }
}

/// Výboj na hranici světů.
private struct SeamGlow: View {
    let x: CGFloat
    let time: Double

    /// Kreslí se jen úzký pruh kolem hranice.
    private static let width: CGFloat = 90

    var body: some View {
        GeometryReader { proxy in
            Canvas { context, size in
                let line = WorldSeamLine(x: Self.width / 2, time: time).path(in: CGRect(origin: .zero, size: size))
                for (width, color, opacity) in [(20.0, Color(hex: 0x3DF5FF), 0.30), (9, Color(hex: 0x3DF5FF), 0.55), (2.6, .white, 1)] {
                    context.stroke(
                        line, with: .color(color.opacity(opacity)),
                        style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round)
                    )
                }
            }
            .frame(width: Self.width, height: proxy.size.height)
            .position(x: x, y: proxy.size.height / 2)
        }
        .allowsHitTesting(false)
    }
}

private extension View {
    /// Nakreslí obsah vcelku na grafice. Okraj je na to, co přečnívá, jinak by se to uřízlo.
    func flattened(margin: CGFloat) -> some View {
        padding(margin).drawingGroup().padding(-margin)
    }
}

/// Postaví maskota na jeho místo. Na zemi se naklání kolem paty, v letu kolem středu.
private struct Staged: ViewModifier {
    let actor: WelcomeFrame.Actor

    func body(content: Content) -> some View {
        let anchor: UnitPoint = actor.isFlying ? .center : .bottom
        content
            .frame(width: actor.size, height: actor.size)
            .scaleEffect(actor.stretch, anchor: anchor)
            .rotationEffect(.degrees(actor.rotation), anchor: anchor)
            .position(actor.center)
    }
}

/// Stíny a prach pod maskoty.
private struct GroundLayer: View {
    let frame: WelcomeFrame

    var body: some View {
        Canvas { context, _ in
            let floor = frame.worldFloor + frame.worldShift
            // V tunelu žádná zem není.
            for actor in [frame.knight, frame.future].compactMap(\.self) where frame.hasWorlds {
                // Čím výš je, tím je stín menší a světlejší.
                let height = max(0, floor - actor.center.y - actor.size * 0.46)
                let near = max(0, 1 - height / 170)
                let width = actor.size * 0.8 * (0.5 + 0.5 * near)
                context.fill(
                    Path(ellipseIn: CGRect(x: actor.center.x - width / 2, y: floor - 9, width: width, height: 14)),
                    with: .color(.black.opacity(0.32 * near))
                )
            }
            for item in frame.particles where item.kind == .dust {
                let size = item.size * (0.6 + item.age * 1.6)
                context.fill(
                    Path(ellipseIn: CGRect(x: item.position.x - size / 2, y: item.position.y - size / 2, width: size, height: size)),
                    with: .color(Color(hex: 0xE9DFF2).opacity(0.55 * max(0, item.opacity)))
                )
            }
        }
        .allowsHitTesting(false)
    }
}

/// Provaz, paprsek a všechno, co lítá vzduchem.
private struct FrontLayer: View {
    let frame: WelcomeFrame

    var body: some View {
        Canvas { context, _ in
            if let tension = frame.tension, let coin = frame.coin, let knight = frame.knight, let future = frame.future {
                var lines = context
                lines.opacity = min(1, tension * 2)
                let gap = coin.size * 0.46
                // Vlevo konopný provaz, vpravo světelný paprsek, uprostřed drží minci.
                drawRope(lines, from: knight.point(KnightMascot.hand), to: CGPoint(x: coin.center.x - gap, y: coin.center.y), tension)
                drawBeam(lines, from: future.point(FutureMascot.hand), to: CGPoint(x: coin.center.x + gap, y: coin.center.y))
            }
            for item in frame.particles {
                switch item.kind {
                case .coin: drawCoin(context, item)
                case .star: drawStar(context, item)
                case .goo: drawGoo(context, item)
                case .fur: drawFur(context, item)
                case .streak: drawStreak(context, item)
                case .ring: drawRing(context, item)
                case .boom: drawBoom(context, item)
                case .slash: drawSlash(context, item)
                case .dust: break
                }
            }
        }
        .allowsHitTesting(false)
    }

    private func drawRope(_ context: GraphicsContext, from start: CGPoint, to end: CGPoint, _ tension: Double) {
        let sag = 26 * (1 - tension) + sin(frame.time * 38) * 1.6 * tension
        var rope = Path()
        rope.move(to: start)
        rope.addQuadCurve(to: end, control: CGPoint(x: (start.x + end.x) / 2, y: (start.y + end.y) / 2 + sag))
        context.stroke(rope, with: .color(Color(hex: 0x1E1931)), style: StrokeStyle(lineWidth: 11, lineCap: .round))
        context.stroke(rope, with: .color(Color(hex: 0xD9A25C)), style: StrokeStyle(lineWidth: 7, lineCap: .round))
        // Kroucení provazu.
        context.stroke(rope, with: .color(Color(hex: 0x8A5A24)), style: StrokeStyle(lineWidth: 7, dash: [2, 6]))
    }

    private func drawBeam(_ context: GraphicsContext, from start: CGPoint, to end: CGPoint) {
        var beam = Path()
        beam.move(to: start)
        for step in 1...14 {
            let share = Double(step) / 14
            let wave = sin(share * 13 - frame.time * 26) * 3.4 * sin(share * .pi)
            beam.addLine(to: CGPoint(x: start.x + (end.x - start.x) * share, y: start.y + (end.y - start.y) * share + wave))
        }
        let round = { (width: CGFloat) in StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round) }
        context.stroke(beam, with: .color(Color(hex: 0x3DF5FF).opacity(0.28)), style: round(18))
        context.stroke(beam, with: .color(Color(hex: 0x3DF5FF).opacity(0.85)), style: round(8))
        context.stroke(beam, with: .color(.white), style: round(3))
    }

    /// Čtyřcípá hvězdička, jak se v komiksu kreslí náraz.
    private func drawStar(_ context: GraphicsContext, _ item: WelcomeFrame.Particle) {
        let share = item.age / item.life
        let radius = item.size * (share < 0.2 ? 0.4 + share * 3 : 1 - (share - 0.2) * 1.2)
        guard radius > 0.5 else { return }
        let turn = item.age * item.spin * .pi / 540 + Double(item.id)
        var star = Path()
        star.addLines((0..<8).map { index in
            let angle = turn + Double(index) * .pi / 4, reach = index.isMultiple(of: 2) ? radius : radius * 0.34
            return CGPoint(x: item.position.x + cos(angle) * reach, y: item.position.y + sin(angle) * reach)
        })
        star.closeSubpath()
        context.stroke(star, with: .color(Color(hex: 0x1E1931)), style: StrokeStyle(lineWidth: 5, lineJoin: .round))
        context.fill(star, with: .color([Color(hex: 0xFFF6C2), Color(hex: 0xFFD75E), Color(hex: 0x9BF4FF)][item.id % 3]))
    }

    /// Kapka slizu se v letu protáhne.
    private func drawGoo(_ context: GraphicsContext, _ item: WelcomeFrame.Particle) {
        var layer = context
        layer.opacity = max(0, item.opacity)
        layer.translateBy(x: item.position.x, y: item.position.y)
        layer.rotate(by: .radians(atan2(item.velocity.dy, item.velocity.dx)))
        let long = item.size * (1 + min(1.4, hypot(item.velocity.dx, item.velocity.dy) / 420))
        let drop = Path(ellipseIn: CGRect(x: -long / 2, y: -item.size / 2, width: long, height: item.size))
        layer.stroke(drop, with: .color(Color(hex: 0x1E1931)), lineWidth: 5)
        layer.fill(drop, with: .color(item.id.isMultiple(of: 2) ? Color(hex: 0x7C5CFF) : Color(hex: 0x3DD6F5)))
        layer.fill(
            Path(ellipseIn: CGRect(x: long * 0.08, y: -item.size * 0.32, width: long * 0.26, height: item.size * 0.24)),
            with: .color(.white.opacity(0.8))
        )
    }

    private func drawFur(_ context: GraphicsContext, _ item: WelcomeFrame.Particle) {
        var layer = context
        layer.opacity = max(0, item.opacity)
        layer.translateBy(x: item.position.x, y: item.position.y)
        layer.rotate(by: .degrees(item.age * item.spin))
        let size = item.size
        for (index, bend) in [-0.24, 0, 0.24].enumerated() {
            var hair = Path()
            hair.move(to: CGPoint(x: -size / 2, y: 0))
            hair.addQuadCurve(to: CGPoint(x: size / 2, y: size * bend), control: CGPoint(x: 0, y: size * bend * 0.1))
            layer.stroke(
                hair, with: .color([Color(hex: 0x17C964), Color(hex: 0x2CEB82), Color(hex: 0x0E9F4C)][index]),
                style: StrokeStyle(lineWidth: size * 0.36, lineCap: .round)
            )
        }
    }

    private func drawStreak(_ context: GraphicsContext, _ item: WelcomeFrame.Particle) {
        let speed = max(1, hypot(item.velocity.dx, item.velocity.dy))
        let length = min(70, speed * 0.09)
        let end = CGPoint(
            x: item.position.x - item.velocity.dx / speed * length, y: item.position.y - item.velocity.dy / speed * length
        )
        var line = Path()
        line.move(to: item.position)
        line.addLine(to: end)
        context.stroke(
            line,
            with: .linearGradient(
                Gradient(colors: [Color(hex: 0x7C5CFF).opacity(min(1, item.age * 8)), Color(hex: 0x7C5CFF).opacity(0)]),
                startPoint: item.position, endPoint: end
            ),
            style: StrokeStyle(lineWidth: item.size, lineCap: .round)
        )
    }

    private func drawRing(_ context: GraphicsContext, _ item: WelcomeFrame.Particle) {
        let share = item.age / item.life
        let radius = item.size * (0.3 + 0.7 * Ease.outCubic(share))
        let ring = Path(ellipseIn: CGRect(
            x: item.position.x - radius, y: item.position.y - radius, width: radius * 2, height: radius * 2
        ))
        context.stroke(ring, with: .color(Color(hex: 0x9BF4FF).opacity(1 - share)), lineWidth: 18 * (1 - share) + 1)
        context.stroke(ring, with: .color(.white.opacity(1 - share)), lineWidth: 7 * (1 - share) + 0.5)
    }

    /// Komiksový výbuch: ostnaté vrstvy, vlevo ohnivé a vpravo neonové.
    private func drawBoom(_ context: GraphicsContext, _ item: WelcomeFrame.Particle) {
        let share = item.age / item.life
        let grown = Ease.outBack(share / 0.4) * (1 - Ease.inCubic((share - 0.55) / 0.45))
        guard grown > 0.02 else { return }
        let colors = item.spin == 0
            ? [Color(hex: 0xE2452C), Color(hex: 0xFFB43D), Color(hex: 0xFFF6C2)]
            : [Color(hex: 0xFF4FD8), Color(hex: 0x3DF5FF), .white]
        for (index, color) in colors.enumerated() {
            let radius = item.size * grown * (1 - CGFloat(index) * 0.3)
            var blast = Path()
            blast.addLines((0..<24).map { spike in
                let angle = Double(spike) * .pi / 12 + Double(item.id) + Double(index) * 0.2
                let reach = radius * (spike.isMultiple(of: 2) ? 1 - 0.16 * CGFloat(spike % 3) : 0.6)
                return CGPoint(x: item.position.x + cos(angle) * reach, y: item.position.y + sin(angle) * reach)
            })
            blast.closeSubpath()
            if index == 0 { context.stroke(blast, with: .color(Color(hex: 0x1E1931)), style: StrokeStyle(lineWidth: 9, lineJoin: .round)) }
            context.fill(blast, with: .color(color))
        }
    }

    /// Šmouha za čepelí, `spin` je její sklon.
    private func drawSlash(_ context: GraphicsContext, _ item: WelcomeFrame.Particle) {
        let share = item.age / item.life
        var layer = context
        layer.opacity = 1 - Ease.inCubic(share)
        layer.translateBy(x: item.position.x, y: item.position.y)
        layer.rotate(by: .degrees(item.spin))
        let long = item.size * (0.7 + 0.5 * Ease.outCubic(share)), wide = item.size * 0.26 * (1 - share)
        for (color, part) in [(Color(hex: 0x3DF5FF), 1.0), (.white, 0.5)] {
            let cut = Path { path in
                path.move(to: CGPoint(x: -long, y: 0))
                path.addQuadCurve(to: CGPoint(x: long, y: 0), control: CGPoint(x: 0, y: -wide * part * 2))
                path.addQuadCurve(to: CGPoint(x: -long, y: 0), control: CGPoint(x: 0, y: wide * part))
            }
            layer.fill(cut, with: .color(color))
        }
    }

    private func drawCoin(_ context: GraphicsContext, _ item: WelcomeFrame.Particle) {
        var layer = context
        layer.opacity = max(0, item.opacity)
        // Točící se mince je střídavě úzká a široká.
        let width = item.size * max(0.16, abs(cos(item.age * item.spin * .pi / 180)))
        let rect = CGRect(x: item.position.x - width / 2, y: item.position.y - item.size / 2, width: width, height: item.size)
        layer.fill(Path(ellipseIn: rect), with: .color(Color(hex: 0xF2B632)))
        layer.fill(Path(ellipseIn: rect.insetBy(dx: width * 0.2, dy: item.size * 0.2)), with: .color(Color(hex: 0xFFE68A)))
        layer.stroke(Path(ellipseIn: rect), with: .color(Color(hex: 0x1E1931)), lineWidth: 1.8)
    }
}

// MARK: - Bubliny

/// Rytíř mluví z pergamenu, budoucnost z displeje.
private struct SpeechBubble: View {
    let bubble: WelcomeFrame.Bubble

    private static let margin: CGFloat = 14

    var body: some View {
        GeometryReader { proxy in
            let isKnight = bubble.line.side == .knight
            let limit = min(proxy.size.width * 0.72, 320)
            // Ocásek míří na hlavu, bublina sama drží odstup od kraje.
            let edge = isKnight ? bubble.head.x : proxy.size.width - bubble.head.x
            let inset = max(Self.margin, edge - 100)
            let tail = max(26, edge - inset)
            text
                .padding(.horizontal, 15)
                .padding(.vertical, 10)
                .frame(minWidth: tail + 26, alignment: .center)
                .background { shape(isKnight, tail) }
                .frame(maxWidth: limit, alignment: isKnight ? .leading : .trailing)
                .scaleEffect(bubble.scale, anchor: UnitPoint(x: isKnight ? 0.25 : 0.75, y: 1.1))
                .opacity(bubble.opacity)
                .frame(width: max(proxy.size.width - 2 * inset, 0), alignment: isKnight ? .leading : .trailing)
                .frame(height: max(bubble.head.y - 10 - bubble.lift, 0), alignment: .bottom)
                .padding(.horizontal, inset)
        }
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private var text: some View {
        if bubble.line.side == .knight {
            Text(bubble.line.text)
                .font(.system(size: 17, weight: .bold, design: .serif))
                .foregroundStyle(Color(hex: 0x3A2212))
        } else {
            Text(bubble.line.text)
                .font(.system(size: 15, weight: .semibold, design: .monospaced))
                .foregroundStyle(Color(hex: 0xB9FBFF))
                .shadow(color: Color(hex: 0x3DF5FF).opacity(0.7), radius: 5)
        }
    }

    @ViewBuilder
    private func shape(_ isKnight: Bool, _ tail: CGFloat) -> some View {
        let shape = BubbleShape(tail: tail, isLeading: isKnight, corner: isKnight ? 16 : 9)
        if isKnight {
            shape
                .fill(LinearGradient(colors: [Color(hex: 0xFFF3D3), Color(hex: 0xEBCF96)], startPoint: .top, endPoint: .bottom))
                .overlay { shape.stroke(Color(hex: 0x3A2212), lineWidth: 2.4) }
                .shadow(color: .black.opacity(0.25), radius: 8, y: 4)
        } else {
            shape
                .fill(Color(hex: 0x0C0A2C).opacity(0.92))
                .overlay { shape.stroke(Color(hex: 0x3DF5FF), lineWidth: 2) }
                .shadow(color: Color(hex: 0x3DF5FF).opacity(0.5), radius: 9)
        }
    }
}

private struct BubbleShape: Shape {
    /// Vzdálenost ocásku od vnějšího okraje.
    let tail: CGFloat
    let isLeading: Bool
    let corner: CGFloat

    func path(in rect: CGRect) -> Path {
        let x = isLeading ? rect.minX + tail : rect.maxX - tail
        let center = max(rect.minX + corner + 9, min(rect.maxX - corner - 9, x))
        var path = Path(roundedRect: rect, cornerRadius: corner, style: .continuous)
        var tip = Path()
        tip.move(to: CGPoint(x: center - 9, y: rect.maxY - 1))
        tip.addLine(to: CGPoint(x: center + (isLeading ? -5 : 5), y: rect.maxY + 11))
        tip.addLine(to: CGPoint(x: center + 9, y: rect.maxY - 1))
        tip.closeSubpath()
        path = path.union(tip)
        return path
    }
}
