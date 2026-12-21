//
//  SplitBlobs.swift
//  Skrbla
//
//  Fyzika kapek při rozdělování: pružiny, tažení a stékání k lidem.
//

import SwiftUI

/// Rozložení panelu, body od levého horního rohu.
enum SplitLayout {
    static let height: CGFloat = 480
    static let centerY: CGFloat = 197
    static let trayY: CGFloat = 345
    static let avatar: CGFloat = 50
    static let maxFriends = 6

    /// Poloměr kapek podle počtu kamarádů.
    static func radius(_ friends: Int) -> CGFloat {
        [80, 58, 49, 40, 37, 36, 35][min(max(friends, 0), maxFriends)]
    }

    struct Slot: Equatable {
        var point: CGPoint
        var radius: CGFloat
    }

    /// Kde stojí moje kapka a kapky kamarádů. První zůstává vpravo, další přibývají kolem.
    /// Váha 1 je rovný díl, kdo platí víc, má větší kapku.
    static func slots(me: Double, friends: [Double], center: CGPoint) -> (me: Slot, friends: [Slot]) {
        let count = friends.count
        let base = radius(count)
        guard count > 0 else { return (Slot(point: center, radius: base), []) }
        let swing = count <= 2 ? 0.27 : (count == 3 ? 0.2 : 0.13)
        func size(_ weight: Double) -> CGFloat { base * min(1 + swing, max(1 - swing, sqrt(max(0, weight)))) }

        let start: CGFloat = count <= 2 ? 0 : -90
        var slots = [Slot(point: .zero, radius: size(me))]
        for (index, weight) in friends.enumerated() {
            let angle = (start + 360 * CGFloat(index) / CGFloat(count)) * .pi / 180
            let radius = size(weight)
            // Kolem dokola se sousedi nesmí slít, i když je moje kapka malá.
            let distance = max(slots[0].radius + radius + 4, count >= 5 ? base * 2 + 4 : 0)
            slots.append(Slot(point: CGPoint(x: cos(angle) * distance, y: sin(angle) * distance), radius: radius))
        }

        // Celek na střed, a kdyby se nevešel, zmenšit.
        let left = slots.map { $0.point.x - $0.radius }.min() ?? 0, right = slots.map { $0.point.x + $0.radius }.max() ?? 0
        let top = slots.map { $0.point.y - $0.radius }.min() ?? 0, bottom = slots.map { $0.point.y + $0.radius }.max() ?? 0
        let scale = min(1, (center.x * 2 - 20) / (right - left), 240 / (bottom - top))
        let placed = slots.map {
            Slot(point: CGPoint(
                x: center.x + ($0.point.x - (left + right) / 2) * scale, y: center.y + ($0.point.y - (top + bottom) / 2) * scale
            ), radius: $0.radius * scale)
        }
        return (placed[0], Array(placed.dropFirst()))
    }
}

/// Hodnota na pružině.
struct SplitSpring {
    var value: CGFloat
    var target: CGFloat
    var velocity: CGFloat = 0

    mutating func step(_ dt: CGFloat, response: CGFloat, damping: CGFloat, offset: CGFloat = 0) {
        let omega = 2 * .pi / response
        velocity += (omega * omega * (target + offset - value) - 2 * damping * omega * velocity) * dt
        value += velocity * dt
    }
}

@MainActor
final class SplitEngine {
    static let me = SplitAmounts.me
    static let chip = "chip"

    struct Blob {
        var x: SplitSpring
        var y: SplitSpring
        var radius: SplitSpring
        /// Drží se prstu, jen lehce dobíhá.
        var isHeld = false
        var isLeaving = false
        /// Teprve letí do mojí kapky, ta ho spolkne a na jeho místo z ní vypučí.
        var isJoining = false
        var age: CGFloat = 0
        /// Kam patří, až se složení usadí.
        var slot: SplitLayout.Slot?
        var slotCents = 0
        /// Ukázaná částka v haléřích, dobíhá ke skutečné.
        var cents = SplitSpring(value: 0, target: 0)
        /// Protažení: směr v dvojnásobném úhlu, velikost v poměru k poloměru.
        var stretchX = SplitSpring(value: 0, target: 0)
        var stretchY = SplitSpring(value: 0, target: 0)

