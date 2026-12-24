//
//  ShotLayer.swift
//  Skrbla
//
//  Kresby všeho, co letí: šíp a hořící kámen z minulosti, laser a raketa z budoucnosti.
//  V tunelu času mezi nimi krouží i hodiny a mince.
//

import SwiftUI

private let ink = Color(hex: 0x1E1931)

/// Střely ve vzduchu. Podle strany hranice se kreslí jako věc z té doby.
struct ShotLayer: View {
    let shots: [Shot]
    let seam: CGFloat
    let time: Double

    var body: some View {
        Canvas { context, _ in
            for shot in shots {
                let era = shot.era(seam)
                if shot.kind == .light { drawWake(context, shot, era) }
                var layer = context
                layer.translateBy(x: shot.position.x, y: shot.position.y)
                layer.rotate(by: .radians(shot.heading))
                layer.scaleBy(x: shot.scale, y: shot.scale)
                let flicker = sin(time * 41 + Double(shot.id) * 2)
                switch (shot.kind, era) {
                case (.light, .knight): Arsenal.arrow(layer, isBurning: !shot.isFar, flicker)
                case (.light, .future): Arsenal.laser(layer, isPink: shot.id.isMultiple(of: 2))
                case (.heavy, .knight): Arsenal.boulder(layer, flicker, turn: time * 5)
                case (.heavy, .future): Arsenal.rocket(layer, flicker)
                }
            }
        }
        .allowsHitTesting(false)
    }

    /// Zužující se čára, kudy střela proletěla.
    private func drawWake(_ context: GraphicsContext, _ shot: Shot, _ era: TugOfWar.Side) {
        let share = shot.age / shot.flight
        let color = era == .knight ? Color(hex: 0xFFE9BF) : Color(hex: 0x9BF4FF)
        for part in 0..<4 {
            let from = share - 0.035 * Double(part), to = from - 0.035
            guard to > 0 else { break }
            var line = Path()
            line.move(to: shot.point(from))
            line.addLine(to: shot.point(to))
            context.stroke(
                line, with: .color(color.opacity(0.42 - 0.1 * Double(part))),
                style: StrokeStyle(lineWidth: (7 - CGFloat(part) * 1.5) * shot.scale, lineCap: .round)
            )
        }
    }
}

/// Věci z obou dob, které prolétají tunelem.
struct DebrisLayer: View {
    let items: [WelcomeFrame.Debris]
    let time: Double

    var body: some View {
        Canvas { context, _ in
            for item in items {
                var layer = context
                layer.opacity = item.opacity
                layer.translateBy(x: item.center.x, y: item.center.y)
                layer.rotate(by: .degrees(item.rotation))
                layer.scaleBy(x: item.scale, y: item.scale)
                let flicker = sin(time * 41 + Double(item.id))
                switch item.kind {
                case .arrow: Arsenal.arrow(layer, isBurning: false, flicker)
                case .rocket: Arsenal.rocket(layer, flicker)
                case .clock: Arsenal.clock(layer, time)
                case .coin: Arsenal.coin(layer)
                }
            }
        }
        .allowsHitTesting(false)
    }
}

