//
//  HoleHunt.swift
//  Skrbla
//
//  Úvod po startu bez účtu: k maskotovi doskáče hladová díra, očichá ho, sežere,
//  spolkne celou obrazovku a tunelem času se letí na přihlášení. Tam díra oba vyprskne
//  a odletí. Jen výpočet pohybu, zvuk v prstech a jiskry k němu přidává WelcomeDirector.
//

import CoreGraphics

struct HoleHunt {
    /// Celá obrazovka.
    let size: CGSize

    /// Začátky jednotlivých okamžiků v sekundách.
    enum Beat {
        static let enters = 0.05, sniffs = 0.62, opens = 0.86, sucks = 1.08
        static let gulps = 1.76, lunges = 2.04
        /// V tunelu se nejdřív letí o samotě, pak ve dvou a nakonec je to vcucne východ.
        static let tunnel = 2.34, splits = 3.85, leaves = 5.05, ends = 5.5
    }

    private static let mascot = LaunchView.mascotSize
    private static let small: CGFloat = 36, wide: CGFloat = 100

    private var middle: CGPoint { CGPoint(x: size.width / 2, y: size.height / 2) }
    /// Kam až sahá tunel, když je přes celou obrazovku.
    static func cover(_ size: CGSize) -> CGFloat { hypot(size.width, size.height) / 2 + 40 }

    // MARK: - Díra

    func hole(at t: Double) -> WelcomeFrame.Hole? {
        guard t > Beat.enters, t < Beat.tunnel else { return nil }
        let ground = middle.y + Self.mascot * 0.47
        var hole = WelcomeFrame.Hole(center: .zero, radius: Self.small)
        hole.spin = t * 0.5
        hole.wobble = 0.5

        // Přiskáče zprava jako míč, při dopadu se rozplácne.
        let share = min(1, (t - Beat.enters) / (Beat.sniffs - Beat.enters))
        let hops = abs(cos(share * .pi * 2.5))
        let height = hops * 74 * (1 - share * 0.62)
        let squash = share < 1 ? pow(1 - hops, 5) : Ease.pulse((t - Beat.sniffs) / 0.12)
        let start = size.width + 60, stop = middle.x + 118
        hole.center.x = start + (stop - start) * (1 - pow(1 - share, 1.6))
        hole.stretch = CGSize(width: 1 + 0.26 * squash, height: 1 - 0.24 * squash)
        hole.center.y = ground - Self.small * hole.stretch.height - height

        // Dvakrát k maskotovi čichne.
        if t > Beat.sniffs {
            let sniff = abs(sin((t - Beat.sniffs) / (Beat.opens - Beat.sniffs) * .pi * 2)) * (t < Beat.opens ? 1 : 0)
            hole.center.x -= 13 * sniff
            hole.stretch.width += 0.14 * sniff
            hole.stretch.height -= 0.08 * sniff
        }

        // Otevře se dokořán.
        let open = Ease.outBack((t - Beat.opens) / 0.26)
        if t > Beat.opens {
            let mouth = CGPoint(x: middle.x + min(82, size.width * 0.2), y: middle.y - 10)
            hole.radius = Self.small + (Self.wide - Self.small) * open
            hole.center.x += (mouth.x - hole.center.x) * min(1, open)
            hole.center.y += (mouth.y - hole.center.y) * min(1, open)
            hole.wobble = 0.5 + 0.9 * Ease.pulse((t - Beat.opens) / 0.4)
            hole.hunger = min(1, open)
            hole.stretch = CGSize(width: 1, height: 1)
        }
        // Při sání se třese a točí rychleji.
        if t > Beat.sucks { hole.spin += pow(t - Beat.sucks, 2) * 2.4 }

        // Polkne: sevře se, nafoukne, a pak se uprostřed nadechne ke skoku.
        if t > Beat.gulps {
            let gulp = t - Beat.gulps
            let settle = Ease.inOut(gulp / 0.26)
            hole.center.x += (middle.x - hole.center.x) * settle
            hole.center.y += (middle.y - hole.center.y) * settle
            hole.radius *= 1 - 0.34 * Ease.pulse(gulp / 0.14) + 0.30 * Ease.pulse((gulp - 0.12) / 0.2)
            hole.wobble = 0.5 + 1.3 * Ease.pulse(gulp / 0.32)
            hole.stretch.width = 1 + 0.16 * Ease.pulse((gulp - 0.1) / 0.16)
            hole.stretch.height = 1 - 0.12 * Ease.pulse((gulp - 0.1) / 0.16)
        }
        if t > Beat.lunges {
            let jump = t - Beat.lunges
            hole.radius = mouthRadius(jump)
            // Kreslí se už jen přes přechod do tunelu.
            hole.opacity = 1 - Ease.inOut((jump - 0.05) / 0.09)
        }
        return hole
    }

