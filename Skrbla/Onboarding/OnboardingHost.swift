//
//  OnboardingHost.swift
//  Skrbla
//
//  Maskot, který celým úvodem provází. Je pořád jeden a ten samý: mezi scénami skáče
//  a převléká se, ve scéně hraje podle toho, co uživatel dělá.
//

import SwiftUI

struct HostView: View {
    let play: OnboardingPlay

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// V téhle velikosti se kreslí, na jevišti se jen zmenšuje.
    private static let drawn: CGFloat = 240

    var body: some View {
        let spot = HostSpot.of(play)
        TimelineView(.animation(paused: reduceMotion)) { timeline in
            figure(at: timeline.date, spot: spot)
        }
        .frame(width: Self.drawn, height: Self.drawn)
        .scaleEffect(spot.size / Self.drawn)
        .rotationEffect(.degrees(spot.tilt))
        .position(spot.center)
        .animation(reduceMotion ? .easeInOut(duration: 0.3) : .spring(response: 0.46, dampingFraction: 0.68), value: spot)
        // Každá scéna má vlastní pohled, přesun mezi nimi počítá jen HostLeap.
        .id(play.step)
        .transition(reduceMotion ? .opacity : .identity)
        // Než spadne, čeká nad obrazovkou. Při vysouvání úvodu z Nastavení by tam byl vidět.
        .opacity(play.hasBegun || reduceMotion ? 1 : 0)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func figure(at date: Date, spot: HostSpot) -> some View {
        let clock = date.timeIntervalSinceReferenceDate, time = date.timeIntervalSince(play.move.at)
        let leap = HostLeap(kind: play.move.from == nil ? .fall : .spin, from: play.move.departure, to: spot)
        let frame = reduceMotion ? HostLeap.Frame() : leap.frame(at: time)
        let motion = reduceMotion ? 0.0 : 1.0, unit = Self.drawn / spot.size
        let far = hypot(frame.shift.width, frame.shift.height)

        return ZStack {
            if hasShadow {
                Ellipse()
                    .fill(SkrblaTheme.ink.opacity(0.2))
                    .frame(width: 168, height: 26)
                    .blur(radius: 5)
                    .scaleEffect(max(0.3, 1 - far / 380))
                    .opacity(max(0, 1 - far / 420))
                    .offset(y: Self.drawn * 0.46)
            }
            Group {
                switch frame.side {
                case .old: HostFigure(step: play.move.from ?? play.step, size: Self.drawn, pose: pose(time: time, clock: clock))
                case .back: PlushMascot(size: Self.drawn) { EmptyView() }
                case .new: HostFigure(step: play.step, size: Self.drawn, pose: pose(time: time, clock: clock), isAsleep: play.talk == .asleep)
                }
            }
            .animation(.smooth(duration: 0.28), value: look)
            // Houpání tak hýbe hotovým kostýmem, jinak by se jeho přechody kreslily v každém snímku znovu.
            .geometryGroup()
            .rotation3DEffect(.degrees(frame.turn), axis: (x: 0, y: 1, z: 0), perspective: 0.35)
            .scaleEffect(x: frame.scale * frame.stretch.width, y: frame.scale * frame.stretch.height)
            .rotationEffect(.degrees(sin(clock * 1.3) * 1.3 * motion))
            .offset(x: frame.shift.width * unit, y: frame.shift.height * unit + sin(clock * 2.2) * 2.6 * motion)
        }
    }

    /// Jen tam, kde stojí na zemi a nic ho nezakrývá.
    private var hasShadow: Bool { [.hello, .payday, .lock].contains(play.step) }

    // MARK: - Výraz

    private func pose(time: Double, clock: Double) -> CostumePose {
        var pose = CostumePose(feeling: feeling(time), look: look, time: reduceMotion ? 0 : clock)
        pose.isBlinking = !reduceMotion && (pose.feeling == .calm || pose.feeling == .puzzled) && clock.truncatingRemainder(dividingBy: 3.7) > 3.58
        return pose
    }

    private func feeling(_ time: Double) -> Feeling {
        switch play.step {
        case .hello:
            if play.isTickled { return .happy }
            // Než se vzpamatuje z pádu.
            return !reduceMotion && time < 0.75 ? .shocked : .calm
        case .payday:
            switch play.chase {
            case .waiting: return .calm
            case .flying: return play.caught.isEmpty ? .shocked : .straining
            case .over:
                switch play.haul {
                case .nothing: return .beaten
                case .few: return .straining
                case .most, .everything: return .happy
                }
            }
        case .expense:
            if play.entry == .saved { return .happy }
            return play.entry == .category && play.category != .other && play.category != .food ? .puzzled : .calm
        case .receipt:
            return play.isScanned ? .happy : .calm
        case .split:
            if play.isShared { return .happy }
            // O svou pizzu má strach, dokud nedojde, že se zaplatí napůl.
            return play.isOverPizza ? .shocked : .calm
        case .lineup:
            if play.isSolved { return .happy }
            return play.aimed != nil || play.speaking != nil ? .puzzled : .calm
        case .assistant:
            switch play.talk {
            case .asleep, .asked: return .calm
            case .awake: return .shocked
            case .thinking: return .puzzled
            case .answered: return .happy
            }
        case .lock:
            return .calm
        case .budget:
            return play.comfort < 0.1 ? .beaten : play.comfort < 0.34 ? .straining : play.comfort < 0.62 ? .calm : .happy
        case .finale:
            return .happy
        }
    }

    // MARK: - Pohled

    /// Kam kouká, -1 až 1 na každé ose.
    private var look: CGPoint {
        guard let target = play.focus ?? focus else { return .zero }
        let spot = HostSpot.of(play)
        let away = CGSize(width: target.x - spot.x, height: target.y - spot.y)
        let distance = max(1, hypot(away.width, away.height))
        let reach = min(1, distance / 130)
        return CGPoint(x: away.width / distance * reach, y: away.height / distance * reach)
    }

    /// Co ho ve scéně zajímá, když uživatel zrovna nic nedrží.
    private var focus: CGPoint? {
        switch play.step {
        case .hello, .lock, .finale: nil
        case .payday: play.chase == .over ? nil : CGPoint(x: 180, y: 90)
        case .lineup: (play.aimed ?? play.speaking).map { LineupSpots.head(of: $0) } ?? CGPoint(x: 180, y: 300)
        case .expense: play.entry == .saved ? nil : CGPoint(x: 180, y: 300)
        case .receipt: play.isScanned ? nil : CGPoint(x: 180, y: ReceiptSpots.y(play.beam))
        case .split: play.isShared ? CGPoint(x: 230, y: 180) : play.friendAt ?? SplitSpots.friend
        case .assistant: play.talk == .awake ? CGPoint(x: 180, y: 340) : CGPoint(x: 220, y: 90)
        case .budget: CGPoint(x: 180, y: 400)
        }
    }
}

/// Rekvizita, která zrovna přichází nebo odchází. S omezením pohybu se jen prolne.
private struct PropSwap: ViewModifier {
    let isIn: Bool
    var scale: CGFloat = 1
    var anchor = UnitPoint.center
    var offset: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let isInPlace = isIn || reduceMotion
        content
            .scaleEffect(isInPlace ? 1 : scale, anchor: anchor)
            .offset(y: isInPlace ? 0 : offset)
            .opacity(isIn ? 1 : 0)
    }
}

