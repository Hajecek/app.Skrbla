//
//  WelcomeDirector+Duel.swift
//  Skrbla
//
//  Režie souboje: salvy šípů a laserů, katapult proti raketě a zkřížené čepele.
//  Kdo je na řadě a kolik má sil, drží Duel.
//

import SwiftUI

extension WelcomeDirector {
    static let pastYear = 1386, futureYear = 2387

    func startDuel(_ talks: [[WelcomeLine]]) {
        duel = Duel(first: duels.isMultiple(of: 2) ? .knight : .future)
        struck = Sides(knight: (-10, false), future: (-10, false))
        card = ("SOUBOJ!", hasHelped ? nil : "Ťukej za svého!", clock)
        dialogue.say(talks[duels % talks.count], pace: 0.45)
        duels += 1
        punch = max(punch, 0.6)
        impact(.heavy, 1)
        go(to: .duel)
    }

    /// Pomoc prstem: maskot okamžitě vystřelí a trefí se.
    func help(_ side: Side) {
        guard duel.time > 0.5, !duel.isOver, let shooter = lastFrame[side], let target = lastFrame[side.other] else { return }
        hasHelped = true
        poke(side)
        let hand = shooter.point(side == .knight ? KnightMascot.hand : FutureMascot.hand)
        range.fire(
            .light, from: CGPoint(x: hand.x - side.direction * 20, y: hand.y - 10),
            to: CGPoint(x: target.center.x, y: target.center.y - target.size * .random(in: -0.1...0.25)),
            arch: .random(in: 14...46), flight: 0.36, target: side.other, damage: Duel.Damage.help
        )
        helps += 1
        if helps % 3 == 1 { cheer(side) }
    }

    func fight(_ dt: Double, _ stand: CGFloat, _ frame: inout WelcomeFrame) {
        duel.step(dt)
        var cast = Sides(knight: stance(.knight, stand), future: stance(.future, stand))
        if let turn = duel.turn {
            switch turn.move {
            case .volley(let side): volley(side, turn, stand, &cast)
            case .strike(let side): strike(side, turn, stand, &cast)
            case .clash: clash(turn, stand, &cast)
            }
        }
        for side in [Side.knight, .future] {
            flinch(side, stand, &cast[side])
            frame[side] = cast[side]
        }
        // Mince čeká nahoře mezi ukazateli sil, kdo vyhraje, tomu spadne.
        frame.coin = coin(Ease.inOut(duel.time / 0.5), to: CGPoint(x: size.width / 2, y: top + 28), size: 44, hop: 0, spin: duel.time * 160)

        if !canFight {
            range.ceaseFire()
            go(to: .regrip)
        } else if duel.isOver {
            card = ("REMÍZA!", nil, clock)
            dialogue.say(WelcomeLine.draws[duels % WelcomeLine.draws.count], pace: 0.6)
            go(to: .regrip)
        }
    }

    /// Bojový postoj: pohupuje se a míří zbraní na soupeře.
    private func stance(_ side: Side, _ stand: CGFloat) -> WelcomeFrame.Actor {
        var actor = home(side, stand)
        let phase = clock * 7.5 + (side == .knight ? 0 : 1.4)
        let hop = max(0, sin(phase))
        actor.center.y -= actor.size * 0.035 * hop
        actor.stretch = CGSize(width: 1 - 0.022 * sin(phase), height: 1 + 0.022 * sin(phase))
        actor.pose.feeling = .fierce
        // Při tasení zbraň opíše oblouk.
        let drawn = Ease.outBack((duel.time - 0.12) / 0.4)
        actor.pose.blade = -70 + 96 * drawn + 5 * sin(clock * 3.1)
        return actor
    }

    // MARK: - Tahy

