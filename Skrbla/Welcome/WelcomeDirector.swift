//
//  WelcomeDirector.swift
//  Skrbla
//
//  Režie uvítací scény. Drží, v jaké části je příběh, a pro každý snímek spočítá,
//  kde kdo stojí, jak se tváří a co říká. Kreslí to WelcomeScene.
//

import SwiftUI
import UIKit

/// Všechno, co je v jednom snímku vidět.
struct WelcomeFrame {
    struct Actor {
        /// Střed obrázku, podle paty se naklání a mačká.
        var center = CGPoint.zero
        var size: CGFloat = 0
        /// Ve stupních.
        var rotation = 0.0
        var stretch = CGSize(width: 1, height: 1)
        var pose = CostumePose()
        /// Letí se strojem času, točí se kolem svého středu.
        var isFlying = false

        /// Kde na obrazovce je bod těla zadaný v násobcích velikosti od středu.
        func point(_ local: CGPoint) -> CGPoint {
            let pivot = isFlying ? 0 : size / 2
            let x = local.x * size * stretch.width
            let y = (local.y * size - pivot) * stretch.height
            let angle = rotation * .pi / 180
            return CGPoint(
                x: center.x + x * cos(angle) - y * sin(angle),
                y: center.y + pivot + x * sin(angle) + y * cos(angle)
            )
        }
    }

    struct Machine {
        var center = CGPoint.zero
        var size: CGFloat = 0
        var scale = 0.0
        var spin = 0.0
        var energy = 0.0
        var year = 0
    }

    struct Coin {
        var center = CGPoint.zero
        var size: CGFloat = 0
        /// Ve stupních kolem svislé osy.
        var spin = 0.0
    }

    struct Bubble: Identifiable {
        let id: Int
        let line: WelcomeLine
        var scale = 1.0
        var opacity = 1.0
        /// Střed hlavy mluvčího, na který míří ocásek.
        var head = CGPoint.zero
        /// O kolik ji odpověď vytlačila nahoru.
        var lift: CGFloat = 0
    }

    struct Particle: Identifiable {
        enum Kind { case coin, dust }

        let id: Int
        let kind: Kind
        var position: CGPoint
        var velocity: CGVector
        var age = 0.0
        let life: Double
        let size: CGFloat
        let spin: Double

        var opacity: Double { min(1, (life - age) / 0.35) }
    }

    var time = 0.0
    /// Maskot z úvodu, než ho stroj vtáhne.
    var original: Actor?
    var knight: Actor?
    var future: Actor?
    var machine = Machine()
    /// Poloměr, do kterého se ze stroje rozlily oba světy.
    var reveal: CGFloat = 0
    var seam: CGFloat = 0
    var seamGlow = 1.0
    /// Posun pozadí, když panel vyjede nahoru.
    var worldShift: CGFloat = 0
    /// Podlaha, pro kterou je pozadí nakreslené.
    var worldFloor: CGFloat = 0
    var coin: Coin?
    /// Napnutí provazu a paprsku, 0 až 1. Bez hodnoty se nikdo nedrží.
    var tension: Double?
    var bubbles: [Bubble] = []
    var particles: [Particle] = []
    var flash = 0.0
    var titleOpacity = 0.0
}

@MainActor
final class WelcomeDirector {
    // MARK: - Vstupy z obrazovky

    /// Celá obrazovka včetně okrajů.
    var size = CGSize.zero {
        didSet { if size != oldValue { anchoring = 0.6 } }
    }
    /// Spodek výřezu displeje, výš se nic důležitého nekreslí.
    var top: CGFloat = 0
    /// Horní hrana panelu s přihlášením.
    var targetFloor: CGFloat = 0
    /// Omezený pohyb: ukáže se rovnou hotová scéna a mění se jen bubliny.
    var isCalm = false
    /// Čeká se na server.
    var isBusy = false
    /// Píše se heslo, oba si zakryjí oči.
    var isCovered = false {
        didSet {
            guard isCovered != oldValue, isPlaying else { return }
            isCovered ? say(WelcomeLine.password, holdsLast: true) : hush()
        }
    }

    // MARK: - Stav příběhu

    private enum Stage: Equatable {
        /// Kryt ještě leží přes obrazovku, stojí tu jen maskot z úvodu.
        case waiting
        case arrival
        case tugging
        case victory(TugOfWar.Side)
    }