/// Kresby mají střed v počátku a letí doprava.
private enum Arsenal {
    private static func line(_ width: CGFloat) -> StrokeStyle { StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round) }

    private static func path(_ points: [(CGFloat, CGFloat)], isClosed: Bool = true) -> Path {
        Path { path in
            path.addLines(points.map { CGPoint(x: $0.0, y: $0.1) })
            if isClosed { path.closeSubpath() }
        }
    }

    /// Plamen, který vlaje dozadu z bodu `x`.
    private static func flame(_ context: GraphicsContext, x: CGFloat, length: CGFloat, width: CGFloat, _ flicker: Double, _ colors: [Color]) {
        for (index, color) in colors.enumerated() {
            let share = 1 - CGFloat(index) * 0.3
            let long = length * share * (1 + 0.16 * flicker), half = width / 2 * share
            let tongue = Path { path in
                path.move(to: CGPoint(x: x, y: -half))
                path.addQuadCurve(to: CGPoint(x: x - long, y: half * 0.5 * flicker), control: CGPoint(x: x - long * 0.45, y: -half * 1.25))
                path.addQuadCurve(to: CGPoint(x: x, y: half), control: CGPoint(x: x - long * 0.45, y: half * 1.25))
                path.addArc(center: CGPoint(x: x, y: 0), radius: half, startAngle: .degrees(90), endAngle: .degrees(-90), clockwise: true)
            }
            if index == 0 { context.stroke(tongue, with: .color(ink), style: line(4)) }
            context.fill(tongue, with: .color(color))
        }
    }

    private static let fire = [Color(hex: 0xE2452C), Color(hex: 0xFF9A2E), Color(hex: 0xFFE98A)]
    private static let plasma = [Color(hex: 0x7C5CFF), Color(hex: 0x3DF5FF), .white]

    static func arrow(_ context: GraphicsContext, isBurning: Bool, _ flicker: Double) {
        if isBurning { flame(context, x: 32, length: 44, width: 19, flicker, fire) }
        let shaft = path([(-32, 0), (24, 0)], isClosed: false)
        context.stroke(shaft, with: .color(ink), style: line(8))
        context.stroke(shaft, with: .color(Color(hex: 0xC98B4A)), style: line(4))
        for side in [-1.0, 1.0] {
            let feather = path([(-20, 0), (-28, side * 10), (-43, side * 10), (-34, 0)])
            context.stroke(feather, with: .color(ink), style: line(4))
            context.fill(feather, with: .color(Color(hex: side < 0 ? 0xFF6B5E : 0xC9203A)))
        }
        let head = path([(21, -9), (42, 0), (21, 9), (26, 0)])
        context.stroke(head, with: .color(ink), style: line(5))
        context.fill(head, with: .color(Color(hex: 0xE3E9F2)))
    }

    static func laser(_ context: GraphicsContext, isPink: Bool) {
        let beam = path([(-30, 0), (30, 0)], isClosed: false)
        let color = Color(hex: isPink ? 0xFF4FD8 : 0x3DF5FF)
        context.stroke(beam, with: .color(color.opacity(0.3)), style: line(22))
        context.stroke(beam, with: .color(color), style: line(11))
        context.stroke(beam, with: .color(.white), style: line(4.5))
    }

    static func boulder(_ context: GraphicsContext, _ flicker: Double, turn: Double) {
        flame(context, x: 4, length: 78, width: 52, flicker, fire)
        var rock = context
        rock.rotate(by: .radians(turn))
        let radii: [CGFloat] = [22, 25, 21, 24, 20, 25, 22, 24]
        let shape = path(radii.enumerated().map { index, radius in
            let angle = CGFloat(index) / CGFloat(radii.count) * 2 * .pi
            return (cos(angle) * radius, sin(angle) * radius)
        })
        rock.stroke(shape, with: .color(ink), style: line(6))
        rock.fill(shape, with: .linearGradient(
            Gradient(colors: [Color(hex: 0xA79FB4), Color(hex: 0x5C5470)]), startPoint: CGPoint(x: -12, y: -20), endPoint: CGPoint(x: 12, y: 20)
        ))
        for (x, y, size) in [(-7.0, -6.0, 9.0), (8, 5, 7), (3, -13, 5), (-9, 9, 5)] {
            rock.fill(Path(ellipseIn: CGRect(x: x - size / 2, y: y - size / 2, width: size, height: size)), with: .color(ink.opacity(0.45)))
        }
    }

    static func rocket(_ context: GraphicsContext, _ flicker: Double) {
        flame(context, x: -26, length: 48, width: 24, flicker, plasma)
        for side in [-1.0, 1.0] {
            let fin = path([(-10, side * 9), (-34, side * 25), (-29, side * 7)])
            context.stroke(fin, with: .color(ink), style: line(6))
            context.fill(fin, with: .color(Color(hex: 0xFF4FD8)))
        }
        let body = Path { path in
            path.move(to: CGPoint(x: -30, y: -13))
            path.addQuadCurve(to: CGPoint(x: 42, y: 0), control: CGPoint(x: 20, y: -19))
            path.addQuadCurve(to: CGPoint(x: -30, y: 13), control: CGPoint(x: 20, y: 19))
            path.closeSubpath()
        }
        context.stroke(body, with: .color(ink), style: line(6))
        context.fill(body, with: .linearGradient(
            Gradient(colors: [.white, Color(hex: 0xA3ADD2)]), startPoint: CGPoint(x: 0, y: -14), endPoint: CGPoint(x: 0, y: 14)
        ))
        var nose = context
        nose.clip(to: Path(CGRect(x: 20, y: -20, width: 40, height: 40)))
        nose.fill(body, with: .color(Color(hex: 0xFF4FD8)))
        let window = Path(ellipseIn: CGRect(x: -4, y: -7, width: 14, height: 14))
        context.fill(window, with: .color(Color(hex: 0x3DF5FF)))
        context.stroke(window, with: .color(ink), style: line(3.5))
    }

    static func clock(_ context: GraphicsContext, _ time: Double) {
        let face = Path(ellipseIn: CGRect(x: -27, y: -27, width: 54, height: 54))
        context.stroke(face, with: .color(ink), style: line(17))
        context.stroke(face, with: .color(Color(hex: 0xF2B632)), style: line(9))
        context.fill(face, with: .color(Color(hex: 0xFFF6DF)))
        for hour in 0..<12 {
            let angle = Double(hour) * .pi / 6, inner: CGFloat = hour.isMultiple(of: 3) ? 15 : 19
            context.stroke(
                path([(cos(angle) * inner, sin(angle) * inner), (cos(angle) * 22, sin(angle) * 22)], isClosed: false),
                with: .color(ink), style: line(hour.isMultiple(of: 3) ? 3.5 : 2)
            )
        }
        // Ručičky se v tunelu zblázní.
        for (speed, length, width) in [(9.0, 17.0, 3.5), (2.2, 11.0, 5.0)] {
            context.stroke(path([(0, 0), (cos(time * speed) * length, sin(time * speed) * length)], isClosed: false), with: .color(ink), style: line(width))
        }
    }

    static func coin(_ context: GraphicsContext) {
        let edge = Path(ellipseIn: CGRect(x: -20, y: -20, width: 40, height: 40))
        context.stroke(edge, with: .color(ink), style: line(7))
        context.fill(edge, with: .color(Color(hex: 0xF2B632)))
        context.fill(Path(ellipseIn: CGRect(x: -13, y: -13, width: 26, height: 26)), with: .color(Color(hex: 0xFFE68A)))
        context.draw(Text("Kč").font(.system(size: 14, weight: .black, design: .rounded)).foregroundStyle(Color(hex: 0x7A4700)), at: .zero)
    }
}