extension AnyTransition {
    /// Vyroste z jednoho místa a zase do něj zmizí.
    static func scaling(from scale: CGFloat, anchor: UnitPoint = .center) -> AnyTransition {
        .modifier(active: PropSwap(isIn: false, scale: scale, anchor: anchor), identity: PropSwap(isIn: true, scale: scale, anchor: anchor))
    }

    /// Přijede svisle o tolik bodů a zase odjede.
    static func sliding(from offset: CGFloat) -> AnyTransition {
        .modifier(active: PropSwap(isIn: false, offset: offset), identity: PropSwap(isIn: true, offset: offset))
    }
}

/// Rekvizita naskočí, až přes ni přejde barva nové scény.
struct PropEntrance: ViewModifier {
    let order: Int
    /// `false`: rekvizita přichází jinak, nebo už na scéně má být.
    let isNeeded: Bool
    @State private var isIn = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .modifier(PropSwap(isIn: isIn || !isNeeded, scale: 0.4, offset: 50))
            .onAppear {
                withAnimation(
                    reduceMotion ? .easeOut(duration: 0.3) : .spring(response: 0.5, dampingFraction: 0.66).delay(0.32 + Double(order) * 0.08)
                ) { isIn = true }
            }
    }
}

extension View {
    func entrance(_ order: Int, if isNeeded: Bool = true) -> some View { modifier(PropEntrance(order: order, isNeeded: isNeeded)) }

    /// Měkký stín v barvě inkoustu, pod všemi rekvizitami stejný.
    func inkShadow(_ strength: Double = 0.22) -> some View {
        shadow(color: SkrblaTheme.ink.opacity(strength), radius: 18, y: 10)
    }
}

/// Bublina, kterou maskot mluví přímo ve scéně.
struct HostBubble: View {
    let text: String
    /// Kde má ocásek, 0 vlevo a 1 vpravo.
    var tail = 0.3
    /// Šířka, do které se má text zalomit. Bez ní je na jednom řádku.
    var width: CGFloat? = nil
    var size: CGFloat = 17

    var body: some View {
        Text(text)
            .font(.system(size: size, weight: .bold))
            .foregroundStyle(SkrblaTheme.ink)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: width == nil, vertical: true)
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .frame(width: width)
            .background { SpeechShape(tail: tail).fill(.white) }
            .inkShadow(0.18)
    }
}

struct SpeechShape: Shape {
    let tail: Double

    func path(in rect: CGRect) -> Path {
        let x = rect.minX + rect.width * tail, lean: CGFloat = tail < 0.5 ? -8 : 8
        let base = rect.maxY - 6, tip = rect.maxY + 13
        let body = Path(roundedRect: rect, cornerRadius: min(22, rect.height / 2), style: .continuous)
        return body.union(Path { path in
            path.move(to: CGPoint(x: x - 11, y: base))
            path.addQuadCurve(to: CGPoint(x: x + lean, y: tip), control: CGPoint(x: x - 4, y: (base + tip) / 2))
            path.addQuadCurve(to: CGPoint(x: x + 11, y: base), control: CGPoint(x: x + 9, y: (base + tip) / 2))
            path.closeSubpath()
        })
    }
}