    /// Čtyři střely druhý vykryje, na pátou už štít nedrží.
    private func volley(_ side: Side, _ turn: Duel.Turn, _ stand: CGFloat, _ cast: inout Sides<WelcomeFrame.Actor>) {
        let t = turn.time, rival = side.other
        let isKnight = side == .knight
        let flight = isKnight ? 0.78 : 0.62
        cue(.turn(turn.index, 0), true) { dialogue.shout(WelcomeLine.pick(WelcomeLine.volleys, side, duels + turn.index)) }
        cue(.turn(turn.index, 1), t > 0.3) {
            let target = home(rival, stand), shooter = home(side, stand)
            // Šípy letí od lučištníků z hradu, lasery rovnou z čepele.
            let start = isKnight
                ? CGPoint(x: -40, y: stand - (stand - top) * 0.42)
                : CGPoint(x: shooter.center.x - side.direction * shooter.size * 0.75, y: shooter.center.y - shooter.size * 0.1)
            for index in 0..<5 {
                let isSneaky = index == 4
                let height = isSneaky ? -0.4 : [-0.28, 0.06, -0.12, 0.2][index]
                range.fire(
                    .light, from: CGPoint(x: start.x, y: start.y + (isKnight ? CGFloat(index % 3) * 26 - 26 : 0)),
                    to: CGPoint(
                        x: target.center.x - rival.direction * target.size * (isSneaky ? 0.05 : 0.62),
                        y: target.center.y + target.size * height
                    ),
                    arch: isKnight ? (isSneaky ? 150 : 96) : (isSneaky ? 60 : 8), flight: flight,
                    delay: isSneaky ? 1.85 - flight - 0.3 : Double(index) * 0.12,
                    target: rival, damage: isSneaky ? Duel.Damage.sneaky : 0, isBlocked: !isSneaky
                )
            }
        }
        // Velitel máchne zbraní a drží ji napřaženou.
        let command = Ease.inOut((t - 0.12) / 0.16) * (1 - Ease.inOut((t - 1.1) / 0.3))
        let windup = Ease.pulse(t / 0.24)
        cast[side].pose.blade += 56 * command - 46 * windup
        cast[side].rotation = -side.direction * 7 * command
        if !isKnight, t > 0.3, t < 0.9 { cast[side].center.x += side.direction * 5 * Ease.pulse(((t - 0.3) / 0.12).truncatingRemainder(dividingBy: 1)) }

        // Soupeř se schová za štít, a jakmile vykoukne, dostane ji.
        let cover = Ease.inOut((t - 0.5) / 0.14) * (1 - Ease.inOut((t - 1.45) / 0.14))
        cue(.turn(turn.index, 2), t > 0.62) { dialogue.shout(WelcomeLine.pick(WelcomeLine.guards, rival, duels + turn.index)) }
        cast[rival].pose.guarding = cover
        cast[rival].center.x += rival.direction * cast[rival].size * 0.06 * cover
        cast[rival].stretch.height *= 1 - 0.07 * cover
        cast[rival].pose.blade -= 60 * cover
        // Směje se jen do chvíle, než ji dostane.
        if t > 0.5, t < 1.85 { cast[rival].pose.feeling = t < 1.5 ? .straining : .happy }
    }

    /// Katapult nebo raketa se přenese přes celou scénu a trefí se.
    private func strike(_ side: Side, _ turn: Duel.Turn, _ stand: CGFloat, _ cast: inout Sides<WelcomeFrame.Actor>) {
        let t = turn.time, rival = side.other
        cue(.turn(turn.index, 0), true) { dialogue.shout(WelcomeLine.pick(WelcomeLine.strikes, side, duels)) }
        cue(.turn(turn.index, 1), t > 0.32) {
            let target = home(rival, stand)
            range.fire(
                .heavy, from: CGPoint(x: side == .knight ? -70 : size.width + 70, y: stand - (stand - top) * 0.2),
                to: CGPoint(x: target.center.x, y: target.center.y - target.size * 0.3), arch: (stand - top) * 0.44, flight: 1.15,
                target: rival, damage: Duel.Damage.strike, scale: 1.25
            )
        }
        let command = Ease.inOut((t - 0.1) / 0.18) * (1 - Ease.inOut((t - 1.2) / 0.3))
        cast[side].pose.blade += 44 * command - 60 * Ease.pulse(t / 0.24)
        // Soupeř kouká, co to na něj letí.
        let dread = Ease.inOut((t - 0.6) / 0.2) * (t < 1.47 ? 1 : 0)
        cast[rival].pose.look = CGPoint(x: -rival.direction * 0.8, y: -dread)
        cast[rival].stretch.height *= 1 - 0.1 * dread
        cast[rival].stretch.width *= 1 + 0.06 * dread
        if dread > 0.5 { cast[rival].pose.feeling = .shocked }
        if t > 1.6 { cast[side].pose.feeling = .happy }
    }

    private static let clangs = [0.40, 0.82, 1.24]
    private static let breakup = 1.95, landing = 2.42