    private var stage = Stage.waiting
    /// Čas od začátku scény a od začátku její části.
    private var clock = 0.0
    private var stageTime = 0.0
    private var lastDate: Date?
    private var lastFrame = WelcomeFrame()

    private var game = TugOfWar()
    private var spin = 0.0
    private var surge = 0.0
    private var floor: CGFloat = 0
    private var worldFloor: CGFloat = 0
    /// Po změně velikosti obrazovky se panel chvíli usazuje, podlaha se ho zatím drží natvrdo.
    private var anchoring = 0.0
    /// 1 když se stroj do výšky scény vejde.
    private var machineRoom = 1.0

    private var refusedAt = -10.0
    private var celebratedAt: Double?
    private var pokedAt: [Double] = [-10, -10]
    private var pokeCount = 0

    private var particles: [WelcomeFrame.Particle] = []
    private var nextID = 0
    private var done: Set<Cue> = []

    private enum Cue: Hashable { case rumble, blast, knightDown, futureDown, meeting, coin, coinDown, grab, tug, crash, back }

    private var isPlaying: Bool { stage == .tugging }

    /// Zvedne oponu, první snímek naváže na úvodní obrazovku.
    func start() {
        guard stage == .waiting else { return }
        go(to: isCalm ? .tugging : .arrival)
        if isCalm { nextTalk = 1 }
    }

    private func go(to next: Stage) {
        stage = next
        stageTime = 0
        done = []
    }

    /// Špatné heslo nebo nepovedené přihlášení.
    func refuse() {
        refusedAt = clock
        guard isPlaying else { return }
        say(WelcomeLine.refused)
    }

    /// Přihlášeno.
    func celebrate() {
        celebratedAt = clock
        say(WelcomeLine.welcome, holdsLast: true, together: true)
        if !isCalm { rain(16) }
    }

    /// Přihlášení se hned zase zrušilo, hraje se dál.
    func settle() {
        guard celebratedAt != nil else { return }
        celebratedAt = nil
        hush()
    }

    // MARK: - Doteky

    private var dragStart: CGPoint?
    private var hasHelped = false

    func drag(to point: CGPoint) {
        guard stage == .tugging, !isCalm, celebratedAt == nil else { return }
        let start = dragStart ?? point
        dragStart = start
        let way = (point.x - start.x) / max(min(size.width, 500) * 0.24, 1)
        game.pull = abs(way) < 0.08 ? 0 : way
        if abs(way) > 0.3 { hasHelped = true }
    }

    func endDrag(at point: CGPoint) {
        let start = dragStart
        dragStart = nil
        game.pull = 0
        guard start.map({ hypot(point.x - $0.x, point.y - $0.y) < 12 }) ?? true else { return }
        tap(point)
    }

    private func tap(_ point: CGPoint) {
        guard stage != .waiting, !isCalm, celebratedAt == nil else { return }
        let machine = lastFrame.machine
        if stage == .tugging, machine.scale > 0.5,
           hypot(point.x - machine.center.x, point.y - machine.center.y) < machine.size * 0.62 {
            surge = 1
            rain(9)
            impact(.heavy, 0.9)
            say(WelcomeLine.overload, together: true)
            return
        }
        for (side, actor) in [(TugOfWar.Side.knight, lastFrame.knight), (.future, lastFrame.future)] {
            guard let actor, hypot(point.x - actor.center.x, point.y - actor.center.y) < max(actor.size * 0.6, 44) else { continue }
            pokedAt[side == .knight ? 0 : 1] = clock
            impact(.soft, 0.9)
            guard stage == .tugging else { return }
            hasHelped = true
            game.cheer(side)
            pokeCount += 1
            if !isCovered, !isBusy { say([WelcomeLine.poked(side, pokeCount)]) }
            return
        }
    }

    // MARK: - Snímek

    /// Posune scénu do okamžiku `date`. Pro stejný okamžik vrátí stejný snímek.
    func frame(at date: Date) -> WelcomeFrame {
        guard size.width > 0, targetFloor > 0 else { return WelcomeFrame() }
        if let lastDate, date <= lastDate { return lastFrame }
        // Po návratu z pozadí se zameškaný čas nedohání.
        let dt = min(lastDate.map { date.timeIntervalSince($0) } ?? 0, 0.1)
        lastDate = date
        lastFrame = advance(dt)
        return lastFrame
    }

