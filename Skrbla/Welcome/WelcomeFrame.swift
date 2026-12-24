//
//  WelcomeFrame.swift
//  Skrbla
//
//  Všechno, co je v jednom snímku uvítací scény vidět. Počítá to WelcomeDirector, kreslí WelcomeScene.
//

import CoreGraphics
import Foundation

struct WelcomeFrame {
    typealias Side = TugOfWar.Side

    struct Actor {
        /// Střed obrázku, podle paty se naklání a mačká.
        var center = CGPoint.zero
        var size: CGFloat = 0
        /// Ve stupních.
        var rotation = 0.0
        var stretch = CGSize(width: 1, height: 1)
        var pose = CostumePose()
        /// Letí vzduchem, točí se kolem svého středu.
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

    /// Hladová díra. Je to stroj času, který maskoty sežere a zase vyprskne.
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

    /// Věc z cizí doby, která v tunelu proletí kolem.
    struct Debris: Identifiable {
        enum Kind: CaseIterable { case clock, arrow, coin, rocket }

        let id: Int
        let kind: Kind
        var center: CGPoint
        var scale: CGFloat
        /// Ve stupních.
        var rotation: Double
        var opacity: Double
    }

    /// Barevná stopa za letícím maskotem, od nejnovějšího bodu.
    struct Trail {
        let side: Side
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
            /// Komiksový výbuch a šmouha za čepelí.
            case boom, slash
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

    /// Ukazatele sil při souboji, 0 až 1.
    struct Bars {
        var health = Sides(knight: 1.0, future: 1.0)
        /// Zpožděná část, na které je vidět, kolik zásah ubral.
        var ghost = Sides(knight: 1.0, future: 1.0)
        /// 0 schované nad obrazovkou, 1 na místě.
        var shown = 0.0
        var center = CGPoint.zero
    }

    /// Velký nápis přes scénu.
    struct Card: Equatable {
        var title: String
        var note: String?
        var age = 0.0
        var center = CGPoint.zero

        static let life = 1.25
    }

    var time = 0.0
    /// Maskot z úvodu, než ho díra sežere.
    var original: Actor?
    var hole: Hole?
    var pull: Pull?
    var tunnel: Tunnel?
    var years: [Year] = []
    var debris: [Debris] = []
    var trails: [Trail] = []
    var knight: Actor?
    var future: Actor?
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
    var shots: [Shot] = []
    var bars: Bars?
    var card: Card?
    var bubbles: [Bubble] = []
    var particles: [Particle] = []
    var flash = 0.0
    /// Otřes kamery, 0 až 1.
    var punch = 0.0
}

/// Dvojice hodnot, jedna pro rytíře a druhá pro budoucnost.
struct Sides<Value> {
    var knight: Value
    var future: Value

    subscript(side: TugOfWar.Side) -> Value {
        get { side == .knight ? knight : future }
        set { if side == .knight { knight = newValue } else { future = newValue } }
    }
}

extension Sides: Equatable where Value: Equatable {}
