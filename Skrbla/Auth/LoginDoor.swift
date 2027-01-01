//
//  LoginDoor.swift
//  Skrbla
//
//  Dveře, ve kterých stojí vrátný. Kolem nich svítí, kolik času zbývá, a kdo neprošel, před toho spadne mříž.
//

import SwiftUI

struct LoginDoor: View {
    let stage: LoginRequests.Stage
    let expiresAt: Date
    let size: CGSize
    /// Vrátný už vykoukl.
    let isUp: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @State private var glassesDrop: CGFloat = 0
    @State private var areBarsDown = false
    @State private var slams = 0
    @State private var isHurrying = false

    /// Kousek dveří zajíždí za panel, který má kulaté rohy.
    static let tuck: CGFloat = 26
    private static let band: CGFloat = 26
    /// Posledních pár vteřin odpočet zčervená.
    static let hurry: TimeInterval = 20

    private var mascot: CGFloat { size.width * 0.74 }
    private var outline: UnevenRoundedRectangle {
        UnevenRoundedRectangle(topLeadingRadius: size.width / 2, topTrailingRadius: size.width / 2, style: .circular)
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            inside
            occupant
            if stage == .denied { bars.transition(.identity) }
        }
        .frame(width: size.width, height: size.height)
        .clipShape(outline)
        .overlay { outline.strokeBorder(frameColor, lineWidth: Self.band) }
        .overlay {
            DoorLights(
                mood: mood, expiresAt: expiresAt, band: Self.band, visibleHeight: size.height - Self.tuck, isOn: isUp
            )
        }
        .overlay(alignment: .top) { sign }
        // Mříž dopadne tak, že se zatřesou celé dveře.
        .keyframeAnimator(initialValue: CGFloat.zero, trigger: slams) { view, shake in
            view.offset(y: shake)
        } keyframes: { _ in
            CubicKeyframe(reduceMotion ? 0 : 9, duration: 0.05)
            CubicKeyframe(reduceMotion ? 0 : -5, duration: 0.07)
            SpringKeyframe(0, duration: 0.4, spring: .bouncy(duration: 0.25, extraBounce: 0.2))
        }
        .sensoryFeedback(.impact(weight: .heavy), trigger: slams)
        .task(id: stage) { await act() }
        .task(id: expiresAt) {
            isHurrying = false
            try? await Task.sleep(for: .seconds(max(0, expiresAt.timeIntervalSinceNow - Self.hurry)))
            if !Task.isCancelled { isHurrying = true }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityHidden(!isWaiting)
        .accessibilityLabel("Zbývá")
        .accessibilityValue(LoginClock.spoken(LoginClock.secondsLeft(until: expiresAt)))
        .accessibilityAddTraits(.updatesFrequently)
    }

    private var isWaiting: Bool { stage == .asking || stage == .sending }

    private var frameColor: Color { scheme == .dark ? Color(hex: 0x24352E) : SkrblaTheme.ink }

    private var mood: DoorLights.Mood {
        switch stage {
        case .asking: .counting
        case .sending: .chasing
        case .approved: .open
        case .denied: .alarm
        case .wrong, .late: .out
        }
    }

    // MARK: Uvnitř

    private var inside: some View {
        ZStack {
            Color(hex: 0x15231F)
            // Za dveřmi se svítí. Po schválení naplno, po zamítnutí na toho, kdo tam nemá co dělat.
            RadialGradient(
                colors: [glow, glow.opacity(0)], center: UnitPoint(x: 0.5, y: 0.62), startRadius: 0, endRadius: size.width * 0.62
            )
            if stage == .approved { SkrblaTheme.lime.opacity(0.85).transition(.opacity) }
        }
        .animation(.easeOut(duration: 0.35), value: stage)
    }

    private var glow: Color {
        switch stage {
        case .asking, .sending, .approved: SkrblaTheme.lime.opacity(0.42)
        case .denied: Color(hex: 0xFFE9A8).opacity(0.6)
        case .wrong: SkrblaTheme.mustard.opacity(0.3)
        case .late: .clear
        }
    }