    private func advance(_ dt: Double) -> WelcomeFrame {
        if stage != .waiting {
            clock += dt
            stageTime += dt
        }
        let stand = settleFloor(dt)
        let room = stand - top
        machineRoom += ((room > 330 ? 1 : 0) - machineRoom) * (1 - exp(-9 * dt))
        surge *= exp(-dt * 1.8)

        var frame = WelcomeFrame()
        frame.time = isCalm ? 0 : clock
        frame.worldFloor = worldFloor
        frame.worldShift = stand - worldFloor
        frame.seam = size.width / 2
        frame.machine.size = min(size.width * 0.44, room * 0.33, 250)
        frame.machine.center = CGPoint(x: size.width / 2, y: top + 44 + frame.machine.size * 0.54)
        frame.machine.year = Self.year
        frame.machine.energy = surge

        switch stage {
        case .waiting:
            frame.original = original()
        case .arrival:
            arrive(stageTime, stand, &frame)
        case .tugging:
            tug(dt, stand, &frame)
        case .victory(let winner):
            win(winner, stageTime, stand, &frame)
        }

        if isBusy { frame.machine.energy = max(frame.machine.energy, 0.55 + 0.1 * sin(clock * 9)) }
        frame.machine.scale *= machineRoom
        spin += dt * (0.10 + 1.6 * frame.machine.energy)
        frame.machine.spin = isCalm ? 0 : spin
        if frame.machine.energy > 0.05, !isCalm {
            let shake = frame.machine.energy * 5
            frame.machine.center.x += sin(clock * 71) * shake
            frame.machine.center.y += sin(clock * 57 + 1) * shake
        }

        finish(&frame, dt, stand)
        frame.titleOpacity *= machineRoom
        return frame
    }

    /// Podlaha dojíždí za panelem, i když ten změní výšku skokem.
    private func settleFloor(_ dt: Double) -> CGFloat {
        anchoring -= dt
        guard anchoring <= 0, stage != .waiting else {
            floor = targetFloor
            worldFloor = targetFloor
            return targetFloor
        }
        var next = isCalm ? targetFloor : floor + (targetFloor - floor) * (1 - exp(-13 * dt))
        if abs(targetFloor - next) < 0.3 { next = targetFloor }
        floor = next
        // Krajina se kreslí pro nejnižší podlahu a s vyšším panelem jen popojede nahoru.
        worldFloor = max(worldFloor, next)
        return next
    }

    // MARK: - Rozestavení

    private func mascotSize(_ stand: CGFloat) -> CGFloat {
        max(56, min(size.width * 0.34, (stand - top) * 0.46, 190))
    }

    private func home(_ side: TugOfWar.Side, _ stand: CGFloat) -> WelcomeFrame.Actor {
        let mascot = mascotSize(stand)
        let reach = min(size.width * 0.285, mascot * 1.35)
        return WelcomeFrame.Actor(
            center: CGPoint(x: size.width / 2 + side.direction * reach, y: stand - mascot * 0.455),
            size: mascot,
            pose: CostumePose(look: CGPoint(x: -side.direction * 0.8, y: 0), time: isCalm ? 0 : clock)
        )
    }

    private func original() -> WelcomeFrame.Actor {
        // Stejné místo a velikost jako v LaunchView.
        WelcomeFrame.Actor(center: CGPoint(x: size.width / 2, y: size.height / 2), size: LaunchView.mascotSize)
    }

    private static let year = Calendar(identifier: .gregorian).component(.year, from: Date())
    private static let pastYear = 1386, futureYear = 2387

    // MARK: - Příchod

