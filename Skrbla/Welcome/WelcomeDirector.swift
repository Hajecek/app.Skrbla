//
//  WelcomeDirector.swift
//  Skrbla
//
//  Režie uvítací scény. Drží, v jaké části je příběh, a pro každý snímek spočítá,
//  kde kdo stojí, jak se tváří a co říká. Kreslí to WelcomeScene. Souboj je vedle
//  ve WelcomeDirector+Duel.
//

import SwiftUI
import UIKit

@MainActor
final class WelcomeDirector {
    typealias Side = TugOfWar.Side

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
    var isCalm = false {
        didSet { sparks.isOff = isCalm }
    }
    /// Čeká se na server, díra se vrátí a točí se.
    var isBusy = false {
        didSet {
            guard isBusy != oldValue, isPlaying, celebratedAt == nil else { return }
            if isBusy {
                dialogue.say(WelcomeLine.waiting, holdsLast: true, together: true)
            } else if clock - refusedAt > 0.3 {
                dialogue.hush()
            }
        }
    }
    /// Píše se heslo, oba si zakryjí oči.
    var isCovered = false {
        didSet {
            guard isCovered != oldValue, isPlaying else { return }
            isCovered ? dialogue.say(WelcomeLine.password, holdsLast: true) : dialogue.hush()
        }
    }

    /// Přihlášení může vyjet. Volá se jednou.
    var onReady: (() -> Void)?

    // MARK: - Stav příběhu

    enum Stage: Equatable {
        /// Kryt ještě leží přes obrazovku, stojí tu jen maskot z úvodu.
        case waiting
        /// Díra maskota sežere a protáhne tunelem.
        case hunt
        /// Tunel se scvrkne na díru, ta oba i minci vyprskne a odletí.
        case arrival
        case duel
        /// Po souboji nebo výhře se oba znovu chytí mince.
        case regrip
        case tugging
        case victory(Side)
    }

    enum Cue: Hashable {
        case hop1, hop2, open, gulp, burp, lunge, split, scream
        case ready, pop, gag, knightOut, futureOut, knightDown, futureDown, coinOut, coinDown, belch, leave, gone, meeting
        case grab, crash, pick, spit, back
        /// Okamžik v tahu souboje.
        case turn(Int, Int)
    }

    private(set) var stage = Stage.waiting
    /// Čas od začátku scény a od začátku její části.
    private(set) var clock = 0.0
    private(set) var stageTime = 0.0
    private(set) var lastFrame = WelcomeFrame()
    private var lastDate: Date?

    var dialogue = Dialogue()
    var sparks = Sparks()
    var range = ShotRange()

    private var game = TugOfWar()
    /// Za jak dlouho je přetahování omrzí.
    private var patience = 0.0
    private var spin = 0.0
    /// 1 když je díra zpátky na návštěvě.
    private var visit = 0.0
    var punch = 0.0
    private var flash = 0.0
    private var floor: CGFloat = 0
    private var worldFloor: CGFloat = 0
    /// Po změně velikosti obrazovky se panel chvíli usazuje, podlaha se ho zatím drží natvrdo.
    private var anchoring = 0.0
    /// Kdy se po obloze zase něco prožene.
    private var skyPause = 1.0

    private var refusedAt = -10.0
    private var refusals = 0
    private(set) var celebratedAt: Double?
    private var pokedAt = Sides(knight: -10.0, future: -10.0)
    private var pokes = 0
    private var wins = 0
    private var arrivals = Int.random(in: 0...9)

    /// Odkud mince vyráží, když ji část příběhu přebírá.
    private var coinFrom = WelcomeFrame.Coin()
    /// O kolik byli po přetahování posunutí, když někdo vyhrál.
    private var wonShift: CGFloat = 0

    // Souboj, viz WelcomeDirector+Duel.
    var duel = Duel(first: .knight)
    var duels = 0
    var helps = 0
    var struck = Sides<(at: Double, isHeavy: Bool)>(knight: (-10, false), future: (-10, false))
    var card: (title: String, note: String?, at: Double)?
    /// 1 když oba drží zbraně a nahoře svítí ukazatele sil.
    private var armed = 0.0
    private var ghost = Sides(knight: 1.0, future: 1.0)

    private var done: Set<Cue> = []