        init(at point: CGPoint, radius: CGFloat) {
            x = SplitSpring(value: point.x, target: point.x)
            y = SplitSpring(value: point.y, target: point.y)
            self.radius = SplitSpring(value: radius, target: radius)
        }

        var point: CGPoint { CGPoint(x: x.value, y: y.value) }

        mutating func aim(_ point: CGPoint, radius: CGFloat) {
            x.target = point.x
            y.target = point.y
            self.radius.target = radius
        }

        /// Žbluňknutí: kapka se rozkmitá ve směru `angle`.
        mutating func kick(_ strength: CGFloat, angle: CGFloat) {
            stretchX.velocity += cos(2 * angle) * strength
            stretchY.velocity += sin(2 * angle) * strength
        }

        var shownAmount: Double {
            let settled = abs(cents.value - cents.target) < 50
            return settled ? Double(cents.target) / 100 : Double((cents.value / 100).rounded())
        }
    }

    private struct Pour {
        var id: String
        var start: CGPoint
        var radius: CGFloat
        var end: CGPoint
        var delay: Double
    }

    private(set) var blobs: [String: Blob] = [:]
    private var pours: [Pour] = []
    private var pourStart: Date?
    private var last: Date?
    private var clock: Double = 0
    /// Jak ochotně se kapky slévají. Po žbluňknutí na chvíli víc, krčky se pak táhnou.
    private var goo = SplitSpring(value: 8, target: 8)
    private var center = CGPoint.zero
    var isCalm = false

    private static let pourGap = 0.14
    private static let dropFlight = 0.42
    private static let drops = 7

    var reach: CGFloat { goo.value }

    func start(center: CGPoint, cents: Int) {
        guard center != self.center else { return }
        self.center = center
        guard blobs[Self.me] == nil else { return }
        let radius = SplitLayout.radius(0)
        // Vyplave zdola a naroste, jak se do ní slévají kapky.
        var me = Blob(at: isCalm ? center : CGPoint(x: center.x, y: center.y + 130), radius: isCalm ? radius : 0)
        me.aim(center, radius: radius)
        me.slot = SplitLayout.Slot(point: center, radius: radius)
        me.slotCents = cents
        me.cents = SplitSpring(value: isCalm ? CGFloat(cents) : 0, target: CGFloat(cents))
        blobs[Self.me] = me
        if !isCalm { goo.value = 13 }
    }

    /// Nové složení: přibylá kapka vletí z `origin` do mojí a vypučí z ní, odebraná se do ní vrátí.
    func arrange(_ amounts: SplitAmounts, origin: CGPoint?) {
        let layout = SplitLayout.slots(
            me: amounts.weight(Self.me), friends: amounts.friends.map(amounts.weight), center: center
        )
        blobs[Self.me]?.slot = layout.me
        blobs[Self.me]?.slotCents = amounts.cents(Self.me)
        for (id, slot) in zip(amounts.friends, layout.friends) {
            if blobs[id] == nil || blobs[id]?.isLeaving == true {
                var blob = Blob(at: isCalm ? slot.point : origin ?? center, radius: isCalm ? 10 : SplitLayout.avatar / 2 + 6)
                blob.isJoining = !isCalm
                blob.cents = SplitSpring(value: CGFloat(amounts.cents(id)), target: CGFloat(amounts.cents(id)))
                blobs[id] = blob
            }
            blobs[id]?.slot = slot
            blobs[id]?.slotCents = amounts.cents(id)
        }
        for id in blobs.keys where id != Self.me && id != Self.chip && !amounts.friends.contains(id) {
            blobs[id]?.isLeaving = true
            blobs[id]?.isJoining = false
            blobs[id]?.aim(layout.me.point, radius: 0)
        }
        // Dokud někdo letí, ostatní na žbluňknutí čekají.
        if !blobs.values.contains(where: \.isJoining) { settle() }
    }

    private func settle() {
        for id in blobs.keys {
            guard var blob = blobs[id], let slot = blob.slot, !blob.isJoining, !blob.isLeaving else { continue }
            blob.aim(slot.point, radius: slot.radius)
            blob.cents.target = CGFloat(blob.slotCents)
            blobs[id] = blob
        }
    }

