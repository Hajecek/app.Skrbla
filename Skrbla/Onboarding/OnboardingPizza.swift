//
//  OnboardingPizza.swift
//  Skrbla
//
//  Pizza, která projde celým úvodem. Skládá se ze dvou půlek, ať se dá roztrhnout,
//  a mezi nimi se natahují sýrové nitky.
//

import SwiftUI

private let ink = Color(hex: 0x1E1931)

struct PizzaView: View, Animatable {
    let size: CGFloat
    /// Jak daleko jsou půlky od sebe.
    var gap: CGFloat = 0
    /// O kolik se roztržené půlky pootočí, ve stupních.
    var lean = 0.0

    var animatableData: AnimatablePair<CGFloat, Double> {
        get { AnimatablePair(gap, lean) }
        set { (gap, lean) = (newValue.first, newValue.second) }
    }

    var body: some View {
        let isTorn = gap > 0.5
        ZStack {
            CheeseStrings(gap: gap, scale: size / 200)
            ForEach([-1.0, 1.0], id: \.self) { side in
                PizzaHalf(side: side, isTorn: isTorn)
                    .equatable()
                    .frame(width: size, height: size)
                    .rotationEffect(.degrees(side * lean))
                    .offset(x: side * gap / 2)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Nitky sýra mezi půlkami. Čím dál jsou, tím je nitka tenčí, až praskne.
private struct CheeseStrings: View {
    let gap: CGFloat
    let scale: CGFloat

    /// Kdy která nitka praskne.
    private static let strings: [(y: CGFloat, limit: CGFloat, width: CGFloat)] = [
        (-54, 66, 12), (-24, 104, 15), (12, 84, 17), (44, 122, 12), (64, 58, 9)
    ]

    var body: some View {
        Canvas { context, size in
            guard gap > 0.5 else { return }
            context.translateBy(x: size.width / 2, y: size.height / 2)
            context.scaleBy(x: scale, y: scale)
            let half = gap / scale / 2 + 5
            for string in Self.strings {
                let pull = gap / scale / string.limit
                // Prasklá nitka se stáhne ke kraji a visí.
                let reach = pull < 1 ? half : max(0, 26 - (pull - 1) * 60)
                guard reach > 1 else { continue }
                let thin = string.width * (pull < 1 ? 1 - 0.86 * pull : 0.12), sag = 5 + 12 * min(1, pull)
                for side in pull < 1 ? [0.0] : [-1.0, 1.0] {
                    var path = Path()
                    if side == 0 {
                        path.move(to: CGPoint(x: -half, y: string.y - string.width / 2))
                        path.addQuadCurve(to: CGPoint(x: half, y: string.y - string.width / 2), control: CGPoint(x: 0, y: string.y + sag - thin))
                        path.addLine(to: CGPoint(x: half, y: string.y + string.width / 2))
                        path.addQuadCurve(to: CGPoint(x: -half, y: string.y + string.width / 2), control: CGPoint(x: 0, y: string.y + sag + thin))
                    } else {
                        path.move(to: CGPoint(x: side * half, y: string.y - string.width / 2))
                        path.addQuadCurve(
                            to: CGPoint(x: side * (half - reach), y: string.y + 16), control: CGPoint(x: side * (half - reach * 0.7), y: string.y - 2)
                        )
                        path.addQuadCurve(
                            to: CGPoint(x: side * half, y: string.y + string.width / 2), control: CGPoint(x: side * (half - reach * 0.4), y: string.y + 14)
                        )
                    }
                    path.closeSubpath()
                    context.fill(path, with: .color(Color(hex: 0xFFD566)))
                    context.stroke(path, with: .color(ink), style: StrokeStyle(lineWidth: 2.4, lineJoin: .round))
                }
            }
        }
        .frame(width: 200 * scale + gap, height: 200 * scale)
    }
}

/// Půlka pizzy v plátně 200 × 200 s počátkem uprostřed celé pizzy.
private struct PizzaHalf: View, Equatable {
    /// -1 levá, 1 pravá.
    let side: Double
    /// Roztržená má na řezu obrys, u celé by byl vidět šev.
    let isTorn: Bool

    var body: some View {
        Canvas { context, size in
            context.scaleBy(x: size.width / 200, y: size.height / 200)
            context.translateBy(x: 100, y: 100)
            var half = context
            // Půlky celé pizzy se o vlásek překrývají, jinak by mezi nimi prosvítalo pozadí.
            let overlap: CGFloat = isTorn ? 0 : 0.6
            half.clip(to: Path(CGRect(x: side < 0 ? -110 : -overlap, y: -110, width: 110 + overlap, height: 220)))
            draw(in: half)
            if isTorn {
                var edge = Path()
                edge.move(to: CGPoint(x: side, y: -95))
                edge.addLine(to: CGPoint(x: side, y: 95))
                context.stroke(edge, with: .color(ink), style: StrokeStyle(lineWidth: 5, lineCap: .round))
            }
        }
    }

    private func draw(in context: GraphicsContext) {
        let crust = ring(95, wave: 1.5, count: 7)
        context.fill(crust, with: .linearGradient(
            Gradient(colors: [Color(hex: 0xFFCE78), Color(hex: 0xD98C34)]),
            startPoint: CGPoint(x: -40, y: -95), endPoint: CGPoint(x: 40, y: 95)
        ))
        // Připečená místa na okraji.
        for (angle, length) in [(20.0, 15.0), (66, 9), (128, 17), (171, 8), (212, 14), (258, 10), (305, 18), (342, 8)] {
            let center = point(angle, 88)
            var spot = context
            spot.translateBy(x: center.x, y: center.y)
            spot.rotate(by: .degrees(angle + 90))
            spot.fill(Path(ellipseIn: CGRect(x: -length / 2, y: -3.2, width: length, height: 6.4)), with: .color(Color(hex: 0xB4651E).opacity(0.75)))
        }
        context.stroke(
            Path { $0.addArc(center: .zero, radius: 88, startAngle: .degrees(196), endAngle: .degrees(286), clockwise: false) },
            with: .color(Color(hex: 0xFFEBBE).opacity(0.85)), style: StrokeStyle(lineWidth: 4.5, lineCap: .round)
        )
        context.stroke(crust, with: .color(ink), lineWidth: 5)

        let sauce = ring(78, wave: 1.8, count: 9)
        context.fill(sauce, with: .color(Color(hex: 0xD63A26)))
        context.stroke(sauce, with: .color(Color(hex: 0x9E2517)), lineWidth: 2.4)
        context.fill(ring(72, wave: 3.4, count: 8), with: .radialGradient(
            Gradient(colors: [Color(hex: 0xFFE08A), Color(hex: 0xFFC94F)]), center: CGPoint(x: -14, y: -18), startRadius: 6, endRadius: 84
        ))
        for (x, y, width, height) in [(-46.0, -26.0, 26.0, 15.0), (-20, 44, 30, 14), (28, -44, 24, 13), (42, 18, 22, 15), (-52, 24, 15, 10), (12, 8, 18, 10)] {
            context.fill(
                Path(ellipseIn: CGRect(x: x - width / 2, y: y - height / 2, width: width, height: height)), with: .color(Color(hex: 0xFFF0B8).opacity(0.85))
            )
        }
        // Naříznutá je na osminy, právě podle nich se trhá.
        for angle in stride(from: 0.0, to: 180, by: 45) {
            context.stroke(
                Path { path in
                    path.move(to: point(angle, 76))
                    path.addLine(to: point(angle + 180, 76))
                },
                with: .color(Color(hex: 0xC5802A).opacity(0.55)), lineWidth: 2.2
            )
        }

        for (x, y) in [(-32.0, -50.0), (-55, -4), (-26, 22), (-40, 52), (-20, -14), (33, -20), (55, 6), (24, 34), (46, 46), (20, -56)] {
            salami(context, CGPoint(x: x, y: y))
        }
        for (x, y, angle) in [(-52.0, -34.0, 30.0), (-14, 60, -24), (-10, -40, 74), (52, -38, -36), (16, 8, 20), (30, 64, 58)] {
            basil(context, CGPoint(x: x, y: y), angle: angle)
        }
        for (x, y) in [(-62.0, 34.0), (-42, 14), (58, 28), (40, -58), (12, -26)] {
            let olive = Path(ellipseIn: CGRect(x: x - 5.4, y: y - 5.4, width: 10.8, height: 10.8))
            context.stroke(olive, with: .color(ink), lineWidth: 6.4)
            context.stroke(olive, with: .color(Color(hex: 0x57506E)), lineWidth: 2.6)
        }
    }

    private func salami(_ context: GraphicsContext, _ center: CGPoint) {
        func disc(_ radius: CGFloat) -> Path {
            Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
        }
        context.fill(disc(12.4), with: .color(Color(hex: 0xB92E22)))
        context.fill(disc(9.6), with: .color(Color(hex: 0xE0503D)))
        for (x, y) in [(-3.0, -4.0), (4, -1), (-2, 4), (3.6, 5)] {
            context.fill(
                Path(ellipseIn: CGRect(x: center.x + x - 1.3, y: center.y + y - 1.3, width: 2.6, height: 2.6)), with: .color(Color(hex: 0xFFB59E))
            )
        }
        context.stroke(disc(12.4), with: .color(ink), lineWidth: 2.8)
    }

    private func basil(_ context: GraphicsContext, _ center: CGPoint, angle: Double) {
        var leaf = context
        leaf.translateBy(x: center.x, y: center.y)
        leaf.rotate(by: .degrees(angle))
        let shape = Path { path in
            path.move(to: CGPoint(x: -12, y: 0))
            path.addQuadCurve(to: CGPoint(x: 12, y: 0), control: CGPoint(x: 0, y: -13))
            path.addQuadCurve(to: CGPoint(x: -12, y: 0), control: CGPoint(x: 0, y: 13))
        }
        leaf.fill(shape, with: .color(Color(hex: 0x52BC3E)))
        leaf.stroke(Path { path in
            path.move(to: CGPoint(x: -8, y: 0))
            path.addLine(to: CGPoint(x: 8, y: 0))
        }, with: .color(Color(hex: 0x2C7A22)), lineWidth: 1.6)
        leaf.stroke(shape, with: .color(ink), style: StrokeStyle(lineWidth: 2.4, lineJoin: .round))
    }

    private func point(_ angle: Double, _ radius: Double) -> CGPoint {
        CGPoint(x: cos(angle * .pi / 180 + .pi / 2) * radius, y: sin(angle * .pi / 180 + .pi / 2) * radius)
    }

    /// Ručně válený kruh.
    private func ring(_ radius: Double, wave: Double, count: Double) -> Path {
        Path { path in
            path.addLines((0..<90).map { step in
                let angle = Double(step) * .pi / 45
                let reach = radius + wave * sin(angle * count) + wave * 0.6 * sin(angle * (count + 6) + 1)
                return CGPoint(x: cos(angle) * reach, y: sin(angle) * reach)
            })
            path.closeSubpath()
        }
    }
}

#Preview {
    VStack(spacing: 30) {
        PizzaView(size: 220)
        PizzaView(size: 220, gap: 40, lean: 3)
        PizzaView(size: 180, gap: 96, lean: 6)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(Color(hex: 0xFF8A45))
}
