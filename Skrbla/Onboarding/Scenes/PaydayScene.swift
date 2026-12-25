//
//  PaydayScene.swift
//  Skrbla
//
//  Výplata má křídla: bankovky se rozletí, prst je chytá do síťky a na každé je vidět, za co uletěla.
//  Kdo jich moc nechytí, tomu v peněžence zbyde mol.
//

import SwiftUI

/// Dráhy bankovek. Jen výpočet z času, stejný pro obraz i pro to, jestli se síťka trefila.
enum PaydayFlight {
    struct Lane {
        let home: CGPoint
        /// Kudy uletí, ve stupních od svislice.
        let heading: Double
    }

    /// Vzlétají v tomhle pořadí. Krajní míří přes jeviště, ať je na ně dost času.
    static let lanes = [
        Lane(home: CGPoint(x: 104, y: 70), heading: -10),
        Lane(home: CGPoint(x: 256, y: 70), heading: 12),
        Lane(home: CGPoint(x: 58, y: 132), heading: 30),
        Lane(home: CGPoint(x: 302, y: 132), heading: -32),
        Lane(home: CGPoint(x: 180, y: 126), heading: 5),
        Lane(home: CGPoint(x: 112, y: 192), heading: 24),
        Lane(home: CGPoint(x: 248, y: 192), heading: -26),
        Lane(home: CGPoint(x: 316, y: 246), heading: -34)
    ]

    /// Jak dlouho po sobě vzlétají a jak dlouho je každá vidět.
    static let gap = 0.42
    static let flight = 2.6
    static var length: Double { departure(lanes.count - 1) + flight }
    static let reach: CGFloat = 52

    static func departure(_ index: Int) -> Double { Double(index) * gap }

    /// Bez pohybu bankovka nikam neletí, jen na svém místě zmizí.
    static func spot(_ index: Int, at time: Double, isStill: Bool = false) -> CGPoint {
        let lane = lanes[index], since = time - departure(index)
        guard since > 0, !isStill else { return lane.home }
        // Nejdřív se zhoupne dolů, ta nejvýš nejvíc, a pak nabere výšku. Každá je tak na dosah přes vteřinu.
        let dip = (124 - lane.home.y * 0.3) * sin(min(1, since / 1.2) * .pi), way = 14 * since + 62 * since * since
        let sway = 16 * sin(since * 5.2), angle = lane.heading * .pi / 180
        return CGPoint(
            x: lane.home.x + sin(angle) * way + cos(angle) * sway, y: lane.home.y + dip - cos(angle) * way + sin(angle) * sway
        )
    }

    static func opacity(_ index: Int, at time: Double, isStill: Bool = false) -> Double {
        let since = time - departure(index)
        return 1 - Ease.inOut((since - (isStill ? 1.1 : flight - 0.35)) / 0.35)
    }

    static func isInReach(_ index: Int, of point: CGPoint, at time: Double, isStill: Bool = false) -> Bool {
        guard opacity(index, at: time, isStill: isStill) > 0.6 else { return false }
        let spot = spot(index, at: time, isStill: isStill)
        return hypot(point.x - spot.x, point.y - spot.y) < reach
    }

    /// Chycené se skládají na hromádku před maskota. Ani plná mu nesmí zakrýt pusu.
    static func pile(_ order: Int) -> CGPoint {
        CGPoint(x: 180 + CGFloat([0, 8, -7, 5, -10, 7, -4, 3][order % 8]), y: 409 - CGFloat(order) * 4)
    }
}

struct PaydayScene: View {
    let play: OnboardingPlay

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isBroke: Bool { play.chase == .over && (play.haul == .nothing || play.haul == .few) }

