//
//  HoleHunt.swift
//  Skrbla
//
//  Úvod po startu bez účtu: k maskotovi doskáče hladová díra, očichá ho, sežere,
//  spolkne celou obrazovku a tunelem času se letí na přihlášení. Jen výpočet pohybu,
//  zvuk v prstech a jiskry k němu přidává WelcomeDirector.
//

import CoreGraphics

struct HoleHunt {
    /// Celá obrazovka.
    let size: CGSize

    /// Začátky jednotlivých okamžiků v sekundách.
    enum Beat {
        static let enters = 0.05, sniffs = 0.62, opens = 0.86, sucks = 1.08
        static let gulps = 1.76, lunges = 2.04, tunnel = 2.34, splits = 2.68, ends = 3.08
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

    /// V tunelu proletí kolem kamery do dálky.
    private func tumbling(_ t: Double) -> WelcomeFrame.Actor? {
        guard t > Beat.tunnel - 0.04, t < Beat.splits else { return nil }
        let share = (t - Beat.tunnel + 0.04) / (Beat.splits - Beat.tunnel + 0.04)
        let far = Ease.outCubic(share)
        var actor = WelcomeFrame.Actor(size: 330 - 220 * far)
        actor.center = CGPoint(
            x: middle.x + sin(share * 5) * 70 * (1 - far), y: size.height + 190 + (middle.y - size.height - 190) * far
        )
        actor.rotation = -400 * share
        actor.isFlying = true
        actor.pose.feeling = .shocked
        return actor
    }

    /// Po rozdvojení kolem sebe obíhají a mizí v dálce.
    func twin(_ side: TugOfWar.Side, at t: Double) -> WelcomeFrame.Actor? {
        guard t > Beat.splits, t < Beat.ends + 0.1 else { return nil }
        let age = t - Beat.splits
        let apart = Ease.outBack(age / 0.22)
        let away = pow(max(0, min(1, (age - 0.16) / 0.3)), 2)
        let angle = age * 6 + (side == .knight ? .pi : 0)
        let orbit = 96 * apart * (1 - away)
        var actor = WelcomeFrame.Actor(size: max(1, (110 + 34 * apart) * (1 - away)))
        actor.center = CGPoint(x: middle.x + cos(angle) * orbit, y: middle.y + sin(angle) * orbit * 0.8)
        actor.rotation = side.direction * 40 + age * 260
        actor.isFlying = true
        actor.pose.feeling = .shocked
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
        [1386, 1492, 1620, 1789, 1918, 1969, 2077, 2387].enumerated().compactMap { index, year in
            let age = (t - Beat.tunnel + 0.1 - Double(index) * 0.075) / 0.42
            guard age > 0, age < 1 else { return nil }
            let angle = Double(index) * 2.4 + 0.6
            let near = pow(age, 2.4)
            return .init(
                year: year,
                center: CGPoint(
                    x: middle.x + cos(angle) * (24 + near * size.width * 0.75),
                    y: middle.y + sin(angle) * (24 + near * size.height * 0.5)
                ),
                scale: 0.12 + near * 1.7, opacity: min(1, age * 4)
            )
        }
    }
}