    private func arrive(_ t: Double, _ stand: CGFloat, _ frame: inout WelcomeFrame) {
        let gate = frame.machine.center
        frame.machine.scale = Ease.outBack(t / 0.5)
        frame.machine.energy = max(surge, t < 1.8 ? 0.35 + 0.65 * Ease.inOut((t - 0.4) / 1.3) : exp(-(t - 1.8) * 2.6))

        // Stroj maskota nadzvedne, roztočí a vcucne.
        if t < 1.0 {
            var actor = original()
            let crouch = Ease.pulse(t / 0.42)
            let pull = Ease.inCubic((t - 0.38) / 0.6)
            let start = actor.center
            actor.stretch = CGSize(width: 1 + 0.12 * crouch - 0.25 * pull, height: 1 - 0.16 * crouch + 0.25 * pull)
            actor.isFlying = t > 0.38
            if actor.isFlying {
                actor.center = CGPoint(
                    x: start.x + (gate.x - start.x) * pull + sin(pull * .pi * 2) * 30 * (1 - pull),
                    y: start.y + (gate.y - start.y) * pull
                )
                actor.rotation = pull * pull * 700
                actor.size *= 1 - 0.95 * pull
            }
            frame.original = actor
        }

        // Letopočet se zblázní.
        if t > 0.95, t < 1.8 { frame.machine.year = 1000 + Int((t * 7919).truncatingRemainder(dividingBy: 1) * 1900) }
        cue(.rumble, t > 1.0) { impact(.heavy, 0.7) }

        if t >= 1.8 {
            cue(.blast, true) { impact(.rigid, 1) }
            let spread = Ease.outCubic((t - 1.8) / 0.9)
            frame.reveal = spread >= 1 ? .infinity : spread * hypot(size.width, size.height)
            frame.flash = max(0, 1 - (t - 1.8) / 0.4)
            frame.seamGlow = Ease.inOut((t - 2.7) / 0.3)
            frame.titleOpacity = Ease.inOut((t - 2.2) / 0.6)
            frame.machine.year = t < 2.6 ? Self.pastYear : t < 3.4 ? Self.futureYear : Self.year
        }

        frame.knight = thrown(.knight, t - 1.85, from: gate, stand, .knightDown)
        frame.future = thrown(.future, t - 2.1, from: gate, stand, .futureDown)

        cue(.meeting, t > 3.1) { say(WelcomeLine.meeting) }

        // Mince vypadne ze stroje, odrazí se a oba po ní chňapnou.
        let drop = t - 4.6
        if drop > 0 {
            cue(.coin, true) { surge = 0.5 }
            let hold = hands(frame, stand)
            let radius = coinSize(stand) / 2
            let ground = stand - radius
            let fall = min(1, drop / 0.45)
            var y = gate.y + (ground - gate.y) * fall * fall
            if drop > 0.45 {
                cue(.coinDown, true) { impact(.light, 0.8) }
                let bounce = min(1, (drop - 0.45) / 0.5)
                y = ground + (hold.y - ground) * Ease.outBack(bounce)
            }
            frame.coin = .init(center: CGPoint(x: size.width / 2, y: y), size: radius * 2, spin: 720 * (1 - Ease.outCubic(drop / 1.05)))
            if drop > 0.8 {
                cue(.grab, true) { impact(.medium, 0.8) }
                frame.tension = Ease.outCubic((drop - 0.8) / 0.25)
            }
        }
        if t > 5.75 {
            game = TugOfWar(start: .random(in: 0...50))
            nextTalk = 0.6
            go(to: .tugging)
        }
    }

    /// Let ze stroje na své místo, přistání s dopružením.
    private func thrown(
        _ side: TugOfWar.Side, _ t: Double, from gate: CGPoint, _ stand: CGFloat, _ landing: Cue
    ) -> WelcomeFrame.Actor? {
        guard t > 0 else { return nil }
        var actor = home(side, stand)
        let flight = 0.72
        if t < flight {
            let share = t / flight
            actor.isFlying = true
            actor.center = CGPoint(
                x: gate.x + (actor.center.x - gate.x) * share,
                y: gate.y + (actor.center.y - gate.y) * share * share - sin(share * .pi) * 46
            )
            actor.rotation = side.direction * 540 * (1 - share)
            actor.size *= 0.2 + 0.8 * Ease.outCubic(share * 1.4)
            actor.pose.feeling = .shocked
        } else {
            cue(landing, true) {
                impact(.medium, 1)
                puff(CGPoint(x: actor.center.x, y: stand))
            }
            actor.stretch = Ease.wobble(t - flight, 0.26)
            actor.pose.feeling = t < flight + 1.1 ? .shocked : .puzzled
        }
        return actor
    }

    // MARK: - Přetahovaná