    /// Díra se nadechne a skočí na kameru.
    private func mouthRadius(_ jump: Double) -> CGFloat {
        let breath = Self.wide * (1 - 0.2 * Ease.pulse(jump / 0.12))
        let leap = max(0, min(1, (jump - 0.08) / (Beat.tunnel - Beat.lunges - 0.08)))
        return breath * pow(Self.cover(size) / Self.wide, pow(leap, 1.7))
    }

    // MARK: - Maskot

    /// Než ho díra spolkne, a pak znovu v tunelu, dokud se nerozdvojí.
    func original(at t: Double) -> WelcomeFrame.Actor? {
        if t > Beat.gulps { return tumbling(t) }
        var actor = WelcomeFrame.Actor(center: middle, size: Self.mascot)
        actor.pose.time = t
        let notice = Ease.inOut((t - 0.16) / 0.16)
        actor.pose.look = CGPoint(x: notice, y: 0.35 * notice)
        if t > 0.5 { actor.pose.feeling = .puzzled }
        actor.pose.isBlinking = t > 0.42 && t < 0.52
        // Nakloní se, co to je.
        actor.rotation = 9 * Ease.inOut((t - Beat.sniffs) / 0.14)

        if t > Beat.opens {
            // Lekne se a uskočí.
            let leap = Ease.outCubic((t - Beat.opens) / 0.2)
            let fright = t - Beat.opens
            actor.pose.feeling = .shocked
            actor.pose.look = CGPoint(x: 1, y: 0)
            actor.rotation = 9 - 21 * leap
            actor.center.x -= 58 * leap
            actor.center.y -= 40 * Ease.pulse(fright / 0.22)
            let stretch = 0.16 * Ease.pulse(fright / 0.2)
            actor.stretch = CGSize(width: 1 - stretch, height: 1 + stretch)
        }
        if t > Beat.sucks {
            // Zapírá se, ale podlaha ujíždí.
            let share = (t - Beat.sucks) / (Beat.gulps - Beat.sucks)
            let slide = pow(share, 3)
            let target = hole(at: t)?.center ?? middle
            actor.center.x += (target.x - actor.center.x) * slide + sin(t * 90) * 2.4 * (1 - share)
            actor.center.y += (target.y - actor.center.y) * slide
            actor.rotation -= 12 * Ease.pulse(share * 1.4) - 60 * slide
            actor.stretch = CGSize(width: 1 + 0.2 * share, height: 1 - 0.1 * share)
            actor.size *= 1 - 0.4 * slide
        }
        return actor
    }

    /// Kolik a jak stočeně díra maskota natahuje.
    func pull(at t: Double) -> WelcomeFrame.Pull? {
        guard t > Beat.sucks, t <= Beat.gulps else { return nil }
        let share = (t - Beat.sucks) / (Beat.gulps - Beat.sucks)
        return .init(strength: 125 * pow(share, 1.3), twist: 3.2 * pow(share, 2))
    }

    /// V tunelu proletí kolem kamery a chvíli se v něm převaluje.
    private func tumbling(_ t: Double) -> WelcomeFrame.Actor? {
        guard t > Beat.tunnel - 0.04, t < Beat.splits else { return nil }
        let age = t - Beat.tunnel + 0.04
        let far = Ease.outCubic(age / 0.6)
        // Než se rozdvojí, rozklepe se a natáhne do stran.
        let tremble = Ease.inOut((t - Beat.splits + 0.4) / 0.35)
        let drift = far * (1 - tremble)
        var actor = WelcomeFrame.Actor(size: 330 - 165 * far)
        actor.center = CGPoint(
            x: middle.x + sin(age * 3.3) * 84 * drift + sin(t * 95) * 6 * tremble,
            y: size.height + 190 + (middle.y - size.height - 190) * far + sin(age * 4.6) * 56 * drift
        )
        actor.rotation = -360 * Ease.outCubic(age / 0.95) + sin(age * 5) * 17 * drift
        actor.stretch = CGSize(width: 1 + 0.3 * tremble, height: 1 - 0.14 * tremble)
        actor.isFlying = true
        actor.pose.time = t
        actor.pose.feeling = age < 0.65 || tremble > 0.2 ? .shocked : .puzzled
        // Kouká po věcech, které letí kolem.
        actor.pose.look = CGPoint(x: sin(age * 4) * drift, y: cos(age * 3.1) * 0.8 * drift)
        return actor
    }