    /// Kapka dorazila do mojí. Ta ji spolkne, zavlní se a na druhé straně ji vypustí.
    private func swallow(_ id: String) {
        guard var blob = blobs[id], var me = blobs[Self.me], let slot = blob.slot else { return }
        me.kick(2.6, angle: atan2(blob.y.velocity, blob.x.velocity))
        me.radius.velocity += 170
        let angle = atan2(slot.point.y - me.y.value, slot.point.x - me.x.value)
        let start = blob.radius.value
        blob.isJoining = false
        blob.x = SplitSpring(value: me.x.value, target: slot.point.x, velocity: cos(angle) * 380)
        blob.y = SplitSpring(value: me.y.value, target: slot.point.y, velocity: sin(angle) * 380)
        blob.radius = SplitSpring(value: start, target: slot.radius)
        me.x.velocity -= cos(angle) * 180
        me.y.velocity -= sin(angle) * 180
        blobs[id] = blob
        blobs[Self.me] = me
        goo.value = 20
        settle()
    }

    /// Kapka pod prstem.
    func blob(at point: CGPoint) -> String? {
        blobs.filter { id, blob in
            id != Self.chip && !blob.isLeaving && !blob.isJoining && hypot(blob.x.value - point.x, blob.y.value - point.y) < blob.radius.value + 6
        }.min {
            hypot($0.value.x.value - point.x, $0.value.y.value - point.y) < hypot($1.value.x.value - point.x, $1.value.y.value - point.y)
        }?.key
    }

    /// Hýbe se pravítkem, čísla proto jdou hned za prstem.
    var isAdjusting = false

    func poke(_ id: String) {
        guard !isCalm else { return }
        blobs[id]?.radius.velocity += 130
        blobs[id]?.kick(1.6, angle: 0)
    }

    /// Popisek zmizí, když jeho kapkou zrovna prolétá jiná nebo je sama ještě uvnitř.
    func labelOpacity(_ id: String) -> Double {
        guard let blob = blobs[id], let me = blobs[Self.me] else { return 0 }
        func apart(_ other: Blob) -> CGFloat {
            hypot(other.x.value - me.x.value, other.y.value - me.y.value) / max(1, me.radius.value * 0.8)
        }
        if blob.isJoining { return Double(min(1, max(0, (blob.radius.value - 14) / 8))) }
        let grown = min(1, max(0, (blob.radius.value - 24) / 8))
        if id == Self.me {
            let nearest = blobs.filter { $0.key != Self.me && $0.key != Self.chip }.map { apart($0.value) }.min() ?? 1
            return Double(grown * min(1, nearest))
        }
        return Double(grown * min(1, max(0, apart(blob) * 2 - 1)))
    }

    // MARK: - Tažení

    func grab(at point: CGPoint) {
        var chip = Blob(at: point, radius: SplitLayout.avatar / 2)
        chip.isHeld = true
        chip.radius.target = SplitLayout.avatar / 2 + 6
        blobs[Self.chip] = chip
    }

    func drag(to point: CGPoint) {
        guard blobs[Self.chip] != nil else { return }
        blobs[Self.chip]?.x.target = point.x
        blobs[Self.chip]?.y.target = point.y
    }

    func isOverBill(_ point: CGPoint) -> Bool {
        blobs.contains { id, blob in
            id != Self.chip && hypot(blob.x.value - point.x, blob.y.value - point.y) < blob.radius.value + 24
        }
    }

    func releaseChip() { blobs[Self.chip] = nil }

    /// Puštěný mimo účet se vrátí do řady.
    func returnChip(to point: CGPoint) {
        blobs[Self.chip]?.isHeld = false
        blobs[Self.chip]?.aim(point, radius: SplitLayout.avatar / 2)
    }

    // MARK: - Stékání