    private var occupant: some View {
        ZStack(alignment: .bottom) {
            if stage == .denied {
                ThiefMascot(size: mascot, hue: .degrees(120), look: CGSize(width: 0, height: 16), isCaught: true)
                    // Za mříží se klepe.
                    .modifier(Shiver(isOn: areBarsDown && !reduceMotion))
                    .transition(entrance)
            } else {
                AgentMascot(size: mascot, feeling: feeling, hasBadge: false, glassesDrop: glassesDrop)
                    .modifier(Breath(isOn: !reduceMotion && stage != .late))
                    .keyframeAnimator(initialValue: Hop(), trigger: stage == .approved) { view, hop in
                        view
                            .scaleEffect(x: 2 - hop.stretch, y: hop.stretch, anchor: .bottom)
                            .offset(y: hop.height)
                    } keyframes: { _ in
                        let strength: CGFloat = stage == .approved && !reduceMotion ? 1 : 0
                        KeyframeTrack(\.height) {
                            CubicKeyframe(6 * strength, duration: 0.12)
                            CubicKeyframe(-46 * strength, duration: 0.2)
                            CubicKeyframe(0, duration: 0.18)
                            CubicKeyframe(-24 * strength, duration: 0.17)
                            SpringKeyframe(0, duration: 0.5, spring: .bouncy)
                        }
                        KeyframeTrack(\.stretch) {
                            CubicKeyframe(1 - 0.08 * strength, duration: 0.12)
                            CubicKeyframe(1 + 0.07 * strength, duration: 0.2)
                            CubicKeyframe(1 - 0.06 * strength, duration: 0.18)
                            SpringKeyframe(1, duration: 0.5, spring: .bouncy)
                        }
                    }
                    .transition(entrance)
            }
        }
        .offset(y: mascot * (stage == .approved ? 0.08 : 0.13))
        .offset(y: isUp || reduceMotion ? 0 : mascot)
    }

    /// Jeden se schová pod práh, druhý zpoza něj vyskočí.
    private var entrance: AnyTransition {
        reduceMotion ? .opacity : .offset(y: mascot)
    }

    private var feeling: Feeling? {
        switch stage {
        case .approved: .happy
        case .wrong: .puzzled
        case .asking, .sending, .late, .denied: nil
        }
    }

    private struct Hop {
        var height: CGFloat = 0
        var stretch: CGFloat = 1
    }

    // MARK: Mříž

    private var bars: some View {
        let steel = LinearGradient(
            colors: [Color(hex: 0x7E8A86), Color(hex: 0xF1F5F2), Color(hex: 0x8E9A95)], startPoint: .leading, endPoint: .trailing
        )
        return ZStack {
            HStack(spacing: 0) {
                ForEach(0..<6, id: \.self) { _ in
                    Capsule().fill(steel).frame(width: 13).frame(maxWidth: .infinity)
                }
            }
            VStack(spacing: size.height * 0.44) {
                ForEach(0..<2, id: \.self) { _ in
                    Rectangle()
                        .fill(LinearGradient(
                            colors: [Color(hex: 0xF1F5F2), Color(hex: 0x8E9A95)], startPoint: .top, endPoint: .bottom
                        ))
                        .frame(height: 13)
                }
            }
        }
        .shadow(color: .black.opacity(0.45), radius: 5, y: 4)
        .padding(.horizontal, Self.band)
        .frame(width: size.width, height: size.height)
        .offset(y: areBarsDown || reduceMotion ? 0 : -size.height - 20)
        .opacity(reduceMotion && !areBarsDown ? 0 : 1)
    }

    // MARK: Cedule