    private func tug(_ dt: Double, _ stand: CGFloat, _ frame: inout WelcomeFrame) {
        showWorlds(&frame)
        let isPaused = isBusy || celebratedAt != nil
        if isCalm {
            nextTalk -= dt
        } else {
            nextTalk -= dt
            if isPaused { game.pull = 0 }
            if let winner = game.step(dt), !isPaused {
                impact(.heavy, 1)
                hush()
                spoken = []
                go(to: .victory(winner))
                win(winner, 0, stand, &frame)
                return
            }
            tickWhilePulling(dt)
        }
        talk()

        let shift = CGFloat(game.position) * min(size.width * 0.12, 90) * mascotSize(stand) / 140
        let heave = isCalm ? 0.5 : pow(max(0, sin(clock * 5.2)), 3)
        var knight = home(.knight, stand), future = home(.future, stand)
        for (actor, side) in [(\WelcomeFrame.knight, TugOfWar.Side.knight), (\.future, .future)] {
            var body = side == .knight ? knight : future
            // Kdo prohrává, víc se zapře.
            let losing = max(0, -game.position * side.direction)
            let effort = isPaused ? 0.2 : 0.6 + 0.4 * losing
            body.center.x += shift
            body.rotation = side.direction * (6 + 9 * effort + 3 * heave)
            body.stretch = CGSize(width: 1 + 0.03 * heave, height: 1 - 0.03 * heave)
            if !isCalm, !isPaused { body.center.x += sin(clock * 47 + side.direction) * 0.9 * effort }
            body.pose.feeling = isPaused ? .calm : .straining
            if isPaused { body.pose.look = CGPoint(x: -side.direction * 0.4, y: -1) }
            frame[keyPath: actor] = body
            if side == .knight { knight = body } else { future = body }
        }
        if abs(game.velocity) > 0.9, Int(clock * 60) % 7 == 0 {
            let loser = game.velocity > 0 ? knight : future
            puff(CGPoint(x: loser.center.x, y: stand), count: 1)
        }

        let hold = hands(frame, stand)
        frame.seam = hold.x
        frame.tension = min(1, 0.72 + 0.28 * abs(game.position) + 0.1 * heave)
        frame.coin = .init(center: hold, size: coinSize(stand), spin: 0)
        frame.machine.year = Self.year + Int(
            game.position * Double(game.position < 0 ? Self.year - Self.pastYear : Self.futureYear - Self.year)
        )
    }

    /// Půl cesty mezi rukama, tam visí mince.
    private func hands(_ frame: WelcomeFrame, _ stand: CGFloat) -> CGPoint {
        let left = (frame.knight ?? home(.knight, stand)).point(KnightMascot.hand)
        let right = (frame.future ?? home(.future, stand)).point(FutureMascot.hand)
        return CGPoint(x: (left.x + right.x) / 2, y: (left.y + right.y) / 2)
    }

    private func coinSize(_ stand: CGFloat) -> CGFloat { mascotSize(stand) * 0.34 }

    private func showWorlds(_ frame: inout WelcomeFrame) {
        frame.reveal = .infinity
        frame.machine.scale = 1
        frame.titleOpacity = 1
    }

    // MARK: - Výhra