    /// Kapky kamarádů stečou jedna po druhé do jejich fotek. Vrací, za jak dlouho která dorazí.
    func pour(_ order: [(id: String, target: CGPoint)]) -> [Double] {
        goo.target = 11
        for id in blobs.keys { blobs[id]?.isJoining = false }
        pours = order.enumerated().compactMap { index, item in
            guard let blob = blobs[item.id] else { return nil }
            return Pour(id: item.id, start: blob.point, radius: blob.radius.value, end: item.target, delay: 0.12 + Self.pourGap * Double(index))
        }
        pourStart = Date()
        guard let me = blobs[Self.me] else { return [] }
        for pour in pours {
            // Zbytek kapky se mezitím přitáhne k mojí a prověsí.
            let point = CGPoint(
                x: me.x.value + (pour.start.x - me.x.value) * 0.62, y: me.y.value + (pour.start.y - me.y.value) * 0.55 + 16
            )
            blobs[pour.id]?.aim(point, radius: pour.radius * 0.78)
        }
        return pours.map { $0.delay + Self.dropFlight }
    }

    static func pourDuration(_ count: Int) -> Double {
        0.12 + pourGap * Double(count) + dropFlight + 0.3
    }

    // MARK: - Snímek

    /// Posune čas a vrátí kruhy pro shader.
    func frame(at date: Date) -> [Float] {
        var remaining = min(0.05, max(0, date.timeIntervalSince(last ?? date)))
        last = date
        while remaining > 0 {
            let dt = CGFloat(min(remaining, 1 / 240))
            step(dt)
            remaining -= 1 / 240
        }
        for (id, blob) in blobs where blob.isLeaving && blob.radius.value < 1 { blobs[id] = nil }

        var circles: [Float] = []
        func add(_ point: CGPoint, _ radius: CGFloat, _ wave: [CGFloat] = [0, 0, 0, 0]) {
            guard radius > 0.5 else { return }
            circles += [Float(point.x), Float(point.y), Float(radius)] + wave.map { Float($0) }
        }
        for id in blobs.keys.sorted() {
            guard let blob = blobs[id] else { continue }
            // I v klidu se hladina jemně převaluje, každá kapka jinak.
            let phase = Double(blob.slot?.point.x ?? 0) * 0.05
            let calm: CGFloat = isCalm || blob.isHeld ? 0 : 0.011
            add(blob.point, blob.radius.value, [
                blob.stretchX.value + calm * cos(clock * 1.5 + phase), blob.stretchY.value + calm * sin(clock * 1.15 + phase),
                calm * cos(clock * 1.9 + phase), calm * sin(clock * 1.35 + phase)
            ])
        }
        if !isCalm { rising().forEach { add($0.0, $0.1) } }
        if let pourStart { drops(date.timeIntervalSince(pourStart)).forEach { add($0.0, $0.1) } }
        return circles
    }

