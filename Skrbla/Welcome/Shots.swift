//
//  Shots.swift
//  Skrbla
//
//  Co létá mezi dobami. Šíp se na hranici světů změní v laser a hořící kámen v raketu, a naopak.
//

import CoreGraphics
import Foundation

struct Shot: Identifiable, Equatable {
    enum Kind { case light, heavy }

    let id: Int
    let kind: Kind
    let from: CGPoint
    let to: CGPoint
    /// O kolik se dráha klene nad spojnici.
    var arch: CGFloat = 0
    /// Jak dlouho letí.
    let flight: Double
    /// Komu letí na hlavu. Bez cíle jen přelétá.
    var target: TugOfWar.Side?
    var damage = 0.0
    var isBlocked = false
    /// Létá vzadu po obloze, na nikoho nemíří.
    var isFar = false
    var scale: CGFloat = 1
    /// Záporný věk čeká na výstřel.
    var age = 0.0

    var isFlying: Bool { age >= 0 }
    var position: CGPoint { point(age / flight) }

    func point(_ share: Double) -> CGPoint {
        CGPoint(
            x: from.x + (to.x - from.x) * share,
            y: from.y + (to.y - from.y) * share - arch * 4 * share * (1 - share)
        )
    }

    /// Kam míří špička, v radiánech.
    var heading: Double {
        let share = age / flight
        return atan2(to.y - from.y - arch * 4 * (1 - 2 * share), to.x - from.x)
    }

    /// Podle toho, nad kterým světem zrovna je, vypadá jako věc z té doby.
    func era(_ seam: CGFloat) -> TugOfWar.Side { position.x < seam ? .knight : .future }
}

struct ShotRange {
    enum Event: Equatable { case launched(Shot), crossed(Shot), landed(Shot) }

    private(set) var shots: [Shot] = []
    private var nextID = 0

    mutating func fire(
        _ kind: Shot.Kind, from: CGPoint, to: CGPoint, arch: CGFloat = 0, flight: Double, delay: Double = 0,
        target: TugOfWar.Side? = nil, damage: Double = 0, isBlocked: Bool = false, isFar: Bool = false, scale: CGFloat = 1
    ) {
        shots.append(Shot(
            id: nextID, kind: kind, from: from, to: to, arch: arch, flight: flight, target: target, damage: damage,
            isBlocked: isBlocked, isFar: isFar, scale: scale, age: -delay
        ))
        nextID += 1
    }

    /// Co míří na maskoty, zmizí. Na obloze se létá dál.
    mutating func ceaseFire() { shots.removeAll { $0.target != nil } }

    mutating func step(_ dt: Double, seam: CGFloat) -> [Event] {
        var events: [Event] = []
        for index in shots.indices {
            let before = shots[index]
            shots[index].age += dt
            let shot = shots[index]
            guard shot.isFlying else { continue }
            if !before.isFlying { events.append(.launched(shot)) }
            if before.isFlying, before.era(seam) != shot.era(seam) { events.append(.crossed(shot)) }
            if shot.age >= shot.flight { events.append(.landed(shot)) }
        }
        shots.removeAll { $0.age >= $0.flight }
        return events
    }
}