    private func win(_ winner: TugOfWar.Side, _ t: Double, _ stand: CGFloat, _ frame: inout WelcomeFrame) {
        showWorlds(&frame)
        let shift = winner.direction * min(size.width * 0.12, 90) * mascotSize(stand) / 140
        let back = Ease.inOut((t - 3.0) / 0.6)
        frame.machine.energy = max(surge, t > 2.7 ? Ease.pulse((t - 2.7) / 1.1) : 0)
        frame.machine.year = winner == .knight ? Self.pastYear : Self.futureYear
        cue(.back, t > 2.9) { impact(.medium, 0.7) }

        // Vítěz sebou kecne a pak poskakuje.
        var champion = home(winner, stand)
        let hop = t < 2.9 ? abs(sin(max(0, t - 0.5) * 6)) * Double(champion.size) * 0.16 : 0
        // Jeho svět je teď skoro celá obrazovka, může si stoupnout víc doprostřed.
        let stride = Ease.inOut((t - 0.3) / 0.5) * (1 - back)
        champion.center.x += (shift * (1 - stride) - winner.direction * champion.size * 0.2 * stride) * (1 - back)
        champion.center.y -= hop
        champion.rotation = winner.direction * 24 * Ease.pulse(t / 0.7)
        champion.pose.feeling = .happy
        champion.pose.look = CGPoint(x: -winner.direction * 0.4, y: -0.6)

        // Poražený přeletí do doby toho druhého a zůstane ležet.
        var loser = home(winner.other, stand)
        let origin = loser.center.x + shift
        let landing = size.width / 2 - winner.direction * loser.size * 0.68
        let flight = min(1, t / 0.6)
        loser.center.x = origin + (landing - origin) * flight + (loser.center.x - landing) * back
        loser.center.y -= sin(flight * .pi) * loser.size * 0.7 + sin(back * .pi) * loser.size * 0.5
        loser.isFlying = true
        let lying = winner.direction * (360 + 74)
        loser.rotation = lying * flight + (winner.direction * 720 - lying) * back
        // Vleže je střed těla níž.
        loser.center.y += loser.size * 0.05 * flight * (1 - back)
        loser.pose.feeling = t < 0.5 ? .shocked : back > 0.5 ? .puzzled : .beaten
        loser.pose.look = .zero

        cue(.crash, t > 0.6) {
            impact(.heavy, 1)
            puff(CGPoint(x: landing, y: stand), count: 9)
            rain(10)
            say(WelcomeLine.victory(winner), pace: 0.5)
        }
        frame.knight = winner == .knight ? champion : loser
        frame.future = winner == .knight ? loser : champion

        // Hranice přejede na kraj a zase zpátky.
        let center = size.width / 2
        let edge = center - winner.direction * size.width * 0.44
        let swept = Ease.outCubic(t / 0.7) * (1 - back)
        frame.seam = (center + shift) * (1 - swept) + edge * swept

        // Mince se točí vítězi nad rukou.
        let trophy = CGPoint(
            x: champion.center.x - winner.direction * champion.size * 0.56, y: champion.center.y - champion.size * 0.3
        )
        let rest = hands(WelcomeFrame(knight: home(.knight, stand), future: home(.future, stand)), stand)
        let up = Ease.outBack(t / 0.6)
        let from = CGPoint(x: rest.x + shift, y: rest.y)
        frame.coin = .init(
            center: CGPoint(
                x: from.x + (trophy.x - from.x) * up + (rest.x - trophy.x) * back,
                y: from.y + (trophy.y - from.y) * up + (rest.y - trophy.y) * back
            ),
            size: coinSize(stand), spin: t < 3.6 ? t * 420 : 0
        )
        if t > 3.75 { frame.tension = Ease.outCubic((t - 3.75) / 0.2) }
        if t > 4 {
            game = TugOfWar(start: .random(in: 0...50))
            nextTalk = 1.2
            go(to: .tugging)
        }
    }

    // MARK: - Dokončení snímku

    private func finish(_ frame: inout WelcomeFrame, _ dt: Double, _ stand: CGFloat) {
        let speaking = speech(dt)
        for side in [TugOfWar.Side.knight, .future] {
            let path = side == .knight ? \WelcomeFrame.knight : \WelcomeFrame.future
            guard var actor = frame[keyPath: path] else { continue }

            // Kdo mluví, tváří se podle toho, co říká. V letu a po výhře ne.
            if stage == .tugging || (stage == .arrival && !actor.isFlying) {
                if let line = speaking.first(where: { $0.line.side == side })?.line { actor.pose.feeling = line.feeling }
            }
            if stage == .tugging { actor.pose.isCovered = isCovered }
            let blink = (clock + (side == .knight ? 0 : 1.7)).truncatingRemainder(dividingBy: 3.6)
            actor.pose.isBlinking = !isCalm && clock > 4 && blink < 0.11

            if !isCalm {
                // Ťuknutí ho zmáčkne.
                let poke = Ease.wobble(clock - pokedAt[side == .knight ? 0 : 1], 0.14)
                actor.stretch.width *= poke.width
                actor.stretch.height *= poke.height
                // Zavrtění hlavou, že ne.
                let refusal = clock - refusedAt
                if refusal < 0.8 {
                    let sway = sin(refusal * 26) * (1 - refusal / 0.8)
                    actor.pose.look = CGPoint(x: sway * 1.6, y: 0)
                    actor.center.x += sway * 5
                }
                // Radost z přihlášení.
                if let celebratedAt {
                    let joy = clock - celebratedAt
                    actor.center.y -= abs(sin(joy * 7)) * Double(actor.size) * 0.38
                    actor.rotation = sin(joy * 7) * 8 * side.direction
                }
            }
            if celebratedAt != nil {
                actor.pose.feeling = .happy
                actor.pose.isCovered = false
            }
            frame[keyPath: path] = actor
        }
        if let celebratedAt {
            // Nikdo se už nepřetahuje, mince vyletí nahoru.
            let joy = clock - celebratedAt
            frame.tension = nil
            frame.coin?.center.y -= Ease.outCubic(joy / 0.6) * mascotSize(stand) * 1.1
            frame.coin?.spin = joy * 700
            frame.machine.energy = max(frame.machine.energy, min(1, joy * 2))
        }

        frame.bubbles = speaking.compactMap { bubble in
            guard let actor = bubble.line.side == .knight ? frame.knight : frame.future else { return nil }
            // V nízké scéně je místo jen na jednu.
            if bubble.lift > 0, stand - top < 440 { return nil }
            var bubble = bubble
            // Drží se nad místem, kde maskot stojí, ať text neskáče s ním.
            bubble.head = CGPoint(x: actor.center.x, y: stand - mascotSize(stand) * 1.14)
            return bubble
        }
        moveParticles(dt, stand)
        frame.particles = particles
    }