    private func step(_ dt: CGFloat) {
        clock += Double(dt)
        goo.step(dt, response: 0.7, damping: 1)
        let chip = blobs[Self.chip].flatMap { $0.isHeld ? $0 : nil }
        let me = blobs[Self.me]?.point ?? center
        let reach = (blobs[Self.me]?.radius.value ?? 0) * 0.5
        var arrived: [String] = []
        for id in blobs.keys {
            guard var blob = blobs[id] else { continue }
            let isPouring = !pours.isEmpty && id != Self.me
            // Úvodní kapka chvilku počká, než panel vyjede.
            if id == Self.me, !isCalm, clock < 0.1 { continue }
            if blob.isJoining {
                blob.age += dt
                blob.aim(me, radius: 13)
                if blob.age > 0.4 || (blob.age > 0.1 && hypot(blob.x.value - me.x, blob.y.value - me.y) < reach) { arrived.append(id) }
            }

            // Natáhne se naproti tomu, koho zrovna držím.
            var lean = CGPoint.zero
            var pull: CGFloat = 0
            if let chip, id != Self.chip, !isCalm {
                let (dx, dy) = (chip.x.value - blob.x.value, chip.y.value - blob.y.value)
                let away = max(1, hypot(dx, dy))
                pull = min(1, max(0, 1 - (away - blob.radius.value) / 90)) * min(1, away / blob.radius.value)
                lean = CGPoint(x: dx / away * pull * 9, y: dy / away * pull * 9)
            }

            let response: CGFloat = blob.isHeld ? 0.09 : (blob.isJoining ? 0.3 : (isPouring ? 0.5 : (isCalm ? 0.3 : 0.44)))
            let damping: CGFloat = blob.isHeld || isCalm || blob.isLeaving ? 1 : (isPouring || blob.isJoining ? 0.9 : 0.5)
            blob.x.step(dt, response: response, damping: damping, offset: lean.x)
            blob.y.step(dt, response: response, damping: damping, offset: lean.y)
            blob.radius.step(dt, response: blob.isHeld || blob.isJoining ? 0.25 : 0.36, damping: isCalm || isPouring || blob.isJoining ? 1 : 0.6)
            blob.cents.step(dt, response: isCalm || isAdjusting ? 0.05 : 0.22, damping: 1)

            if !isCalm {
                // Při letu se protahuje po směru, po zastavení se dokmitá.
                let speed = hypot(blob.x.velocity, blob.y.velocity)
                let along = min(blob.isHeld ? 0.08 : 0.15, speed * 0.0002)
                let flight = 2 * atan2(blob.y.velocity, blob.x.velocity), side = 2 * atan2(lean.y, lean.x)
                blob.stretchX.target = along * cos(flight) + pull * 0.07 * cos(side)
                blob.stretchY.target = along * sin(flight) + pull * 0.07 * sin(side)
                blob.stretchX.step(dt, response: 0.38, damping: 0.27)
                blob.stretchY.step(dt, response: 0.38, damping: 0.27)
            }
            blobs[id] = blob
        }
        arrived.forEach(swallow)
    }

    /// Kapky, ze kterých se na začátku slije moje koule.
    private func rising() -> [(CGPoint, CGFloat)] {
        guard clock < 1, let me = blobs[Self.me] else { return [] }
        return [-118, 96, -58, 134, 40].enumerated().compactMap { index, side in
            let progress = (clock - 0.12 - Double(index) * 0.06) / 0.4
            guard progress > 0, progress < 1 else { return nil }
            let t = CGFloat(progress * progress * (3 - 2 * progress)), u = 1 - t
            let start = CGPoint(x: center.x + side, y: SplitLayout.trayY + 30)
            // Obloukem zvenku, na konci zmizí uvnitř koule.
            let bend = CGPoint(x: center.x + side * 1.25, y: center.y + 20)
            return (CGPoint(
                x: u * u * start.x + 2 * u * t * bend.x + t * t * me.x.value, y: u * u * start.y + 2 * u * t * bend.y + t * t * me.y.value
            ), CGFloat(9 + index * 2) * min(1, CGFloat(progress) * 5))
        }
    }

    /// Proud kapek po oblouku pod mojí kapkou. Každá se rozjíždí pomalu jako při pádu.
    private func drops(_ time: Double) -> [(CGPoint, CGFloat)] {
        guard let me = blobs[Self.me] else { return [] }
        var result: [(CGPoint, CGFloat)] = []
        for pour in pours {
            let elapsed = time - pour.delay
            guard elapsed > 0 else { continue }
            let source = blobs[pour.id]?.point ?? CGPoint(x: me.x.value, y: me.y.value + 20)
            // Tělo se vyprazdňuje, jak z něj proud odtéká.
            blobs[pour.id]?.radius.target = 0
            blobs[pour.id]?.isLeaving = true
            let bend = CGPoint(x: (source.x + pour.end.x) / 2 * 0.5 + me.x.value * 0.5, y: max(source.y, me.y.value) + me.radius.value * 0.7)
            for index in 0..<Self.drops {
                let progress = (elapsed - Double(index) * 0.032) / Self.dropFlight
                guard progress > 0, progress < 1 else { continue }
                let t = CGFloat(pow(progress, 1.7))
                let u = 1 - t
                let point = CGPoint(
                    x: u * u * source.x + 2 * u * t * bend.x + t * t * pour.end.x,
                    y: u * u * source.y + 2 * u * t * bend.y + t * t * pour.end.y
                )
                let size = pour.radius * 0.5 * u + 11 * t
                result.append((point, size * (1 - 0.07 * CGFloat(index))))
            }
        }
        return result
    }
}