    /// Po rozdvojení letí vedle sebe, prohlédnou se a zmizí v dálce.
    func twin(_ side: TugOfWar.Side, at t: Double) -> WelcomeFrame.Actor? {
        guard t > Beat.splits, t < Beat.ends + 0.1 else { return nil }
        let age = t - Beat.splits
        let apart = Ease.outBack(age / 0.32)
        let away = pow(max(0, min(1, (t - Beat.leaves) / (Beat.ends - Beat.leaves))), 2)
        let phase = side == .knight ? 0 : 2.1
        var actor = WelcomeFrame.Actor(size: max(1, (104 + 34 * apart) * (1 - away)))
        actor.center = CGPoint(
            x: middle.x + (side.direction * min(size.width * 0.23, 130) * apart + sin(age * 2.6 + phase) * 14) * (1 - away),
            y: middle.y + (24 + sin(age * 4.4 + phase) * 28) * (1 - away)
        )
        actor.rotation = side.direction * (360 * (1 - Ease.outCubic(age / 0.6)) - 10 + 420 * away) + sin(age * 5 + phase) * 15
        actor.isFlying = true
        // Rytíř křičí celou cestu, budoucnosti se to líbí.
        actor.pose.feeling = side == .knight || age < 0.55 || away > 0 ? .shocked : .happy
        actor.pose.look = CGPoint(x: -side.direction * Ease.inOut((age - 0.3) / 0.2), y: 0)
        actor.pose.time = t
        return actor
    }

    // MARK: - Tunel

    func tunnel(at t: Double) -> WelcomeFrame.Tunnel? {
        guard t > Beat.lunges else { return nil }
        return .init(
            center: middle, radius: t < Beat.tunnel ? mouthRadius(t - Beat.lunges) : Self.cover(size),
            split: Ease.inOut((t - Beat.splits + 0.1) / 0.24)
        )
    }

    /// Letopočty, které v tunelu prolétají kolem.
    func years(at t: Double) -> [WelcomeFrame.Year] {
        [1386, 1415, 1492, 1620, 1789, 1848, 1918, 1969, 1989, 2026, 2077, 2150, 2387].enumerated().compactMap { index, year in
            guard let place = passing(t, index, every: 0.215, life: 0.62, turn: 2.4, phase: 0.6) else { return nil }
            return .init(year: year, center: place.center, scale: 0.12 + place.near * 1.7, opacity: place.opacity)
        }
    }

    /// Hodiny, mince a zbraně z obou dob, letí mezi letopočty.
    func debris(at t: Double) -> [WelcomeFrame.Debris] {
        (0..<15).compactMap { index in
            guard let place = passing(t, index, every: 0.19, life: 0.8, turn: 1.9, phase: 2.2) else { return nil }
            let kinds = WelcomeFrame.Debris.Kind.allCases
            return .init(
                id: index, kind: kinds[index % kinds.count], center: place.center, scale: 0.15 + place.near * 2.1,
                rotation: Double(index) * 70 + t * (index.isMultiple(of: 2) ? 190 : -150), opacity: place.opacity
            )
        }
    }

    /// Kde je věc, která z dálky proletí kolem kamery.
    private func passing(
        _ t: Double, _ index: Int, every step: Double, life: Double, turn: Double, phase: Double
    ) -> (center: CGPoint, near: Double, opacity: Double)? {
        let age = (t - Beat.tunnel + 0.1 - Double(index) * step) / life
        guard age > 0, age < 1 else { return nil }
        let angle = Double(index) * turn + phase
        let near = pow(age, 2.4)
        return (
            CGPoint(
                x: middle.x + cos(angle) * (24 + near * size.width * 0.75),
                y: middle.y + sin(angle) * (24 + near * size.height * 0.5)
            ),
            near, min(1, age * 4)
        )
    }
}