    // MARK: - Řeč

    private var script: [WelcomeLine] = []
    private var holdsLast = false
    private var spoken: [(id: Int, line: WelcomeLine, age: Double, isLast: Bool)] = []
    private var pause = 0.0
    /// Jak rychle přijde odpověď, 1 je v klidu.
    private var pace = 1.0
    private var nextTalk = 0.0
    private var talks: [[WelcomeLine]] = []
    private var talkCount = 0

    /// Začne nový rozhovor, ten starý se utne.
    private func say(_ lines: [WelcomeLine], holdsLast: Bool = false, together: Bool = false, pace: Double = 1) {
        spoken = []
        self.pace = pace
        self.holdsLast = holdsLast
        pause = 0
        nextTalk = 2.2
        if together {
            script = []
            for line in lines { append(line, isLast: true) }
        } else {
            script = lines
        }
    }

    private func hush() {
        script = []
        holdsLast = false
        nextTalk = 1
    }

    /// Mezi hádkami je chvíle klid.
    private func talk() {
        guard nextTalk <= 0, script.isEmpty, spoken.isEmpty, !isBusy, !isCovered, celebratedAt == nil else { return }
        talkCount += 1
        // Dokud do hry nikdo nezasáhl, občas si o pomoc řeknou.
        if !hasHelped, !isCalm, talkCount % 3 == 1 {
            say(WelcomeLine.hint)
            return
        }
        if talks.isEmpty { talks = WelcomeLine.talks.shuffled() }
        say(talks.removeLast())
    }

    private func append(_ line: WelcomeLine, isLast: Bool) {
        spoken.removeAll { $0.line.side == line.side }
        spoken.append((nextID, line, 0, isLast))
        nextID += 1
    }

    private func speech(_ dt: Double) -> [WelcomeFrame.Bubble] {
        pause -= dt
        if pause <= 0, !script.isEmpty {
            let line = script.removeFirst()
            append(line, isLast: script.isEmpty)
            pause = line.duration * pace
        }
        for index in spoken.indices { spoken[index].age += dt }
        // Předchozí věta zůstane vidět, dokud na ni druhý odpovídá.
        spoken.removeAll { item in
            !(holdsLast && item.isLast) && item.age > item.line.duration * (item.isLast ? 1.25 : 1.9)
        }
        if !spoken.isEmpty || !script.isEmpty { nextTalk = max(nextTalk, 1.5) }
        let newest = spoken.last
        return spoken.map { item in
            let end = item.line.duration * (item.isLast ? 1.25 : 1.9)
            let leaving = holdsLast && item.isLast ? 1 : min(1, (end - item.age) / 0.18)
            return WelcomeFrame.Bubble(
                id: item.id, line: item.line,
                scale: isCalm ? 1 : Ease.outBack(item.age / 0.28), opacity: min(1, item.age / 0.12) * leaving,
                // Vedle sebe se dvě bubliny nevejdou, starší uhne nahoru.
                lift: newest.map { $0.id == item.id ? 0 : 52 * (isCalm ? 1 : Ease.outCubic($0.age / 0.22)) } ?? 0
            )
        }
    }

