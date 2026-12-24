//
//  WelcomeScene.swift
//  Skrbla
//
//  Animovaná scéna uvítací obrazovky: stroj času, dva světy a přetahovaná rytíře s maskotem
//  z budoucnosti. Co se děje, počítá WelcomeDirector, tady se to jen kreslí.
//

import SwiftUI

struct WelcomeScene: View {
    let director: WelcomeDirector

    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: reduceMotion ? 0.1 : 1.0 / 60)) { timeline in
            WelcomeStage(frame: director.frame(at: timeline.date), top: director.top)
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
    /// Spodek výřezu displeje.
    let top: CGFloat

    var body: some View {
        ZStack {
            if frame.reveal > 0 { worlds }
            if frame.machine.scale > 0.01 {
                TimeMachine(
                    size: frame.machine.size, time: frame.time, spin: frame.machine.spin,
                    energy: frame.machine.energy, year: frame.machine.year
                )
                .flattened(margin: frame.machine.size * 0.6)
                .scaleEffect(frame.machine.scale)
                .opacity(min(1, frame.machine.scale * 2))
                .position(frame.machine.center)
            }
            GroundLayer(frame: frame)
            if let actor = frame.original {
                Image("Mascot").resizable().scaledToFit().modifier(Staged(actor: actor))
            }
            // Kostým má desítky tvarů s přechody. Vcelku ho nakreslí grafika, jinak by ho maloval procesor.
            if let actor = frame.knight {
                KnightMascot(size: actor.size, pose: actor.pose).flattened(margin: actor.size * 0.35).modifier(Staged(actor: actor))
            }
            if let actor = frame.future {
                FutureMascot(size: actor.size, pose: actor.pose).flattened(margin: actor.size * 0.35).modifier(Staged(actor: actor))
            }
            FrontLayer(frame: frame)
            if let coin = frame.coin {
                CoinFace(size: coin.size)
                    .rotation3DEffect(.degrees(coin.spin), axis: (0, 1, 0), perspective: 0.3)
                    .position(coin.center)
            }
            ForEach(frame.bubbles) { SpeechBubble(bubble: $0) }
            Color.white.opacity(frame.flash * 0.9)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .overlay(alignment: .top) {
            Text("Skrbla")
                .font(.system(size: 24, weight: .black).width(.expanded))
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.35), radius: 6, y: 2)
                .padding(.top, top + 2)
                .opacity(frame.titleOpacity)
        }
    }

    /// Každý svět má jen jeden ořez. Dva vnořené (hranice v kruhu) iOS nekreslí správně,
    /// vnitřní zmizí a budoucnost zakryje celý středověk.
    @ViewBuilder
    private var worlds: some View {
        let past = MedievalWorld(floor: frame.worldFloor, time: frame.time).offset(y: frame.worldShift)
        let future = FutureWorld(floor: frame.worldFloor, time: frame.time).offset(y: frame.worldShift)
        let seam = WorldSeam(x: frame.seam, time: frame.time)
        if frame.reveal.isFinite {
            let burst = Burst(center: frame.machine.center, radius: frame.reveal)
            past.clipShape(burst)
            future.clipShape(seam.intersection(burst))
            burst.stroke(Color(hex: 0x9BF4FF).opacity(0.9), lineWidth: 12).blur(radius: 5)
        } else {
            past
            future.clipShape(seam)
            SeamGlow(x: frame.seam, time: frame.time, fadeEnd: frame.machine.center.y).opacity(frame.seamGlow)
        }
    }
}

/// Výboj na hranici světů. Nahoře slábne, ať neruší název.
private struct SeamGlow: View {
    let x: CGFloat
    let time: Double
    let fadeEnd: CGFloat

    /// Kreslí se jen úzký pruh kolem hranice.
    private static let width: CGFloat = 90

    var body: some View {
        GeometryReader { proxy in
            Canvas { context, size in
                let line = WorldSeamLine(x: Self.width / 2, time: time).path(in: CGRect(origin: .zero, size: size))
                for (width, color, opacity) in [(20.0, Color(hex: 0x3DF5FF), 0.30), (9, Color(hex: 0x3DF5FF), 0.55), (2.6, .white, 1)] {
                    context.stroke(
                        line,
                        with: .linearGradient(
                            Gradient(colors: [color.opacity(opacity * 0.12), color.opacity(opacity)]),
                            startPoint: CGPoint(x: 0, y: fadeEnd * 0.55), endPoint: CGPoint(x: 0, y: fadeEnd)
                        ),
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

/// Kruh, ve kterém se ze stroje rozlévají oba světy.
private struct Burst: Shape {
    let center: CGPoint
    let radius: CGFloat

    func path(in rect: CGRect) -> Path {
        Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
    }
}

/// Stíny a prach pod maskoty.
private struct GroundLayer: View {
    let frame: WelcomeFrame

    var body: some View {
        Canvas { context, _ in
            let floor = frame.worldFloor + frame.worldShift
            for actor in [frame.knight, frame.future].compactMap(\.self) {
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

/// Provaz, paprsek a mince, které vyprší ze stroje.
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
            for item in frame.particles where item.kind == .coin { drawCoin(context, item) }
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