    private var sign: some View {
        Group {
            switch stage {
            case .asking, .sending: LoginClock(expiresAt: expiresAt, calm: SkrblaTheme.lime)
            case .approved: Image(systemName: "lock.open.fill").foregroundStyle(SkrblaTheme.lime)
            case .wrong: Image(systemName: "xmark").foregroundStyle(SkrblaTheme.mustard)
            case .denied: Image(systemName: "hand.raised.fill").foregroundStyle(SkrblaTheme.coral)
            case .late: Image(systemName: "bell.slash.fill").foregroundStyle(.white.opacity(0.7))
            }
        }
        .font(.system(size: 26, weight: .black).width(.expanded))
        .transition(.blurReplace)
        .frame(width: Self.signWidth, height: 52)
        .background(SkrblaTheme.ink, in: Capsule())
        .overlay { Capsule().strokeBorder(isHurrying && isWaiting ? SkrblaTheme.coral : .white.opacity(0.14), lineWidth: 2) }
        .shadow(color: .black.opacity(0.25), radius: 8, y: 4)
        .phaseAnimator([false, true]) { view, isBig in
            view.scaleEffect(isBig && isHurrying && isWaiting && !reduceMotion ? 1.06 : 1)
        } animation: { _ in .easeInOut(duration: 0.5) }
        .offset(y: Self.band / 2 - 26)
        // Cedule se po příchodu ještě zhoupne na hřebíku.
        .rotationEffect(.degrees(isUp || reduceMotion ? 0 : -16), anchor: UnitPoint(x: 0.5, y: -0.6))
        .animation(reduceMotion ? nil : .spring(duration: 0.9, bounce: 0.6).delay(0.25), value: isUp)
        .dynamicTypeSize(.large)
    }

    static let signWidth: CGFloat = 124

    // MARK: Děj

    private func act() async {
        switch stage {
        case .asking:
            areBarsDown = false
            // Občas si stáhne brýle a mrkne se, kdo to je.
            await wait(1.6)
            while !Task.isCancelled {
                withAnimation(.spring(duration: 0.45, bounce: 0.35)) { glassesDrop = reduceMotion ? 0 : 1 }
                await wait(1.5)
                withAnimation(.spring(duration: 0.4, bounce: 0.2)) { glassesDrop = 0 }
                await wait(4.5)
            }
        case .sending:
            withAnimation(.spring(duration: 0.45, bounce: 0.35)) { glassesDrop = reduceMotion ? 0 : 1 }
        case .denied:
            glassesDrop = 0
            await wait(reduceMotion ? 0 : 0.42)
            guard !Task.isCancelled else { return }
            withAnimation(reduceMotion ? .easeOut(duration: 0.3) : .easeIn(duration: 0.2)) { areBarsDown = true }
            await wait(reduceMotion ? 0 : 0.19)
            if !Task.isCancelled { slams += 1 }
        case .approved, .wrong, .late:
            withAnimation(.spring(duration: 0.4, bounce: 0.2)) { glassesDrop = 0 }
        }
    }

    private func wait(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }
}

/// Klidné dýchání, ať vrátný nestojí jako socha.
private struct Breath: ViewModifier {
    let isOn: Bool

    func body(content: Content) -> some View {
        content.phaseAnimator([false, true]) { view, isIn in
            view
                .scaleEffect(x: isOn && isIn ? 0.992 : 1, y: isOn && isIn ? 1.022 : 1, anchor: .bottom)
                .rotationEffect(.degrees(isOn ? (isIn ? 1.1 : -1.1) : 0), anchor: .bottom)
        } animation: { _ in .easeInOut(duration: 1.7) }
    }
}

private struct Shiver: ViewModifier {
    let isOn: Bool

    func body(content: Content) -> some View {
        content.phaseAnimator([-1.0, 1.0]) { view, side in
            view.offset(x: isOn ? 1.6 * side : 0)
        } animation: { _ in .linear(duration: 0.07) }
    }
}

// MARK: - Žárovky

/// Žárovky v rámu dveří. Svítí po obou stranách cedule a s časem zhasínají zdola nahoru.
struct DoorLights: View, Equatable {
    enum Mood { case counting, chasing, open, alarm, out }