    /// Tři údery do křížem, přetlačování a výbuch, který je rozhodí.
    private func clash(_ turn: Duel.Turn, _ stand: CGFloat, _ cast: inout Sides<WelcomeFrame.Actor>) {
        let t = turn.time
        cue(.turn(turn.index, 0), true) { dialogue.say(WelcomeLine.clashes[(duels + turn.index) % WelcomeLine.clashes.count], pace: 0.4) }
        let middle = size.width / 2
        let spot = CGPoint(x: middle, y: stand - mascotSize(stand) * 0.72)
        for (index, at) in Self.clangs.enumerated() {
            cue(.turn(turn.index, 1 + index), t > at) {
                impact(.rigid, 1)
                punch = max(punch, 0.5)
                sparks.burst(.star, at: spot, count: 7, speed: 220...560)
                sparks.emit(.ring, spot, life: 0.25, size: 60)
                sparks.emit(.slash, spot, life: 0.2, size: 74, spin: index.isMultiple(of: 2) ? -38 : 32)
            }
        }
        if t > Self.clangs[2], t < Self.breakup, Int(t * 60) % 4 == 0 {
            sparks.emit(.star, spot, CGVector(dx: .random(in: -260...260), dy: .random(in: -320 ... -40)), life: 0.35, size: .random(in: 8...15))
        }
        cue(.turn(turn.index, 5), t > Self.breakup) {
            explode(at: spot, size: 120)
            for side in [Side.knight, .future] { wound(side, Duel.Damage.clash) }
        }
        cue(.turn(turn.index, 6), t > Self.landing) {
            impact(.medium, 0.9)
            for side in [Side.knight, .future] { sparks.puff(CGPoint(x: home(side, stand).center.x, y: stand), count: 5) }
        }

        for side in [Side.knight, .future] {
            var actor = cast[side]
            let far = middle + side.direction * actor.size * 0.73 - actor.center.x
            let rush = Ease.inOut(t / 0.34)
            if t < Self.breakup {
                // Mezi údery o krok ucouvnou a napřáhnou se.
                let gap = Self.clangs.dropLast().reduce(0) { $0 + Ease.pulse((t - $1) / 0.42) }
                let push = Ease.inOut((t - Self.clangs[2]) / 0.15)
                actor.center.x += far * rush + side.direction * actor.size * 0.16 * gap + sin(t * 11) * 9 * push
                if push > 0 { actor.center.x += sin(t * 90 + side.direction) * 1.6 }
                actor.rotation = -side.direction * (12 * Ease.pulse(t / 0.4) + 9 * push - 8 * gap)
                actor.pose.blade = swing(t)
                actor.pose.feeling = push > 0 ? .straining : .fierce
            } else {
                let fly = min(1, (t - Self.breakup) / (Self.landing - Self.breakup))
                actor.center.x += far * (1 - Ease.outCubic(fly))
                actor.center.y -= actor.size * 0.6 * sin(fly * .pi)
                actor.rotation = side.direction * 360 * fly
                actor.isFlying = fly < 1
                actor.pose.feeling = fly < 1 ? .shocked : .fierce
                actor.pose.blade = 40
                if fly == 1 {
                    let squash = Ease.wobble(t - Self.landing, 0.22)
                    actor.rotation = 0
                    actor.stretch = squash
                }
            }
            cast[side] = actor
        }
    }

    /// Úhel čepele: napřáhne se pomalu, sekne rychle a při přetlačování drží.
    private func swing(_ t: Double) -> Double {
        let hit = 38.0, back = -46.0
        guard let next = Self.clangs.first(where: { $0 > t }) else { return hit + 4 * sin(t * 70) }
        let left = next - t
        if left < 0.1 { return back + (hit - back) * Ease.inCubic(1 - left / 0.1) }
        let last = Self.clangs.last(where: { $0 <= t }) ?? 0
        let from = last > 0 ? hit : 26
        return from + (back - from) * Ease.inOut((t - last) / (next - last - 0.1))
    }

    // MARK: - Zásahy

    /// Střela dolétla k maskotovi.
    func land(_ shot: Shot) {
        guard let side = shot.target, stage == .duel else { return }
        if shot.isBlocked {
            impact(.rigid, 0.6)
            punch = max(punch, 0.15)
            sparks.emit(.ring, shot.position, life: 0.22, size: 34)
            sparks.burst(.star, at: shot.position, count: 4, speed: 160...380)
            return
        }
        let isHeavy = shot.kind == .heavy
        if isHeavy {
            explode(at: shot.position, size: 150)
            sparks.puff(CGPoint(x: shot.position.x, y: shot.position.y + 40), count: 12)
        } else {
            impact(.medium, 0.9)
            punch = max(punch, 0.35)
            sparks.emit(.boom, shot.position, life: 0.26, size: 46, spin: side == .knight ? 0 : 1)
            sparks.burst(.star, at: shot.position, count: 4, speed: 180...420)
        }
        struck[side] = (clock, isHeavy)
        let texts = isHeavy ? WelcomeLine.booms : WelcomeLine.ouches
        if shot.damage != Duel.Damage.help { dialogue.shout(WelcomeLine.pick(texts, side, duels, .shocked)) }
        wound(side, shot.damage)
    }

    private func wound(_ side: Side, _ damage: Double) {
        guard duel.hit(side, damage) else { return }
        card = ("K. O.!", nil, clock)
        punch = 1
        declare(side.other)
    }

    /// Po ráně sebou zasažený škubne, po velké vyletí do vzduchu.
    private func flinch(_ side: Side, _ stand: CGFloat, _ actor: inout WelcomeFrame.Actor) {
        let since = clock - struck[side].at
        if struck[side].isHeavy {
            guard since < 1.2 else { return }
            let fly = min(1, since / 0.56)
            actor.pose.guarding = 0
            if fly < 1 {
                actor.isFlying = true
                actor.center.y -= actor.size * 0.62 * sin(fly * .pi)
                actor.rotation = side.direction * 360 * Ease.inOut(fly)
                actor.pose.feeling = .shocked
            } else {
                actor.stretch = Ease.wobble(since - 0.56, 0.3)
                actor.pose.feeling = .beaten
                actor.pose.blade = 70
            }
            return
        }
        guard since < 0.55 else { return }
        let jolt = Ease.pulse(since / 0.32), squash = Ease.wobble(since, 0.12)
        actor.center.x += side.direction * actor.size * 0.09 * jolt
        actor.rotation += side.direction * 13 * jolt
        actor.stretch = CGSize(width: actor.stretch.width * squash.width, height: actor.stretch.height * squash.height)
        actor.pose.feeling = .shocked
    }
}