    var body: some View {
        ZStack {
            TimelineView(.animation(paused: reduceMotion && play.chase != .flying)) { timeline in
                let clock = timeline.date.timeIntervalSinceReferenceDate
                ZStack {
                    ForEach(OnboardingStory.runaways.indices, id: \.self) { index in
                        note(index, at: timeline.date, clock: reduceMotion ? 0 : clock)
                            .zIndex(play.caught[index].map { Double($0.order) } ?? 20 + Double(index))
                    }
                    if isBroke {
                        Moth(clock: reduceMotion ? 0 : clock)
                            .transition(.scaling(from: 0.2))
                            .zIndex(40)
                    }
                }
                .onChange(of: timeline.date) { _, now in play.sweep(now: now, isStill: reduceMotion) }
            }
            if play.chase == .over {
                HostBubble(text: play.paydayLine, tail: 0.5)
                    .position(x: 180, y: 162)
                    .transition(.scaling(from: 0.3, anchor: UnitPoint(x: 0.5, y: 0.5)))
            }
            if let net = play.net {
                ButterflyNet()
                    .position(net)
                    .animation(.interactiveSpring(response: 0.12), value: net)
                    .transition(.scaling(from: 1.25).animation(.easeOut(duration: 0.16)))
            }
        }
        .frame(width: StageFrame.size.width, height: StageFrame.size.height)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .named(OnboardingStage.space))
                .onChanged { play.swing(at: $0.location, isStill: reduceMotion) }
                .onEnded { _ in play.lowerNet() }
        )
        .animation(.spring(response: 0.5, dampingFraction: 0.66), value: play.chase)
        .sensoryFeedback(.impact(weight: .medium), trigger: play.caught.count) { old, new in new > old }
        .sensoryFeedback(trigger: play.chase) { _, chase in chase == .over ? (isBroke ? .warning : .success) : nil }
    }

    @ViewBuilder
    private func note(_ index: Int, at date: Date, clock: Double) -> some View {
        let time = date.timeIntervalSince(play.chaseStart), phase = Double(index) * 1.7
        if let hit = play.caught[index] {
            let share = reduceMotion ? 1 : date.timeIntervalSince(hit.at) / 0.42, way = Ease.outCubic(share)
            let home = PaydayFlight.pile(hit.order)
            FlyingNote(index: index, flap: 0, wings: 1 - way, tag: 1 - Ease.inOut(share * 2))
                .rotationEffect(.degrees((scatter(index, 3) - 0.5) * 14 * way))
                .position(
                    x: hit.from.x + (home.x - hit.from.x) * way, y: hit.from.y + (home.y - hit.from.y) * way - 34 * Ease.pulse(share)
                )
        } else if play.chase != .over {
            let since = time - PaydayFlight.departure(index), isAway = since > 0
            let spot = PaydayFlight.spot(index, at: time, isStill: reduceMotion)
            // Než vzlétne, poletuje na místě a cuká sebou.
            let bob = isAway ? 0 : sin(clock * 2.4 + phase) * 5
            let lean = isAway && !reduceMotion ? PaydayFlight.lanes[index].heading * 0.3 : 0
            FlyingNote(index: index, flap: sin(clock * (isAway ? 30 : 13) + phase), wings: 1, tag: Ease.inOut(since / 0.25))
                .rotationEffect(.degrees(sin(clock * 1.9 + phase) * 5 + lean))
                .position(x: spot.x, y: spot.y + bob)
                .opacity(PaydayFlight.opacity(index, at: time, isStill: reduceMotion))
                .entrance(index / 2)
        }
    }
}

/// Bankovka s křídly. Hýbou se jen křídla, zbytek se kreslí jednou.
private struct FlyingNote: View {
    let index: Int
    /// -1 křídla dole, 1 nahoře.
    let flap: Double
    /// 0 složená, 1 rozevřená.
    let wings: Double
    /// Jak moc je vidět cedulka, za co uletěla.
    let tag: Double

    var body: some View {
        ZStack {
            ForEach([-1.0, 1.0], id: \.self) { side in
                NoteWing()
                    .fill(.white)
                    .stroke(SkrblaTheme.ink, style: StrokeStyle(lineWidth: 2.6, lineJoin: .round))
                    .frame(width: 36, height: 30)
                    .scaleEffect(x: side * wings, y: wings, anchor: UnitPoint(x: 0, y: 1))
                    .rotationEffect(.degrees(side * (6 - flap * 30)), anchor: UnitPoint(x: 0, y: 1))
                    .offset(x: 18 + side * 36, y: -20)
            }
            Banknote(index: index)
                .equatable()
            Text(OnboardingStory.runaways[index].tag)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(SkrblaTheme.ink)
                .fixedSize()
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(.white, in: Capsule())
                .offset(y: 40)
                .opacity(max(0, min(1, tag)))
        }
        .frame(width: 86, height: 48)
        .accessibilityHidden(true)
    }
}

private struct Banknote: View, Equatable {
    let index: Int