    let mood: Mood
    let expiresAt: Date
    let band: CGFloat
    /// Co je pod ním, schovává panel.
    let visibleHeight: CGFloat
    /// Při příchodu se rozsvítí jedna po druhé.
    let isOn: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var previous = Mood.counting
    @State private var changedAt = Date.distantPast
    @State private var litAt: Date?

    nonisolated static func == (a: DoorLights, b: DoorLights) -> Bool {
        a.mood == b.mood && a.expiresAt == b.expiresAt && a.band == b.band && a.visibleHeight == b.visibleHeight && a.isOn == b.isOn
    }

    private struct Glow {
        var level: Double
        var color: Color
        /// Vlna po otevření žárovku nafoukne.
        var swell = 0.0
    }

    /// Jak moc žárovka svítí. Nultá je dole u prahu, poslední u cedule.
    nonisolated static func level(_ index: Int, of count: Int, share: Double) -> Double {
        min(1, max(0, Double(index + 1) - (1 - share) * Double(count)))
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: reduceMotion ? 1 : 1 / 30)) { line in
            Canvas { context, size in draw(in: context, size: size, at: line.date) }
        }
        .allowsHitTesting(false)
        .onChange(of: mood) { old, _ in
            previous = old
            changedAt = .now
        }
        .onChange(of: isOn, initial: true) { _, isOn in
            if isOn, litAt == nil { litAt = .now }
        }
    }

    private func draw(in context: GraphicsContext, size: CGSize, at now: Date) {
        let radius = size.width / 2 - band / 2
        let jamb = max(0, visibleHeight - size.width / 2 - 8)
        // Cedule uprostřed žárovky zakrývá, oblouk proto končí před ní.
        let gap = asin(min(1, (LoginDoor.signWidth / 2 + 14) / radius))
        let arc = radius * (.pi / 2 - gap)
        let count = max(4, Int((jamb + arc) / 21))
        let step = (jamb + arc) / CGFloat(count - 1)

        for index in 0..<count {
            let way = CGFloat(index) * step
            let place: CGPoint
            if way < jamb {
                place = CGPoint(x: -radius, y: size.width / 2 + jamb - way)
            } else {
                let angle = (way - jamb) / radius
                place = CGPoint(x: -radius * cos(angle), y: size.width / 2 - radius * sin(angle))
            }
            for side in [CGFloat(1), -1] {
                let glow = blended(index, of: count, isLeft: side > 0, at: now)
                bulb(glow, at: CGPoint(x: size.width / 2 + place.x * side, y: place.y), in: context)
            }
        }
    }

    private func bulb(_ glow: Glow, at center: CGPoint, in context: GraphicsContext) {
        let radius = 4.6 + 2.6 * glow.swell
        func circle(_ radius: Double) -> Path {
            Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
        }
        context.fill(circle(radius), with: .color(.white.opacity(0.13)))
        guard glow.level > 0.01 else { return }
        context.fill(circle(radius * 2.5), with: .radialGradient(
            Gradient(colors: [glow.color.opacity(0.5 * glow.level), glow.color.opacity(0)]),
            center: center, startRadius: 0, endRadius: radius * 2.5
        ))
        context.fill(circle(radius), with: .color(glow.color.opacity(glow.level)))
        context.fill(circle(radius * 0.42), with: .color(.white.opacity(0.75 * glow.level)))
    }

    /// Stará a nová nálada se prolnou, ať žárovky nepřeskočí.
    private func blended(_ index: Int, of count: Int, isLeft: Bool, at now: Date) -> Glow {
        let new = glow(mood, index, of: count, isLeft: isLeft, at: now)
        let mix = min(1, max(0, now.timeIntervalSince(changedAt) / 0.35))
        guard mix < 1, !reduceMotion else { return new }
        let old = glow(previous, index, of: count, isLeft: isLeft, at: now)
        return Glow(
            level: old.level + (new.level - old.level) * mix,
            color: old.level > new.level && new.level == 0 ? old.color : new.color,
            swell: new.swell * mix
        )
    }

    private func glow(_ mood: Mood, _ index: Int, of count: Int, isLeft: Bool, at now: Date) -> Glow {
        let since = now.timeIntervalSince(changedAt)
        let position = Double(index) / Double(count - 1)
        switch mood {
        case .counting:
            let left = expiresAt.timeIntervalSince(now)
            var level = Self.level(index, of: count, share: min(1, left / LoginRequests.lifetime))
            let isLast = left <= LoginDoor.hurry
            if !reduceMotion {
                // Rozsvěcení po příchodu a neklid té, která zrovna dohasíná.
                level *= min(1, max(0, (litAt.map { now.timeIntervalSince($0) } ?? 0) * 1.6 - position) * 5)
                if level > 0, level < 1 { level *= 0.75 + 0.25 * sin(left * 9) }
                if isLast { level *= 0.72 + 0.28 * cos(left * 2 * .pi) }
            }
            return Glow(level: level, color: isLast ? SkrblaTheme.coral : SkrblaTheme.lime)
        case .chasing:
            guard !reduceMotion else { return Glow(level: 0.7, color: SkrblaTheme.lime) }
            let head = (since * 1.3).truncatingRemainder(dividingBy: 1.25)
            let tail = head - position
            return Glow(level: tail > 0 ? 0.16 + 0.84 * exp(-tail * 5) : 0.16, color: SkrblaTheme.lime)
        case .open:
            guard !reduceMotion else { return Glow(level: 1, color: SkrblaTheme.lime) }
            let wave = exp(-pow((since * 1.9 - position) * 4, 2)) + exp(-pow((since * 1.9 - 0.9 - position) * 4, 2))
            return Glow(level: 1, color: SkrblaTheme.lime, swell: min(1, wave))
        case .alarm:
            let color = isLeft ? SkrblaTheme.coral : SkrblaTheme.sky
            guard !reduceMotion else { return Glow(level: 0.8, color: color) }
            // Maják: strany se střídají jednou za vteřinu, pomaleji než by mohlo vadit očím.
            let turn = sin(since * 2 * .pi) * (isLeft ? 1 : -1)
            return Glow(level: 0.18 + 0.82 * min(1, max(0, turn * 2.4 + 0.5)), color: color)
        case .out:
            return Glow(level: 0, color: SkrblaTheme.lime)
        }
    }
}