    /// Příběh už je za úvodem a dá se do něj mluvit.
    private var isPlaying: Bool { [.tugging, .duel, .regrip].contains(stage) }
    /// Nikdo nečeká na server, nepíše heslo a je dost místa.
    var canFight: Bool { !isCalm && !isBusy && !isCovered && celebratedAt == nil && floor - top > 330 }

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
        dialogue.hush()
        ready()
    }

    private func ready() {
        onReady?()
        onReady = nil
    }

    func go(to next: Stage) {
        stage = next
        stageTime = 0
        done = []
        coinFrom = lastFrame.coin ?? .init(center: CGPoint(x: size.width / 2, y: floor), size: coinSize(floor))
    }

    /// Špatné heslo nebo nepovedené přihlášení.
    func refuse() {
        refusedAt = clock
        guard isPlaying else { return }
        dialogue.say(WelcomeLine.refusals[refusals % WelcomeLine.refusals.count])
        refusals += 1
    }

    /// Přihlášeno.
    func celebrate() {
        celebratedAt = clock
        dialogue.say(WelcomeLine.welcome, holdsLast: true, together: true)
        rain(16)
    }

    /// Přihlášení se hned zase zrušilo, hraje se dál.
    func settle() {
        guard celebratedAt != nil else { return }
        celebratedAt = nil
        dialogue.hush()
    }

    // MARK: - Doteky

    private var dragStart: CGPoint?
    var hasHelped = false

    func drag(to point: CGPoint) {
        let start = dragStart ?? point
        dragStart = start
        guard stage == .tugging, !isCalm, celebratedAt == nil else { return }
        let way = (point.x - start.x) / max(min(size.width, 500) * 0.24, 1)
        game.pull = abs(way) < 0.08 ? 0 : way
        if abs(way) > 0.3 { hasHelped = true }
    }

    func endDrag(at point: CGPoint) {
        let start = dragStart ?? point
        dragStart = nil
        game.pull = 0
        if hypot(point.x - start.x, point.y - start.y) < 12 {
            tap(point)
        } else if stage == .duel, abs(point.x - start.x) > 30 {
            // Švihnutí směrem k soupeři je útok.
            help(point.x > start.x ? .knight : .future)
        }
    }

    private func tap(_ point: CGPoint) {
        guard stage != .waiting, !isCalm, celebratedAt == nil else { return }
        if stage == .hunt {
            // Kdo spěchá, úvod přeskočí.
            flash = 1
            sparks.clear()
            sparks.attractor = nil
            impact(.light, 0.8)
            go(to: .arrival)
            return
        }
        if let hole = lastFrame.hole, hypot(point.x - hole.center.x, point.y - hole.center.y) < hole.radius * 1.3 {
            punch = max(punch, 0.4)
            rain(9)
            impact(.heavy, 0.9)
            if stage != .arrival { dialogue.say(WelcomeLine.feeding, together: true) }
            return
        }
        // V souboji pomáhá ťuknutí na celou polovinu, za běhu se maskot špatně trefuje.
        if stage == .duel { return help(point.x < size.width / 2 ? .knight : .future) }
        for side in [Side.knight, .future] {
            guard let actor = side == .knight ? lastFrame.knight : lastFrame.future,
                  hypot(point.x - actor.center.x, point.y - actor.center.y) < max(actor.size * 0.6, 44) else { continue }
            poke(side)
            guard stage == .tugging else { return }
            hasHelped = true
            game.cheer(side)
            if !isCovered, !isBusy { cheer(side) }
            return
        }
        if isPlaying { salute(point) }
    }

    func poke(_ side: Side) {
        pokedAt[side] = clock
        impact(.soft, 0.9)
    }

    /// Radost z pomoci, pokaždé jiná.
    func cheer(_ side: Side) {
        dialogue.shout(WelcomeLine.pick(WelcomeLine.pokes, side, pokes, .happy))
        pokes += 1
    }

    /// Ťuknutí do oblohy tam vystřelí ohňostroj z mincí.
    private func salute(_ point: CGPoint) {
        guard point.y < floor else { return }
        let start = CGPoint(x: point.x < lastFrame.seam ? -30 : size.width + 30, y: floor - 20)
        range.fire(.heavy, from: start, to: point, arch: 40, flight: 0.45, scale: 0.8)
        impact(.light, 0.7)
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
        let gate = HoleGate(size: size, top: top, floor: stand)
        punch *= exp(-dt * 6.5)
        flash *= exp(-dt * 9)
        if isCalm, stage == .hunt || stage == .arrival { calmDown() }

        var frame = WelcomeFrame()
        frame.time = isCalm ? 0 : clock
        frame.worldFloor = worldFloor
        frame.worldShift = stand - worldFloor
        frame.seam = size.width / 2
        frame.hasWorlds = stage != .waiting && stage != .hunt

        switch stage {
        case .waiting:
            frame.original = .init(center: CGPoint(x: size.width / 2, y: size.height / 2), size: LaunchView.mascotSize)
        case .hunt:
            hunt(stageTime, dt, &frame)
        case .arrival:
            arrive(stageTime, stand, gate, &frame)
        case .duel:
            fight(dt, stand, &frame)
        case .regrip:
            regrip(stageTime, stand, &frame)
        case .tugging:
            tug(dt, stand, &frame)
        case .victory(let winner):
            win(winner, stageTime, stand, gate, &frame)
        }

        welcomeHole(dt, gate, &frame)
        if frame.hasWorlds {
            stirSky(dt, stand)
            for event in range.step(dt, seam: frame.seam) { react(to: event) }
            frame.shots = range.shots.filter(\.isFlying)
        }
        finish(&frame, dt, stand)
        frame.flash = flash > 0.02 ? flash : 0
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

    /// Díra se točí a při čekání na server a po přihlášení se vrátí nad maskoty.
    private func welcomeHole(_ dt: Double, _ gate: HoleGate, _ frame: inout WelcomeFrame) {
        let isWanted = isPlaying && (isBusy || celebratedAt != nil) && !isCalm
        visit += ((isWanted ? 1 : 0) - visit) * (1 - exp(-7 * dt))
        spin += dt * (0.35 + 0.9 * visit)
        if frame.hole == nil, visit > 0.01 { frame.hole = gate.hovering(visit, time: clock) }
        if frame.hasWorlds { frame.hole?.spin = spin }
    }

    // MARK: - Rozestavení

    func mascotSize(_ stand: CGFloat) -> CGFloat {
        max(56, min(size.width * 0.34, (stand - top) * 0.46, 190))
    }

    func home(_ side: Side, _ stand: CGFloat) -> WelcomeFrame.Actor {
        let mascot = mascotSize(stand)
        let reach = min(size.width * 0.285, mascot * 1.35)
        return WelcomeFrame.Actor(
            center: CGPoint(x: size.width / 2 + side.direction * reach, y: stand - mascot * 0.455),
            size: mascot,
            pose: CostumePose(look: CGPoint(x: -side.direction * 0.8, y: 0), time: isCalm ? 0 : clock)
        )
    }

    /// Půl cesty mezi rukama, tam visí mince.
    private func hands(_ frame: WelcomeFrame, _ stand: CGFloat) -> CGPoint {
        let left = (frame.knight ?? home(.knight, stand)).point(KnightMascot.hand)
        let right = (frame.future ?? home(.future, stand)).point(FutureMascot.hand)
        return CGPoint(x: (left.x + right.x) / 2, y: (left.y + right.y) / 2)
    }

    private func coinSize(_ stand: CGFloat) -> CGFloat { mascotSize(stand) * 0.34 }

    /// Mince na cestě z místa, kde ji nechala minulá část příběhu.
    func coin(_ share: Double, to end: CGPoint, size: CGFloat, hop: CGFloat, spin: Double) -> WelcomeFrame.Coin {
        .init(
            center: CGPoint(
                x: coinFrom.center.x + (end.x - coinFrom.center.x) * share,
                y: coinFrom.center.y + (end.y - coinFrom.center.y) * share - hop * Ease.pulse(share)
            ),
            size: coinFrom.size + (size - coinFrom.size) * share, spin: spin
        )
    }

    // MARK: - Díra na lovu

    private func hunt(_ t: Double, _ dt: Double, _ frame: inout WelcomeFrame) {
        typealias Beat = HoleHunt.Beat
        let story = HoleHunt(size: size)
        frame.hole = story.hole(at: t)
        frame.original = story.original(at: t)
        frame.pull = story.pull(at: t)
        frame.tunnel = story.tunnel(at: t)
        frame.years = story.years(at: t)
        frame.debris = story.debris(at: t)
        frame.knight = story.twin(.knight, at: t)
        frame.future = story.twin(.future, at: t)

        cue(.hop1, t > 0.16) { impact(.soft, 0.6) }
        cue(.hop2, t > 0.39) { impact(.soft, 0.8) }
        cue(.open, t > Beat.opens) { impact(.rigid, 0.8) }

        if let hole = frame.hole, t > Beat.opens, t < Beat.gulps {
            // Vcucává vzduch kolem a chlupy z maskota.
            sparks.attractor = hole.center
            for _ in 0..<sparks.due(38, dt) {
                let angle = Double.random(in: 0 ... 2 * .pi), far = CGFloat.random(in: 190...330)
                sparks.emit(
                    .streak, CGPoint(x: hole.center.x + cos(angle) * far, y: hole.center.y + sin(angle) * far),
                    CGVector(dx: -cos(angle) * 420 - sin(angle) * 160, dy: -sin(angle) * 420 + cos(angle) * 160),
                    life: 0.5, size: .random(in: 3...6)
                )
            }
            if t > Beat.sucks, let actor = frame.original {
                for _ in 0..<sparks.due(44, dt) {
                    sparks.emit(
                        .fur, actor.point(CGPoint(x: .random(in: -0.4...0.4), y: .random(in: -0.4...0.4))),
                        CGVector(dx: .random(in: -120...160), dy: .random(in: -190...190)), life: 0.6, size: .random(in: 8...15)
                    )
                }
                if Int(t * 60) % 5 == 0 { impact(.light, 0.3 + 0.7 * (t - Beat.sucks)) }
            }
        }
        let middle = CGPoint(x: size.width / 2, y: size.height / 2)
        cue(.gulp, t > Beat.gulps) {
            sparks.clear(.streak)
            impact(.heavy, 1)
            punch = 0.35
        }
        cue(.burp, t > Beat.gulps + 0.2) {
            sparks.attractor = nil
            impact(.soft, 1)
            sparks.emit(.ring, middle, life: 0.4, size: 150)
            sparks.burst(.fur, at: middle, count: 7, speed: 170...330)
            sparks.burst(.star, at: middle, count: 6, speed: 220...420)
        }
        cue(.lunge, t > Beat.lunges + 0.1) { impact(.rigid, 1) }
        // Let tunelem drnčí v prstech.
        if t > Beat.tunnel, Int(t * 60) % 9 == 0 { impact(.soft, 0.35 + 0.2 * sin(t * 5)) }
        cue(.split, t > Beat.splits) {
            flash = 0.85
            punch = 0.6
            impact(.heavy, 1)
            sparks.burst(.star, at: middle, count: 14, speed: 260...620)
        }
        cue(.scream, t > Beat.splits + 0.25) { dialogue.say(WelcomeLine.falling, together: true) }
        cue(.leave, t > Beat.leaves) { dialogue.hush() }
        if t > Beat.ends { go(to: .arrival) }
    }

    // MARK: - Příchod

    /// Kdy v části `arrival` co přijde.
    private enum Entry {
        /// Tunel se zmenší na díru, ta oba i minci vydáví, krkne a odletí.
        static let pop = 0.46, gag = 0.66, knight = 1.05, future = 1.4, coin = 1.9
        static let belch = 2.3, leave = 2.55, gone = 3.65
        static let meeting = 2.15, duel = 4.9
        static let flight = 0.62
    }

    private func arrive(_ t: Double, _ stand: CGFloat, _ gate: HoleGate, _ frame: inout WelcomeFrame) {
        let mouth = gate.center
        frame.seamGlow = Ease.inOut((t - 0.3) / 0.3)
        cue(.ready, t > 0.22) { ready() }

        // Tunel se scvrkne z celé obrazovky na díru.
        if t < Entry.pop {
            let shrink = Ease.inOut(t / Entry.pop)
            let cover = HoleHunt.cover(size)
            let middle = CGPoint(x: size.width / 2, y: size.height / 2)
            frame.tunnel = .init(
                center: CGPoint(x: middle.x + (mouth.x - middle.x) * shrink, y: middle.y + (mouth.y - middle.y) * shrink),
                radius: cover * pow(gate.radius / cover, shrink), split: 1 - Ease.inOut((t - 0.1) / 0.35)
            )
        }
        cue(.pop, t > Entry.pop) {
            punch = 0.8
            impact(.heavy, 1)
            sparks.emit(.ring, mouth, life: 0.45, size: gate.radius * 3.6)
            sparks.burst(.star, at: mouth, count: 12, speed: 240...620)
        }

        frame.hole = spitting(t, gate)
        cue(.gag, t > Entry.gag) { impact(.soft, 1) }
        frame.knight = thrown(.knight, t - Entry.knight, stand, gate, &frame)
        frame.future = thrown(.future, t - Entry.future, stand, gate, &frame)
        cue(.meeting, t > Entry.meeting) {
            dialogue.say(WelcomeLine.meetings[arrivals % WelcomeLine.meetings.count], pace: 0.62)
            arrivals += 1
        }

        // Mince vypadne poslední, odrazí se a zůstane ležet mezi nimi.
        let drop = t - Entry.coin
        if drop > 0 {
            cue(.coinOut, true) { spit(from: gate, isBig: false) }
            let radius = coinSize(stand) / 2
            let ground = stand - radius
            let fall = min(1, drop / 0.42)
            var y = mouth.y + (ground - mouth.y) * fall * fall
            if drop > 0.42 {
                cue(.coinDown, true) {
                    impact(.light, 0.8)
                    sparks.puff(CGPoint(x: mouth.x, y: stand), count: 3)
                }
                y = ground - 74 * Ease.pulse((drop - 0.42) / 0.42) - 24 * Ease.pulse((drop - 0.84) / 0.26)
            }
            frame.coin = .init(center: CGPoint(x: size.width / 2, y: y), size: radius * 2, spin: 1080 * Ease.outCubic(drop / 2.2))
        }
        cue(.belch, t > Entry.belch) {
            impact(.soft, 1)
            sparks.emit(.ring, mouth, life: 0.35, size: gate.radius * 2)
            sparks.burst(.goo, at: mouth, count: 4, speed: 120...300)
        }
        if t > Entry.leave + 0.25, t < Entry.gone, let hole = frame.hole, Int(t * 60) % 2 == 0 {
            sparks.emit(.star, hole.center, CGVector(dx: .random(in: -50...50), dy: .random(in: -20...80)), life: 0.45, size: .random(in: 7...14))
        }
        cue(.leave, t > Entry.leave + 0.2) { impact(.rigid, 0.7) }
        cue(.gone, t > Entry.gone) {
            impact(.light, 0.6)
            sparks.emit(.star, gate.vanishing, life: 0.5, size: 34, spin: 300)
            sparks.emit(.ring, gate.vanishing, life: 0.3, size: 34)
        }
        if t > Entry.duel { canFight ? startDuel(WelcomeLine.challenges) : go(to: .regrip) }
    }

    /// Díra při vyprskávání: škytá, nafukuje se a po každém kousku cukne.
    private func spitting(_ t: Double, _ gate: HoleGate) -> WelcomeFrame.Hole? {
        guard t > Entry.pop - 0.08, t < Entry.gone else { return nil }
        if t > Entry.leave { return gate.leaving((t - Entry.leave) / (Entry.gone - Entry.leave)) }
        let spits = [Entry.knight, Entry.future, Entry.coin]
        let heave = ([Entry.gag] + spits.map { $0 - 0.18 }).reduce(0) { $0 + Ease.pulse((t - $1) / 0.22) }
        var stretch = Ease.wobble(t - Entry.pop, 0.24)
        for at in spits {
            let kick = Ease.wobble(t - at, 0.2)
            stretch = CGSize(width: stretch.width * kick.width, height: stretch.height * kick.height)
        }
        let belch = Ease.pulse((t - Entry.belch) / 0.22)
        return .init(
            center: gate.center, radius: gate.radius * (1 + 0.16 * heave + 0.08 * belch),
            stretch: CGSize(width: stretch.width * (1 - 0.1 * heave), height: stretch.height * (1 + 0.08 * heave)),
            wobble: 0.6 + 0.9 * heave + 0.7 * belch, hunger: 0.35 + 0.65 * Ease.inOut((t - Entry.gag) / 0.2) * (1 - Ease.inOut((t - Entry.belch) / 0.2))
        )
    }

    private func spit(from gate: HoleGate, isBig: Bool) {
        punch = max(punch, isBig ? 0.55 : 0.3)
        if isBig { flash = max(flash, 0.35) }
        impact(.rigid, isBig ? 1 : 0.7)
        sparks.emit(.ring, gate.center, life: 0.35, size: gate.radius * (isBig ? 3.4 : 2.2))
        sparks.burst(.goo, at: gate.center, count: isBig ? 11 : 5, speed: 160...560)
        sparks.burst(.star, at: gate.center, count: isBig ? 6 : 3, speed: 240...560)
    }

    /// Vyprsknutí z díry na své místo, přistání s poskočením.
    private func thrown(
        _ side: Side, _ t: Double, _ stand: CGFloat, _ gate: HoleGate, _ frame: inout WelcomeFrame
    ) -> WelcomeFrame.Actor? {
        guard t > 0 else { return nil }
        cue(side == .knight ? .knightOut : .futureOut, true) { spit(from: gate, isBig: true) }
        var actor = home(side, stand)
        let start = gate.center, end = actor.center
        let path = { (share: Double) in
            CGPoint(
                x: start.x + (end.x - start.x) * share,
                y: start.y + (end.y - start.y) * share * share - sin(share * .pi) * 58
            )
        }
        if t < Entry.flight {
            // Stopa ho před dopadem dožene, jinak by mu trčela z hlavy.
            let head = t / Entry.flight, tail = max(0, (t - 0.18) / Entry.flight)
            frame.trails.append(.init(
                side: side, points: (0...10).map { path(head + (tail - head) * Double($0) / 10) },
                width: actor.size * 0.5, opacity: 1 - Ease.inOut((t - Entry.flight + 0.16) / 0.13)
            ))
            actor.isFlying = true
            actor.center = path(head)
            // Díra ho vyplivne protaženého, kulatý je až za letu.
            let squeeze = 0.42 * (1 - Ease.outCubic(head * 2.4))
            actor.stretch = CGSize(width: 1 - squeeze, height: 1 + squeeze)
            actor.rotation = side.direction * (720 * (1 - Ease.outCubic(head)) - 14 * Ease.pulse(head))
            actor.size *= 0.24 + 0.76 * Ease.outCubic(head * 1.5)
            actor.pose.feeling = .shocked
        } else {
            let since = t - Entry.flight
            cue(side == .knight ? .knightDown : .futureDown, true) {
                impact(.medium, 1)
                punch = max(punch, 0.4)
                sparks.puff(CGPoint(x: actor.center.x, y: stand), count: 9)
                sparks.burst(.star, at: CGPoint(x: actor.center.x, y: stand - 8), count: 5, speed: 160...340)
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

    /// Schovají zbraně, mince spadne mezi ně a oba po ní chňapnou.
    private func regrip(_ t: Double, _ stand: CGFloat, _ frame: inout WelcomeFrame) {
        let lean = Ease.inOut(t / 0.45)
        for side in [Side.knight, .future] {
            var actor = home(side, stand)
            actor.rotation = side.direction * 11.4 * lean
            actor.pose.feeling = t > 0.42 ? .straining : .calm
            frame[side] = actor
        }
        frame.coin = coin(Ease.inOut(t / 0.45), to: hands(frame, stand), size: coinSize(stand), hop: 30, spin: 540 * (1 - lean))
        if t > 0.42 {
            cue(.grab, true) { impact(.medium, 0.8) }
            frame.tension = Ease.outCubic((t - 0.42) / 0.2)
        }
        if t > 0.62 {
            game = TugOfWar(start: .random(in: 0...50))
            patience = 13
            go(to: .tugging)
        }
    }

    private func tug(_ dt: Double, _ stand: CGFloat, _ frame: inout WelcomeFrame) {
        let isPaused = isBusy || celebratedAt != nil
        let shift = CGFloat(game.position) * min(size.width * 0.12, 90) * mascotSize(stand) / 140
        if !isCalm {
            if isPaused { game.pull = 0 }
            if let winner = game.step(dt), !isPaused {
                declare(winner, shift: winner.direction * abs(shift))
                win(winner, 0, stand, HoleGate(size: size, top: top, floor: stand), &frame)
                return
            }
            tickWhilePulling(dt)
            // Když do toho nikdo netahá, přetahování je omrzí a chytí se zbraní.
            if dragStart == nil { patience -= dt }
            if patience < 0, canFight, abs(game.position) < 0.6 { startDuel(WelcomeLine.enough) }
        }
        chat()

        let heave = isCalm ? 0.5 : pow(max(0, sin(clock * 5.2)), 3)
        for side in [Side.knight, .future] {
            var body = home(side, stand)
            // Kdo prohrává, víc se zapře.
            let losing = max(0, -game.position * side.direction)
            let effort = isPaused ? 0.2 : 0.6 + 0.4 * losing
            body.center.x += shift
            body.rotation = side.direction * (6 + 9 * effort + 3 * heave)
            body.stretch = CGSize(width: 1 + 0.03 * heave, height: 1 - 0.03 * heave)
            if !isCalm, !isPaused { body.center.x += sin(clock * 47 + side.direction) * 0.9 * effort }
            body.pose.feeling = isPaused ? .calm : .straining
            if isPaused { body.pose.look = CGPoint(x: -side.direction * 0.4, y: -1) }
            frame[side] = body
        }
        if abs(game.velocity) > 0.9, Int(clock * 60) % 7 == 0, let loser = frame[game.velocity > 0 ? .knight : .future] {
            sparks.puff(CGPoint(x: loser.center.x, y: stand), count: 1)
        }

        let hold = hands(frame, stand)
        frame.seam = hold.x
        frame.tension = min(1, 0.72 + 0.28 * abs(game.position) + 0.1 * heave)
        frame.coin = .init(center: hold, size: coinSize(stand), spin: 0)
    }

    /// Mezi hádkami je chvíle klid.
    private func chat() {
        guard dialogue.isIdle, !isBusy, !isCovered, celebratedAt == nil else { return }
        chats += 1
        // Dokud do hry nikdo nezasáhl, občas si o pomoc řeknou.
        if !hasHelped, !isCalm, chats % 3 == 1 { return dialogue.say(WelcomeLine.hint) }
        if talks.isEmpty { talks = WelcomeLine.talks.shuffled() }
        dialogue.say(talks.removeLast())
    }

    private var talks: [[WelcomeLine]] = []
    private var chats = 0

    // MARK: - Výhra

    /// Někdo vyhrál. `shift` je, kam se s mincí zrovna dostali.
    func declare(_ winner: Side, shift: CGFloat = 0) {
        impact(.heavy, 1)
        dialogue.hush()
        range.ceaseFire()
        wonShift = shift
        go(to: .victory(winner))
    }

    private func win(_ winner: Side, _ t: Double, _ stand: CGFloat, _ gate: HoleGate, _ frame: inout WelcomeFrame) {
        typealias Fetch = HoleGate.Fetch
        let back = Ease.inOut((t - Fetch.carries) / 0.55)
        cue(.back, t > Fetch.carries) { impact(.medium, 0.7) }

        // Vítěz sebou kecne a pak poskakuje.
        var champion = home(winner, stand)
        let hop = t < 2.9 ? abs(sin(max(0, t - 0.5) * 6)) * Double(champion.size) * 0.16 : 0
        // Jeho svět je teď skoro celá obrazovka, může si stoupnout víc doprostřed.
        let stride = Ease.inOut((t - 0.3) / 0.5) * (1 - back)
        champion.center.x += (wonShift * (1 - stride) - winner.direction * champion.size * 0.2 * stride) * (1 - back)
        champion.center.y -= hop
        champion.rotation = winner.direction * 24 * Ease.pulse(t / 0.7)
        champion.pose.feeling = .happy
        champion.pose.look = CGPoint(x: -winner.direction * 0.4, y: -0.6)

        // Poražený přeletí do doby toho druhého a zůstane ležet, než si pro něj přijede díra.
        let loser = winner.other
        let landing = size.width / 2 - winner.direction * champion.size * 0.68
        let place = home(loser, stand)
        let height = stand - champion.size * 1.3
        let start = CGPoint(x: landing, y: height), end = CGPoint(x: place.center.x, y: height)
        frame.hole = gate.fetching(at: t, from: start, to: end, radius: champion.size * 0.44)
        frame[winner] = champion
        frame[loser] = beaten(winner, t, landing, start, end, stand)

        cue(.crash, t > 0.6) {
            impact(.heavy, 1)
            punch = 0.8
            sparks.puff(CGPoint(x: landing, y: stand), count: 9)
            sparks.burst(.star, at: CGPoint(x: landing, y: stand - 10), count: 9, speed: 200...480)
            sparks.rain(10, from: CGPoint(x: size.width / 2, y: top - 30))
            let lines = WelcomeLine.victories[winner]
            dialogue.say(lines[wins % lines.count], pace: 0.5)
            wins += 1
        }
        cue(.pick, t > Fetch.carries) { impact(.soft, 1) }
        cue(.spit, t > Fetch.spits) {
            impact(.rigid, 0.9)
            sparks.emit(.ring, end, life: 0.3, size: champion.size)
            sparks.burst(.goo, at: end, count: 6, speed: 140...380)
        }

        // Hranice přejede na kraj a zase zpátky.
        let center = size.width / 2
        let edge = center - winner.direction * size.width * 0.44
        let swept = Ease.outCubic(t / 0.7) * (1 - back)
        frame.seam = (center + wonShift) * (1 - swept) + edge * swept

        // Mince se točí vítězi nad rukou.
        let trophy = CGPoint(
            x: champion.center.x - winner.direction * champion.size * 0.56, y: champion.center.y - champion.size * 0.3
        )
        frame.coin = coin(Ease.outBack(t / 0.6), to: trophy, size: coinSize(stand), hop: 0, spin: t * 420)
        if t > Fetch.gone { go(to: .regrip) }
    }

    /// Poražený od pádu přes díru až zpátky domů.
    private func beaten(
        _ winner: Side, _ t: Double, _ landing: CGFloat, _ start: CGPoint, _ end: CGPoint, _ stand: CGFloat
    ) -> WelcomeFrame.Actor? {
        typealias Fetch = HoleGate.Fetch
        var actor = home(winner.other, stand)
        let place = actor.center
        let lying = winner.direction * (360 + 74)
        actor.isFlying = true
        if t < Fetch.carries {
            let flight = min(1, t / 0.6)
            actor.center.x += wonShift + (landing - place.x - wonShift) * flight
            // Vleže je střed těla níž.
            actor.center.y += actor.size * 0.05 * flight - sin(flight * .pi) * actor.size * 0.7
            actor.rotation = lying * flight
            actor.pose.feeling = t < 0.5 || t > Fetch.sucks ? .shocked : .beaten
            actor.pose.look = .zero
            let slurp = Ease.inCubic((t - Fetch.sucks) / (Fetch.carries - Fetch.sucks))
            actor.center.x += (start.x - actor.center.x) * slurp
            actor.center.y += (start.y - actor.center.y) * slurp
            actor.rotation += 260 * slurp
            actor.size *= 1 - 0.88 * slurp
            return actor
        }
        guard t > Fetch.spits else { return nil }
        let fall = min(1, (t - Fetch.spits) / (Fetch.lands - Fetch.spits))
        if fall < 1 {
            actor.center.y = end.y + (place.y - end.y) * fall * fall
            actor.size *= 0.3 + 0.7 * Ease.outCubic(fall * 1.6)
            actor.stretch = CGSize(width: 1 - 0.2 * (1 - fall), height: 1 + 0.2 * (1 - fall))
            actor.pose.feeling = .shocked
        } else {
            actor.isFlying = false
            actor.stretch = Ease.wobble(t - Fetch.lands, 0.24)
            actor.pose.feeling = .puzzled
        }
        return actor
    }

    // MARK: - Co létá po obloze

    /// Čas od času se nad hlavami přeženou šípy, lasery, katapult nebo raketa.
    private func stirSky(_ dt: Double, _ stand: CGFloat) {
        guard !isCalm, stage != .arrival || stageTime > Entry.gone else { return }
        skyPause -= dt
        guard skyPause < 0 else { return }
        skyPause = .random(in: 1.3...2.9) + (stage == .duel ? 1.4 : 0)
        let isFromLeft = Bool.random(), room = stand - top
        let ends = [-60, size.width + 60]
        let y = { self.top + room * .random(in: 0.16...0.46) }
        let from = CGPoint(x: ends[isFromLeft ? 0 : 1], y: y()), to = CGPoint(x: ends[isFromLeft ? 1 : 0], y: y())
        if Int.random(in: 0..<10) < 3 {
            range.fire(.heavy, from: from, to: to, arch: room * 0.16, flight: 2.1, isFar: true, scale: 0.62)
        } else {
            // Salva letí pohromadě, každá střela o kousek jinak.
            for index in 0..<Int.random(in: 3...6) {
                let drift = CGFloat.random(in: -26...26)
                range.fire(
                    .light, from: CGPoint(x: from.x, y: from.y + drift), to: CGPoint(x: to.x, y: to.y + drift),
                    arch: room * .random(in: 0.08...0.14), flight: .random(in: 1.35...1.5), delay: Double(index) * 0.09, isFar: true, scale: 0.6
                )
            }
        }
    }

    private func react(to event: ShotRange.Event) {
        switch event {
        case .launched(let shot):
            if !shot.isFar { impact(shot.kind == .heavy ? .medium : .light, 0.6) }
        case .crossed(let shot):
            // Na hranici se s jiskrou změní ve věc z druhé doby.
            sparks.emit(.ring, shot.position, life: 0.28, size: 40 * shot.scale)
            sparks.burst(.star, at: shot.position, count: shot.isFar ? 2 : 4, speed: 60...220)
        case .landed(let shot):
            guard !shot.isFar else { return }
            if shot.target == nil {
                explode(at: shot.position, size: 74)
                sparks.rain(7, from: shot.position)
            } else {
                land(shot)
            }
        }
    }

    func explode(at point: CGPoint, size: CGFloat) {
        impact(.heavy, 1)
        punch = max(punch, size > 100 ? 1 : 0.5)
        sparks.emit(.boom, point, life: 0.42, size: size, spin: point.x < lastFrame.seam ? 0 : 1)
        sparks.emit(.ring, point, life: 0.4, size: size * 1.5)
        sparks.burst(.star, at: point, count: 8, speed: 200...520)
    }

    // MARK: - Dokončení snímku

    private func finish(_ frame: inout WelcomeFrame, _ dt: Double, _ stand: CGFloat) {
        let speaking = dialogue.step(dt, isCalm: isCalm)
        armed += ((stage == .duel ? 1 : 0) - armed) * (1 - exp(-13 * dt))
        for side in [Side.knight, .future] {
            guard var actor = frame[side] else { continue }

            // Kdo mluví, tváří se podle toho, co říká. V letu, v boji a po výhře ne.
            if stage == .tugging || (stage == .arrival && !actor.isFlying) {
                if let line = speaking.first(where: { $0.line.side == side })?.line { actor.pose.feeling = line.feeling }
            }
            if stage == .tugging || stage == .regrip { actor.pose.isCovered = isCovered }
            actor.pose.armed = armed < 0.02 ? 0 : armed
            let blink = (clock + (side == .knight ? 0 : 1.7)).truncatingRemainder(dividingBy: 3.6)
            actor.pose.isBlinking = !isCalm && stage != .hunt && stage != .arrival && blink < 0.11

            if !isCalm {
                // Ťuknutí ho zmáčkne.
                let poke = Ease.wobble(clock - pokedAt[side], 0.14)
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
            frame[side] = actor
        }
        if let celebratedAt {
            // Nikdo se už nepřetahuje, mince vyletí nahoru.
            let joy = clock - celebratedAt
            frame.tension = nil
            frame.coin?.center.y -= Ease.outCubic(joy / 0.6) * mascotSize(stand) * 1.1
            frame.coin?.spin = joy * 700
        }

        frame.bubbles = speaking.compactMap { bubble in
            guard let actor = frame[bubble.line.side] else { return nil }
            var bubble = bubble
            if stage == .hunt {
                // V tunelu žádná podlaha není, bublina letí s ním.
                bubble.head = CGPoint(x: actor.center.x, y: actor.center.y - actor.size * 0.62)
                bubble.lift = 0
                // Oba mizí do dálky a zmenšují se, text by přes ně přerostl.
                bubble.opacity *= 1 - Ease.inOut((stageTime - HoleHunt.Beat.leaves) / 0.16)
                return bubble
            }
            // V nízké scéně je místo jen na jednu.
            if bubble.lift > 0, stand - top < 440 { return nil }
            // Drží se nad místem, kde maskot stojí, ať text neskáče s ním.
            bubble.head = CGPoint(x: home(bubble.line.side, stand).center.x, y: stand - mascotSize(stand) * 1.14)
            if case .victory(let winner) = stage {
                bubble.head.x = actor.center.x
                // Než si pro poraženého přijede díra, domluví.
                if bubble.line.side != winner { bubble.opacity *= 1 - Ease.inOut((stageTime - HoleGate.Fetch.comes) / 0.25) }
            }
            return bubble
        }

        for side in [Side.knight, .future] {
            ghost[side] += (duel.health[side] - ghost[side]) * (1 - exp(-3.2 * dt))
        }
        if armed > 0.02 { frame.bars = .init(health: duel.health, ghost: ghost, shown: armed, center: CGPoint(x: size.width / 2, y: top + 28)) }
        if let card, clock - card.at < WelcomeFrame.Card.life {
            frame.card = .init(
                title: card.title, note: card.note, age: clock - card.at, center: CGPoint(x: size.width / 2, y: top + (stand - top) * 0.34)
            )
        }
        sparks.step(dt, ground: stand)
        frame.particles = sparks.items
    }

    // MARK: - Drobnosti

    /// Mince z díry, a když tu není, z oblohy.
    private func rain(_ count: Int) {
        sparks.rain(count, from: lastFrame.hole?.center ?? CGPoint(x: size.width / 2, y: top))
    }

    /// Udělá něco jednou za část příběhu.
    func cue(_ cue: Cue, _ isDue: Bool, _ action: () -> Void) {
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

    func impact(_ style: UIImpactFeedbackGenerator.FeedbackStyle, _ intensity: Double) {
        let generator = generators[style] ?? UIImpactFeedbackGenerator(style: style)
        generators[style] = generator
        generator.impactOccurred(intensity: max(0, min(1, intensity)))
        generator.prepare()
    }
}

extension WelcomeFrame {
    subscript(side: Side) -> Actor? {
        get { side == .knight ? knight : future }
        set { if side == .knight { knight = newValue } else { future = newValue } }
    }
}
