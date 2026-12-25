//
//  HostLeap.swift
//  Skrbla
//
//  Skok maskota z jedné scény do druhé: přikrčí se, vyletí, v letu se otočí a převlékne,
//  dopadne a dopruží. Jen výpočet z času, nic se tu nekreslí.
//

import CoreGraphics
import Foundation

/// Kde maskot stojí, v bodech jeviště.
struct HostSpot: Equatable {
    var x: CGFloat
    var y: CGFloat
    var size: CGFloat
    var tilt = 0.0

    var center: CGPoint { CGPoint(x: x, y: y) }
}

struct HostLeap: Equatable {
    enum Kind: Equatable {
        /// Otočka s převlečením mezi scénami.
        case spin
        /// První příchod: spadne shora.
        case fall
    }

    struct Frame: Equatable {
        /// O kolik je maskot jinde, než kam patří.
        var shift = CGSize.zero
        /// Kolikrát je větší, než jak má být.
        var scale: CGFloat = 1
        /// Zmáčknutí a protažení.
        var stretch = CGSize(width: 1, height: 1)
        /// Natočení kolem svislé osy ve stupních, vždycky mezi -90 a 90.
        var turn = 0.0
        var side = Side.new
    }

    /// Co je zrovna vidět.
    enum Side: Equatable {
        /// Zepředu ve starém kostýmu, zezadu, zepředu v novém.
        case old, back, new
    }

    var kind: Kind
    var from: HostSpot
    var to: HostSpot

    private static let crouch = 0.13
    private static let flight = 0.6
    private static let settle = 1.0

    private var takeOff: Double { kind == .spin ? Self.crouch : 0 }
    private var landing: Double { takeOff + (kind == .spin ? Self.flight : 0.42) }
    /// Kdy je po všem a snímek se už nemění.
    var duration: Double { landing + Self.settle }
    /// Kdy se maskot dotkne země, podle toho cvakne telefon.
    var touchdown: Double { landing }

    func frame(at time: Double) -> Frame {
        guard time < duration else { return Frame() }
        let home = CGSize(width: from.x - to.x, height: from.y - to.y)
        var frame = Frame()
        var squash = 0.0

        switch kind {
        case .fall:
            let share = max(0, time) / landing
            let rest = 1 - Ease.inCubic(share)
            frame.shift = CGSize(width: home.width * rest, height: home.height * rest)
            // V pádu se protáhne, před zemí se zase srovná.
            squash = -0.16 * Ease.pulse(share)
        case .spin:
            let grown = from.size / max(1, to.size)
            let share = max(0, time - takeOff) / Self.flight
            let way = Ease.inOut(share), air = min(1, share)
            // Oblouk: čím dál letí, tím výš.
            let arc = (70 + abs(home.width) * 0.15 + abs(home.height) * 0.2) * 4 * air * (1 - air)
            frame.shift = CGSize(width: home.width * (1 - way), height: home.height * (1 - way) - arc)
            frame.scale = grown + (1 - grown) * way
            let turned = 360 * way
            frame.side = turned < 90 ? .old : turned < 270 ? .back : .new
            frame.turn = turned < 90 ? turned : turned < 270 ? turned - 180 : turned - 360
            // Přikrčí se, kde stál, a s odrazem se natáhne.
            let dip = Ease.inOut(time / Self.crouch) * (1 - Ease.inOut((time - takeOff) / 0.11))
            squash = 0.18 * dip - 0.13 * Ease.pulse(share)
        }
        // Dopad přijde náhle, ale ne z jednoho snímku na druhý.
        let after = time - landing
        if after > 0 {
            squash += Ease.wobble(after, (kind == .fall ? 0.3 : 0.2) * Ease.inOut(after / 0.06)).width - 1
        }
        frame.stretch = CGSize(width: 1 + squash * 0.75, height: 1 - squash)
        // Stlačený i natažený stojí pořád na stejné zemi.
        frame.shift.height += squash * to.size * frame.scale * 0.4
        return frame
    }
}