/// Díra na přihlášení. Vznáší se nahoře uprostřed, odlétá do dálky a umí se vrátit.
struct HoleGate {
    /// Celá obrazovka.
    let size: CGSize
    /// Spodek výřezu displeje.
    let top: CGFloat
    /// Podlaha pod maskoty.
    let floor: CGFloat

    var radius: CGFloat { max(20, min(size.width * 0.2, (floor - top) * 0.155, 110)) }
    var center: CGPoint { CGPoint(x: size.width / 2, y: top + 16 + radius * 1.35) }

    /// `shown` je 0 schovaná nad obrazovkou a 1 na místě.
    func hovering(_ shown: Double, time: Double) -> WelcomeFrame.Hole {
        let above = -radius * 2
        return .init(
            center: CGPoint(x: center.x + sin(time * 1.9) * 6, y: above + (center.y + sin(time * 2.7) * 5 - above) * shown),
            radius: radius, wobble: 0.6, hunger: 0.35
        )
    }

    /// Přikrčí se, zhoupne se nad maskoty a zmizí v dálce na obloze.
    func leaving(_ share: Double) -> WelcomeFrame.Hole {
        let crouch = Ease.pulse(share / 0.24)
        let run = Ease.inOut((share - 0.16) / 0.84)
        let path = [
            center, CGPoint(x: -size.width * 0.12, y: center.y + radius * 2.3),
            CGPoint(x: size.width * 0.42, y: top - 40), vanishing
        ]
        let rest = 1 - run
        let weights = [rest * rest * rest, 3 * rest * rest * run, 3 * rest * run * run, run * run * run]
        var hole = WelcomeFrame.Hole(center: .zero, radius: max(1, radius * (1 - pow(run, 1.3))))
        hole.center.x = zip(path, weights).reduce(0) { $0 + $1.0.x * $1.1 }
        hole.center.y = zip(path, weights).reduce(0) { $0 + $1.0.y * $1.1 } + 16 * crouch
        hole.stretch = CGSize(width: 1 + 0.2 * crouch, height: 1 - 0.18 * crouch)
        hole.wobble = 0.6 + 0.8 * crouch
        hole.hunger = 0.35
        return hole
    }

    /// Tam se na obloze ztratí a blikne.
    var vanishing: CGPoint { CGPoint(x: size.width * 0.7, y: top + 34) }

    /// Vrátí se pro poraženého: slétne nad něj, vcucne ho, přenese domů a vyprskne.
    func fetching(at t: Double, from start: CGPoint, to end: CGPoint, radius: CGFloat) -> WelcomeFrame.Hole? {
        guard t > Fetch.comes, t < Fetch.gone else { return nil }
        let above = -radius * 2
        let down = Ease.outBack((t - Fetch.comes) / (Fetch.sucks - Fetch.comes))
        let across = Ease.inOut((t - Fetch.carries) / (Fetch.spits - Fetch.carries))
        let up = Ease.inCubic((t - Fetch.spits - 0.2) / (Fetch.gone - Fetch.spits - 0.2))
        var hole = WelcomeFrame.Hole(center: CGPoint(x: start.x + (end.x - start.x) * across, y: 0), radius: radius)
        hole.center.y = above + (start.y + (end.y - start.y) * across - above) * down * (1 - up) - 26 * Ease.pulse(across)
        let gulp = Ease.pulse((t - Fetch.carries) / 0.2), spit = Ease.pulse((t - Fetch.spits + 0.08) / 0.2)
        hole.stretch = CGSize(width: 1 + 0.2 * gulp - 0.14 * spit, height: 1 - 0.16 * gulp + 0.18 * spit)
        hole.wobble = 0.6 + gulp + 0.8 * spit
        hole.hunger = Ease.pulse((t - Fetch.sucks + 0.1) / 0.6)
        return hole
    }

    enum Fetch {
        static let comes = 2.2, sucks = 2.75, carries = 3.1, spits = 3.6, lands = 3.92, gone = 4.3
    }
}