// MARK: - Hodiny

/// Zbývající čas, číslice se přetáčejí. Na ceduli nade dveřmi i v liště nad taby.
struct LoginClock: View {
    let expiresAt: Date
    var calm = Color.primary

    var body: some View {
        TimelineView(.periodic(from: expiresAt.addingTimeInterval(-LoginRequests.lifetime), by: 1)) { line in
            let left = Self.secondsLeft(until: expiresAt, at: line.date)
            Text(Self.text(left))
                .monospacedDigit()
                .lineLimit(1)
                .contentTransition(.numericText(value: Double(left)))
                .animation(.snappy(duration: 0.35), value: left)
                .foregroundStyle(Double(left) <= LoginDoor.hurry ? SkrblaTheme.coral : calm)
        }
    }

    /// Tik přijde o chlup vedle celé vteřiny, bez rezervy by číslo občas přeskočilo.
    nonisolated static func secondsLeft(until end: Date, at now: Date = .now) -> Int {
        max(0, Int((end.timeIntervalSince(now) - 0.05).rounded(.up)))
    }

    nonisolated static func text(_ seconds: Int) -> String {
        "\(seconds / 60):" + String(format: "%02d", seconds % 60)
    }

    nonisolated static func spoken(_ seconds: Int) -> String {
        Duration.seconds(seconds).formatted(
            .units(allowed: [.minutes, .seconds], width: .wide).locale(Locale(identifier: "cs_CZ"))
        )
    }
}
