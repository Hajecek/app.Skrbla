//
//  Sparks.swift
//  Skrbla
//
//  Drobnosti, které ve scéně poletují: prach, hvězdičky, sliz, mince a výbuchy.
//

import CoreGraphics
import Foundation

struct Sparks {
    typealias Particle = WelcomeFrame.Particle

    private(set) var items: [Particle] = []
    /// Bez pohybu nic nelítá.
    var isOff = false
    /// Díra, která si přitahuje chlupy a vzduch.
    var attractor: CGPoint?
    private var nextID = 0
    private var owed = 0.0

    /// Kolik kousků má v tomhle snímku přibýt, aby jich bylo `rate` za sekundu.
    mutating func due(_ rate: Double, _ dt: Double) -> Int {
        owed += rate * dt
        let count = Int(owed)
        owed -= Double(count)
        return count
    }

    mutating func emit(_ kind: Particle.Kind, _ point: CGPoint, _ velocity: CGVector = .zero, life: Double, size: CGFloat, spin: Double? = nil) {
        guard !isOff else { return }
        items.append(Particle(
            id: nextID, kind: kind, position: point, velocity: velocity, life: life, size: size, spin: spin ?? .random(in: 300...800)
        ))
        nextID += 1
    }

    /// Obláček prachu u země.
    mutating func puff(_ point: CGPoint, count: Int = 6) {
        for _ in 0..<count {
            emit(.dust, point, CGVector(dx: .random(in: -110...110), dy: .random(in: -70 ... -10)), life: 0.55, size: .random(in: 10...22))
        }
    }

    /// Mince, které z jednoho místa vyprší do stran.
    mutating func rain(_ count: Int, from point: CGPoint) {
        for _ in 0..<count {
            emit(.coin, point, CGVector(dx: .random(in: -260...260), dy: .random(in: -420 ... -60)), life: 2.2, size: .random(in: 16...26))
        }
    }

    /// Rozprskne kousky na všechny strany.
    mutating func burst(_ kind: Particle.Kind, at point: CGPoint, count: Int, speed: ClosedRange<Double>) {
        for index in 0..<count {
            let angle = (Double(index) + .random(in: 0...0.8)) / Double(count) * 2 * .pi
            let pace = Double.random(in: speed)
            emit(
                kind, point, CGVector(dx: cos(angle) * pace, dy: sin(angle) * pace),
                life: kind == .goo ? 0.75 : .random(in: 0.4...0.65), size: kind == .star ? .random(in: 14...28) : .random(in: 9...20)
            )
        }
    }

    mutating func clear(_ kind: Particle.Kind? = nil) {
        items.removeAll { kind == nil || $0.kind == kind }
    }

    mutating func step(_ dt: Double, ground: CGFloat) {
        for index in items.indices {
            var item = items[index]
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
            case .dust, .ring, .boom, .slash: break
            }
            item.position.x += item.velocity.dx * dt
            item.position.y += item.velocity.dy * dt
            let floor = ground - item.size / 2
            if item.kind == .coin, item.position.y > floor, item.velocity.dy > 0 {
                item.position.y = floor
                item.velocity = CGVector(dx: item.velocity.dx * 0.7, dy: item.velocity.dy * -0.45)
            }
            items[index] = item
        }
        items.removeAll { $0.age >= $0.life }
    }
}