    // MARK: - Drobnosti

    private func puff(_ point: CGPoint, count: Int = 6) {
        guard !isCalm else { return }
        for _ in 0..<count {
            emit(.dust, point, CGVector(dx: .random(in: -110...110), dy: .random(in: -70 ... -10)), life: 0.55, size: .random(in: 10...22))
        }
    }

    /// Mince, které ze stroje vyprší do stran.
    private func rain(_ count: Int) {
        let gate = lastFrame.machine
        let start = machineRoom > 0.5 ? gate.center : CGPoint(x: size.width / 2, y: top)
        for _ in 0..<count {
            emit(.coin, start, CGVector(dx: .random(in: -260...260), dy: .random(in: -420 ... -60)), life: 2.2, size: .random(in: 16...26))
        }
    }

    private func emit(_ kind: WelcomeFrame.Particle.Kind, _ point: CGPoint, _ velocity: CGVector, life: Double, size: CGFloat) {
        guard !isCalm else { return }
        particles.append(.init(
            id: nextID, kind: kind, position: point, velocity: velocity, life: life, size: size, spin: .random(in: 300...800)
        ))
        nextID += 1
    }

    private func moveParticles(_ dt: Double, _ stand: CGFloat) {
        for index in particles.indices {
            var item = particles[index]
            item.age += dt
            if item.kind == .coin { item.velocity.dy += 1500 * dt }
            item.position.x += item.velocity.dx * dt
            item.position.y += item.velocity.dy * dt
            let ground = stand - item.size / 2
            if item.kind == .coin, item.position.y > ground, item.velocity.dy > 0 {
                item.position.y = ground
                item.velocity = CGVector(dx: item.velocity.dx * 0.7, dy: item.velocity.dy * -0.45)
            }
            particles[index] = item
        }
        particles.removeAll { $0.age >= $0.life }
    }

    /// Udělá něco jednou za část příběhu.
    private func cue(_ cue: Cue, _ isDue: Bool, _ action: () -> Void) {
        guard isDue, !done.contains(cue) else { return }
        done.insert(cue)
        action()
    }

    private var sinceTick = 0.0

    /// Provaz při tažení drnčí v prstech.
    private func tickWhilePulling(_ dt: Double) {
        sinceTick += dt
        guard game.pull != 0, sinceTick > 0.11 else { return }
        sinceTick = 0
        impact(.light, 0.25 + 0.6 * abs(game.position))
    }

    private var generators: [UIImpactFeedbackGenerator.FeedbackStyle: UIImpactFeedbackGenerator] = [:]

    private func impact(_ style: UIImpactFeedbackGenerator.FeedbackStyle, _ intensity: Double) {
        let generator = generators[style] ?? UIImpactFeedbackGenerator(style: style)
        generators[style] = generator
        generator.impactOccurred(intensity: min(1, intensity))
        generator.prepare()
    }
}

// MARK: - Křivky

/// Vstup mimo 0 až 1 se ořízne, takže se dá psát rovnou (čas - začátek) / délka.
private enum Ease {
    private static func clip(_ value: Double) -> Double { max(0, min(1, value)) }

    static func inOut(_ value: Double) -> Double {
        let x = clip(value)
        return x * x * (3 - 2 * x)
    }

    static func inCubic(_ value: Double) -> Double { pow(clip(value), 3) }
    static func outCubic(_ value: Double) -> Double { 1 - pow(1 - clip(value), 3) }

    /// Mírně přeletí cíl a vrátí se.
    static func outBack(_ value: Double) -> Double {
        let rest = clip(value) - 1
        return 1 + 2.7 * pow(rest, 3) + 1.7 * pow(rest, 2)
    }

    /// Nahoru a zase dolů.
    static func pulse(_ value: Double) -> Double { sin(clip(value) * .pi) }

    /// Zmáčknutí, které se dopruží.
    static func wobble(_ time: Double, _ depth: Double) -> CGSize {
        guard time >= 0, time < 1.5 else { return CGSize(width: 1, height: 1) }
        let amount = depth * exp(-6 * time) * cos(19 * time)
        return CGSize(width: 1 + amount, height: 1 - amount)
    }
}