    private static let colors = [0x67C587, 0xA98BEF, 0xF6A26B, 0x6FB4F5].map { Color(hex: $0) }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        ZStack {
            shape.fill(Self.colors[index % Self.colors.count])
            shape.inset(by: 6).strokeBorder(.white.opacity(0.55), lineWidth: 1.6)
            Circle()
                .fill(.white.opacity(0.9))
                .frame(width: 29, height: 29)
            Text("Kč").font(.system(size: 14, weight: .black, design: .rounded))
            HStack {
                ForEach(0..<2, id: \.self) { side in
                    if side == 1 { Spacer() }
                    VStack(spacing: 3) {
                        ForEach(0..<3, id: \.self) { _ in Capsule().fill(.white.opacity(0.7)).frame(width: 11, height: 2.4) }
                    }
                }
            }
            .padding(.horizontal, 11)
            shape.strokeBorder(SkrblaTheme.ink, lineWidth: 3)
        }
        .foregroundStyle(SkrblaTheme.ink)
        .frame(width: 86, height: 48)
    }
}

/// Křídlo ze tří pírek, roste z levého dolního rohu.
private struct NoteWing: Shape {
    func path(in rect: CGRect) -> Path {
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + rect.width * x, y: rect.minY + rect.height * y) }
        return Path { path in
            path.move(to: point(0, 1))
            path.addCurve(to: point(0.94, 0.02), control1: point(0.02, 0.36), control2: point(0.5, -0.04))
            path.addQuadCurve(to: point(0.78, 0.36), control: point(1.06, 0.26))
            path.addQuadCurve(to: point(0.56, 0.66), control: point(0.86, 0.62))
            path.addQuadCurve(to: point(0, 1), control: point(0.48, 1))
            path.closeSubpath()
        }
    }
}

/// Síťka na motýly pod prstem.
private struct ButterflyNet: View {
    private static let hoop: CGFloat = 96

    var body: some View {
        ZStack {
            Capsule()
                .fill(Color(hex: 0x9A5B2C))
                .stroke(SkrblaTheme.ink, lineWidth: 3)
                .frame(width: 13, height: 104)
                .offset(y: Self.hoop / 2 + 50)
                .rotationEffect(.degrees(-38))
            Circle()
                .fill(.white.opacity(0.28))
                .overlay {
                    Path { path in
                        for line in stride(from: 0, through: Self.hoop, by: 14) {
                            path.move(to: CGPoint(x: line, y: 0))
                            path.addLine(to: CGPoint(x: line, y: Self.hoop))
                            path.move(to: CGPoint(x: 0, y: line))
                            path.addLine(to: CGPoint(x: Self.hoop, y: line))
                        }
                    }
                    .stroke(.white.opacity(0.85), lineWidth: 1.6)
                    .rotationEffect(.degrees(45))
                    .clipShape(Circle())
                }
            Circle().strokeBorder(SkrblaTheme.ink, lineWidth: 9)
            Circle().inset(by: 2.5).strokeBorder(Color(hex: 0xFFC531), lineWidth: 4)
        }
        .frame(width: Self.hoop, height: Self.hoop)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Mol z prázdné peněženky, krouží maskotovi kolem hlavy.
private struct Moth: View {
    let clock: Double

    var body: some View {
        let flap = 0.35 + 0.65 * abs(sin(clock * 11))
        ZStack {
            ForEach([-1.0, 1.0], id: \.self) { side in
                NoteWing()
                    .fill(Color(hex: 0xE9DDC6))
                    .stroke(SkrblaTheme.ink, style: StrokeStyle(lineWidth: 2.4, lineJoin: .round))
                    .frame(width: 25, height: 24)
                    .scaleEffect(x: side * flap, y: 1, anchor: UnitPoint(x: 0, y: 1))
                    .offset(x: 12.5, y: -9)
            }
            Capsule()
                .fill(Color(hex: 0x8E7B5F))
                .stroke(SkrblaTheme.ink, lineWidth: 2.4)
                .frame(width: 9, height: 25)
        }
        .rotationEffect(.degrees(cos(clock * 0.9) * 24))
        .position(x: 180 + 118 * sin(clock * 0.9 + 0.8), y: 236 + 26 * sin(clock * 1.8))
        .accessibilityHidden(true)
    }
}
