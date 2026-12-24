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
        /// Jak daleko je stroj složený kolem díry, viz `TimeMachine`.
        var assembly = 2.0
        var portal = 1.0
        /// Zmáčknutí, když stroj něco dáví.
        var stretch = CGSize(width: 1, height: 1)
    }

    /// Hladová díra ze startu aplikace.
    struct Hole {
        var center: CGPoint
        var radius: CGFloat
        var stretch = CGSize(width: 1, height: 1)
        var spin = 0.0
        /// Rosolovité vlnění okraje.
        var wobble = 0.0
        /// 1 když je jícen úplně tmavý.
        var hunger = 0.0
        var opacity = 1.0
    }

    /// Natažení maskota k díře.
    struct Pull {
        var strength: CGFloat
        var twist: Double
    }

    struct Tunnel {
        var center: CGPoint
        var radius: CGFloat
        /// 1 když se proplétá minulost s budoucností.
        var split = 0.0
    }

    struct Year: Identifiable {
        let year: Int
        var center: CGPoint
        var scale: CGFloat
        var opacity: Double

        var id: Int { year }
    }

    /// Barevná stopa za letícím maskotem, od nejnovějšího bodu.
    struct Trail {
        let side: TugOfWar.Side
        var points: [CGPoint]
        var width: CGFloat
        var opacity: Double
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
        enum Kind {
            case coin, dust
            /// Hvězdička z nárazu, sliz z díry a chlup z maskota.
            case star, goo, fur
            /// Čára, kterou díra vcucává okolí.
            case streak
            /// Rázová vlna.
            case ring
        }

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
    /// Maskot z úvodu, než ho díra sežere.
    var original: Actor?
    var hole: Hole?
    var pull: Pull?
    var tunnel: Tunnel?
    var years: [Year] = []
    var trails: [Trail] = []
    var knight: Actor?
    var future: Actor?
    var machine = Machine()
    /// Za maskoty stojí oba světy, jinak je tu jen pozadí úvodu.
    var hasWorlds = false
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
    /// Otřes kamery, 0 až 1.
    var punch = 0.0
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

    /// Přihlášení může vyjet. Volá se jednou.
    var onReady: (() -> Void)?

    private enum Stage: Equatable {
        /// Kryt ještě leží přes obrazovku, stojí tu jen maskot z úvodu.
        case waiting
        /// Díra maskota sežere a protáhne tunelem.
        case hunt
        /// Kolem díry se složí stroj času a oba vyprskne.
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
    private var punch = 0.0
    private var flash = 0.0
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

    private enum Cue: Hashable {
        case hop1, hop2, open, gulp, burp, lunge, split
        case ready, slam, gag, knightOut, futureOut, knightDown, futureDown, meeting, coin, coinDown, grab
        case crash, back
    }

    private var isPlaying: Bool { stage == .tugging }

    /// Zvedne oponu. Po startu aplikace první snímek naváže na úvodní obrazovku a maskota
    /// sežere díra, po odhlášení se už jen vyletí z tunelu.
    func start(afterLaunch: Bool) {
        guard stage == .waiting else { return }
        go(to: afterLaunch ? .hunt : .arrival)
        if isCalm { calmDown() }
    }

    /// Bez pohybu se rovnou ukáže hotová scéna.
    private func calmDown() {
        go(to: .tugging)
        nextTalk = 1
        ready()
    }

    private func ready() {
        onReady?()
        onReady = nil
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
        if stage == .hunt {
            // Kdo spěchá, úvod přeskočí.
            flash = 1
            particles = []
            impact(.light, 0.8)
            go(to: .arrival)
            return
        }
        let machine = lastFrame.machine
        if stage == .tugging, machine.scale > 0.5,
           hypot(point.x - machine.center.x, point.y - machine.center.y) < machine.size * 0.62 {
            surge = 1
            punch = max(punch, 0.4)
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
        // Po návratu z pozadí se zameškaný čas nedohání. V úvodu se nesmí přeskočit
        // ani okamžik, při záseku se jen zpomalí.
        let longest = stage == .hunt || stage == .arrival ? 1.0 / 25 : 0.1
        let dt = min(lastDate.map { date.timeIntervalSince($0) } ?? 0, longest)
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
        punch *= exp(-dt * 6.5)
        flash *= exp(-dt * 9)
        if isCalm, stage == .hunt || stage == .arrival { calmDown() }

        var frame = WelcomeFrame()
        frame.time = isCalm ? 0 : clock
        frame.worldFloor = worldFloor
        frame.worldShift = stand - worldFloor
        frame.seam = size.width / 2
        frame.machine.size = min(size.width * 0.46, room * 0.37, 280)
        frame.machine.center = CGPoint(x: size.width / 2, y: top + 14 + frame.machine.size * 0.54)
        frame.machine.year = Self.year
        frame.machine.energy = surge

        switch stage {
        case .waiting:
            frame.original = .init(center: CGPoint(x: size.width / 2, y: size.height / 2), size: LaunchView.mascotSize)
        case .hunt:
            hunt(stageTime, dt, &frame)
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
        frame.flash = max(frame.flash, flash > 0.02 ? flash : 0)
        frame.punch = isCalm || punch < 0.01 ? 0 : punch
        return frame
    }

    /// Podlaha dojíždí za panelem, i když ten změní výšku skokem.
    private func settleFloor(_ dt: Double) -> CGFloat {
        anchoring -= dt
        guard anchoring <= 0, stage != .waiting, stage != .hunt else {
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

    private static let year = Calendar(identifier: .gregorian).component(.year, from: Date())
    private static let pastYear = 1386, futureYear = 2387

    // MARK: - Díra na lovu

    private func hunt(_ t: Double, _ dt: Double, _ frame: inout WelcomeFrame) {
        typealias Beat = HoleHunt.Beat
        let story = HoleHunt(size: size)
        frame.hole = story.hole(at: t)
        frame.original = story.original(at: t)
        frame.pull = story.pull(at: t)
        frame.tunnel = story.tunnel(at: t)
        frame.years = story.years(at: t)
        frame.knight = story.twin(.knight, at: t)
        frame.future = story.twin(.future, at: t)

        cue(.hop1, t > 0.16) { impact(.soft, 0.6) }
        cue(.hop2, t > 0.39) { impact(.soft, 0.8) }
        cue(.open, t > Beat.opens) { impact(.rigid, 0.8) }

        if let hole = frame.hole, t > Beat.opens, t < Beat.gulps {
            // Vcucává vzduch kolem a chlupy z maskota.
            attractor = hole.center
            for _ in 0..<due(38, dt) {
                let angle = Double.random(in: 0 ... 2 * .pi), far = CGFloat.random(in: 190...330)
                emit(
                    .streak, CGPoint(x: hole.center.x + cos(angle) * far, y: hole.center.y + sin(angle) * far),
                    CGVector(dx: -cos(angle) * 420 - sin(angle) * 160, dy: -sin(angle) * 420 + cos(angle) * 160),
                    life: 0.5, size: .random(in: 3...6)
                )
            }
            if t > Beat.sucks, let actor = frame.original {
                for _ in 0..<due(44, dt) {
                    emit(
                        .fur, actor.point(CGPoint(x: .random(in: -0.4...0.4), y: .random(in: -0.4...0.4))),
                        CGVector(dx: .random(in: -120...160), dy: .random(in: -190...190)), life: 0.6, size: .random(in: 8...15)
                    )
                }
                if Int(t * 60) % 5 == 0 { impact(.light, 0.3 + 0.7 * (t - Beat.sucks)) }
            }
        }
        let middle = CGPoint(x: size.width / 2, y: size.height / 2)
        cue(.gulp, t > Beat.gulps) {
            particles.removeAll { $0.kind == .streak }
            impact(.heavy, 1)
            punch = 0.35
        }
        cue(.burp, t > Beat.gulps + 0.2) {
            attractor = nil
            impact(.soft, 1)
            emit(.ring, middle, .zero, life: 0.4, size: 150)
            burst(.fur, at: middle, count: 7, speed: 170...330)
            burst(.star, at: middle, count: 6, speed: 220...420)
        }
        cue(.lunge, t > Beat.lunges + 0.1) { impact(.rigid, 1) }
        cue(.split, t > Beat.splits) {
            flash = 0.85
            punch = 0.6
            impact(.heavy, 1)
            burst(.star, at: middle, count: 14, speed: 260...620)
        }
        if t > Beat.ends { go(to: .arrival) }
    }

    private var owed = 0.0

    /// Kolik kousků má v tomhle snímku přibýt, aby jich bylo `rate` za sekundu.
    private func due(_ rate: Double, _ dt: Double) -> Int {
        owed += rate * dt
        let count = Int(owed)
        owed -= Double(count)
        return count
    }

    // MARK: - Příchod

    /// Kdy v části `arrival` co přijde.
    private enum Entry {
        /// Tunel se zmenší na díru, obruč do ní dosedne a pak stroj oba vydáví.
        static let slam = 0.5, gag = 0.78, knight = 1.2, future = 1.5
        static let meeting = 2.5, coin = 4.0, tug = 5.15
        static let flight = 0.62
    }

    private func arrive(_ t: Double, _ stand: CGFloat, _ frame: inout WelcomeFrame) {
        let gate = frame.machine.center
        frame.hasWorlds = true
        frame.seamGlow = Ease.inOut((t - 0.3) / 0.3)
        cue(.ready, t > 0.22) { ready() }

        // Tunel se scvrkne z celé obrazovky na díru.
        let portal = max(1, frame.machine.size * TimeMachine.portalRadius * machineRoom)
        let shrink = Ease.inOut(t / 0.46)
        let landed = Ease.inOut((t - Entry.slam) / 0.22)
        if landed < 1 {
            let cover = HoleHunt.cover(size)
            let middle = CGPoint(x: size.width / 2, y: size.height / 2)
            frame.tunnel = .init(
                center: CGPoint(x: middle.x + (gate.x - middle.x) * shrink, y: middle.y + (gate.y - middle.y) * shrink),
                radius: cover * pow(portal / cover, shrink), split: 1 - Ease.inOut((t - 0.1) / 0.5)
            )
        }

        // Kolem ní se srazí obě poloviny stroje.
        frame.machine.scale = 1
        frame.machine.portal = landed
        frame.machine.assembly = t < Entry.slam ? max(0, (t - 0.12) / (Entry.slam - 0.12)) : 1 + min(1, (t - Entry.slam) / 0.6)
        cue(.slam, t > Entry.slam) {
            punch = 1
            impact(.heavy, 1)
            emit(.ring, gate, .zero, life: 0.45, size: portal * 4.2)
            for side in [-1.0, 1.0] {
                burst(.star, at: CGPoint(x: gate.x, y: gate.y + side * portal * 1.14), count: 8, speed: 180...520)
            }
        }

        // Stroj škytá a nafukuje se, než je vydáví.
        cue(.gag, t > Entry.gag) { impact(.soft, 1) }
        let queasy = Ease.inOut((t - Entry.gag) / 0.2) * (1 - Ease.inOut((t - Entry.future) / 0.3))
        let heave = [Entry.gag, Entry.knight - 0.2, Entry.future - 0.14].reduce(0) { $0 + Ease.pulse((t - $1) / 0.2) }
        let recoil = [Entry.knight, Entry.future].reduce(CGSize(width: 1, height: 1)) { sum, at in
            let kick = Ease.wobble(t - at, 0.16)
            return CGSize(width: sum.width * kick.width, height: sum.height * kick.height)
        }
        frame.machine.stretch = CGSize(width: (1 - 0.09 * heave) * recoil.width, height: (1 + 0.07 * heave) * recoil.height)
        frame.machine.energy = max(surge, 0.55 * queasy, t < Entry.gag ? exp(-abs(t - Entry.slam) * 7) : 0)
        // Letopočet se zblázní.
        if t > Entry.slam, t < Entry.knight {
            frame.machine.year = 1000 + Int((t * 7919).truncatingRemainder(dividingBy: 1) * 1900)
        } else {
            frame.machine.year = t < Entry.future ? Self.pastYear : t < 2.6 ? Self.futureYear : Self.year
        }

        frame.knight = thrown(.knight, t - Entry.knight, from: gate, stand, &frame)
        frame.future = thrown(.future, t - Entry.future, from: gate, stand, &frame)

        cue(.meeting, t > Entry.meeting) { say(WelcomeLine.meeting) }

        // Mince vypadne ze stroje, odrazí se a oba po ní chňapnou.
        let drop = t - Entry.coin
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
        if t > Entry.tug {
            game = TugOfWar(start: .random(in: 0...50))
            nextTalk = 0.6
            go(to: .tugging)
        }
    }

    /// Vyprsknutí ze stroje na své místo, přistání s poskočením.
    private func thrown(
        _ side: TugOfWar.Side, _ t: Double, from gate: CGPoint, _ stand: CGFloat, _ frame: inout WelcomeFrame
    ) -> WelcomeFrame.Actor? {
        guard t > 0 else { return nil }
        let isKnight = side == .knight
        cue(isKnight ? .knightOut : .futureOut, true) {
            surge = 0.8
            punch = max(punch, 0.55)
            flash = max(flash, 0.35)
            impact(.rigid, 1)
            emit(.ring, gate, .zero, life: 0.35, size: frame.machine.size * 1.5)
            burst(.goo, at: gate, count: 11, speed: 160...560)
            burst(.star, at: gate, count: 6, speed: 240...560)
        }
        var actor = home(side, stand)
        let end = actor.center
        let path = { (share: Double) in
            CGPoint(
                x: gate.x + (end.x - gate.x) * share,
                y: gate.y + (end.y - gate.y) * share * share - sin(share * .pi) * 58
            )
        }
        // Stopa ho před dopadem dožene, jinak by mu trčela z hlavy.
        if t < Entry.flight {
            let head = t / Entry.flight, tail = max(0, (t - 0.18) / Entry.flight)
            frame.trails.append(.init(
                side: side, points: (0...10).map { path(head + (tail - head) * Double($0) / 10) },
                width: actor.size * 0.5, opacity: 1 - Ease.inOut((t - Entry.flight + 0.16) / 0.13)
            ))
        }
        if t < Entry.flight {
            let share = t / Entry.flight
            actor.isFlying = true
            actor.center = path(share)
            // Díra ho vyplivne protaženého, kulatý je až za letu.
            let squeeze = 0.42 * (1 - Ease.outCubic(share * 2.4))
            actor.stretch = CGSize(width: 1 - squeeze, height: 1 + squeeze)
            actor.rotation = side.direction * (720 * (1 - Ease.outCubic(share)) - 14 * Ease.pulse(share))
            actor.size *= 0.24 + 0.76 * Ease.outCubic(share * 1.5)
            actor.pose.feeling = .shocked
        } else {
            let since = t - Entry.flight
            cue(isKnight ? .knightDown : .futureDown, true) {
                impact(.medium, 1)
                punch = max(punch, 0.4)
                puff(CGPoint(x: actor.center.x, y: stand), count: 9)
                burst(.star, at: CGPoint(x: actor.center.x, y: stand - 8), count: 5, speed: 160...340)
            }
            // Rozplácne se, poskočí a znovu dosedne.
            let bounce = Ease.pulse((since - 0.09) / 0.26)
            let flat = Ease.pulse(since / 0.12), again = Ease.wobble(since - 0.35, 0.16)
            actor.center.y -= actor.size * 0.2 * bounce
            actor.rotation = side.direction * -9 * bounce
            actor.stretch = CGSize(
                width: (1 + 0.34 * flat - 0.08 * bounce) * again.width, height: (1 - 0.32 * flat + 0.1 * bounce) * again.height
            )
            actor.pose.feeling = since < 0.75 ? .shocked : .puzzled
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
        frame.hasWorlds = true
        frame.machine.scale = 1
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
            punch = 0.8
            puff(CGPoint(x: landing, y: stand), count: 9)
            burst(.star, at: CGPoint(x: landing, y: stand - 10), count: 9, speed: 200...480)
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

    /// Rozprskne kousky na všechny strany.
    private func burst(_ kind: WelcomeFrame.Particle.Kind, at point: CGPoint, count: Int, speed: ClosedRange<Double>) {
        for index in 0..<count {
            let angle = (Double(index) + .random(in: 0...0.8)) / Double(count) * 2 * .pi
            let pace = Double.random(in: speed)
            emit(
                kind, point, CGVector(dx: cos(angle) * pace, dy: sin(angle) * pace),
                life: kind == .goo ? 0.75 : .random(in: 0.4...0.65), size: kind == .star ? .random(in: 14...28) : .random(in: 9...20)
            )
        }
    }

    /// Díra, která si přitahuje chlupy a vzduch.
    private var attractor: CGPoint?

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
            switch item.kind {
            case .coin: item.velocity.dy += 1500 * dt
            case .goo: item.velocity.dy += 1100 * dt
            case .star:
                item.velocity.dx *= exp(-4.5 * dt)
                item.velocity.dy *= exp(-4.5 * dt)
            case .fur, .streak:
                if let attractor {
                    let way = CGVector(dx: attractor.x - item.position.x, dy: attractor.y - item.position.y)
                    let distance = max(1, hypot(way.dx, way.dy))
                    if distance < 26 { item.age = item.life }
                    item.velocity.dx += way.dx / distance * 2300 * dt
                    item.velocity.dy += way.dy / distance * 2300 * dt
                } else {
                    item.velocity.dy += 500 * dt
                }
            case .dust, .ring: break
            }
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
