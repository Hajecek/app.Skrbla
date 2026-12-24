//
//  Worlds.swift
//  Skrbla
//
//  Pozadí uvítací scény: středověk za soumraku a neonové město. Obě se kreslí přes celou šířku,
//  hranice mezi nimi se posouvá podle toho, kdo zrovna přetahuje.
//

import SwiftUI

/// Náhoda, která při každém kreslení vyjde stejně.
private func pick(_ index: Int, _ salt: Double) -> Double {
    let value = sin(Double(index) * 127.1 + salt * 311.7) * 43758.5453
    return value - value.rounded(.down)
}

// MARK: - Středověk

struct MedievalWorld: View {
    /// Kde je podlaha, na které maskoti stojí.
    let floor: CGFloat
    let time: Double

    var body: some View {
        ZStack {
            MedievalScenery(floor: floor).equatable()
            Canvas { context, size in
                drawBirds(context, size)
                drawBanners(context, size)
                drawTorches(context, size)
            }
        }
    }

    private func drawBirds(_ context: GraphicsContext, _ size: CGSize) {
        for index in 0..<4 {
            let speed = 12 + pick(index, 1) * 10
            let span = Double(size.width) + 80
            let x = (pick(index, 2) * span + time * speed).truncatingRemainder(dividingBy: span) - 40
            let y = floor * (0.2 + 0.24 * pick(index, 3)) + sin(time * 0.8 + Double(index)) * 6
            let flap = sin(time * 9 + Double(index) * 2) * 4
            var bird = Path()
            bird.move(to: CGPoint(x: x - 8, y: y - flap))
            bird.addQuadCurve(to: CGPoint(x: x, y: y), control: CGPoint(x: x - 4, y: y - 4 - flap * 0.4))
            bird.addQuadCurve(to: CGPoint(x: x + 8, y: y - flap), control: CGPoint(x: x + 4, y: y - 4 - flap * 0.4))
            context.stroke(bird, with: .color(Color(hex: 0x2B1433).opacity(0.75)), style: StrokeStyle(lineWidth: 2, lineCap: .round))
        }
    }

    /// Praporce na věžích hradu.
    private func drawBanners(_ context: GraphicsContext, _ size: CGSize) {
        let unit = MedievalScenery.unit(floor)
        for (index, tower) in MedievalScenery.towers.enumerated() where tower.hasRoof {
            let x = tower.x * unit, y = floor - (MedievalScenery.base + tower.height + tower.width * 1.05) * unit
            var pole = Path()
            pole.move(to: CGPoint(x: x, y: y))
            pole.addLine(to: CGPoint(x: x, y: y - 26 * unit))
            context.stroke(pole, with: .color(Color(hex: 0x2B1433)), lineWidth: 1.6)
            let wave = { (share: Double) in sin(time * 5 + Double(index) * 1.7 - share * 4) * 3.2 * share * unit }
            var flag = Path()
            flag.move(to: CGPoint(x: x, y: y - 26 * unit))
            flag.addQuadCurve(to: CGPoint(x: x + 24 * unit, y: y - 19 * unit + wave(1)), control: CGPoint(x: x + 12 * unit, y: y - 27 * unit + wave(0.5)))
            flag.addQuadCurve(to: CGPoint(x: x, y: y - 12 * unit), control: CGPoint(x: x + 12 * unit, y: y - 12 * unit + wave(0.5)))
            context.fill(flag, with: .color(Color(hex: index.isMultiple(of: 2) ? 0xE5384A : 0xF2B632)))
        }
    }

    private func drawTorches(_ context: GraphicsContext, _ size: CGSize) {
        for (index, share) in [0.055, 0.40, 0.74].enumerated() {
            let x = size.width * share, top = floor - 58
            var pole = Path()
            pole.move(to: CGPoint(x: x, y: floor + 4))
            pole.addLine(to: CGPoint(x: x, y: top))
            context.stroke(pole, with: .color(Color(hex: 0x3A1D16)), style: StrokeStyle(lineWidth: 5, lineCap: .round))
            let flicker = 0.85 + 0.15 * sin(time * 13 + Double(index) * 4) * sin(time * 7.3 + Double(index))
            let glow = 46 * flicker
            context.fill(
                Path(ellipseIn: CGRect(x: x - glow, y: top - 10 - glow, width: glow * 2, height: glow * 2)),
                with: .radialGradient(
                    Gradient(colors: [Color(hex: 0xFFB347).opacity(0.5), .clear]),
                    center: CGPoint(x: x, y: top - 10), startRadius: 0, endRadius: glow
                )
            )
            for (scale, color) in [(1.0, 0xFF7A2E), (0.62, 0xFFD35C)] as [(Double, UInt32)] {
                let height = 24 * scale * flicker, width = 9 * scale
                let lean = sin(time * 6 + Double(index) * 2) * 3
                var flame = Path()
                flame.move(to: CGPoint(x: x, y: top + 3))
                flame.addQuadCurve(to: CGPoint(x: x + lean, y: top - height), control: CGPoint(x: x - width * 1.5, y: top - height * 0.35))
                flame.addQuadCurve(to: CGPoint(x: x, y: top + 3), control: CGPoint(x: x + width * 1.5, y: top - height * 0.35))
                context.fill(flame, with: .color(Color(hex: color)))
            }
        }
    }
}

/// Nehybná část, překreslí se jen se změnou velikosti.
private struct MedievalScenery: View, Equatable {
    let floor: CGFloat

    struct Tower {
        let x, width, height: CGFloat
        let hasRoof: Bool
    }

    /// Výška úpatí hradu nad podlahou.
    static let base: CGFloat = 74
    static let towers = [
        Tower(x: 26, width: 34, height: 120, hasRoof: true),
        Tower(x: 74, width: 58, height: 74, hasRoof: false),
        Tower(x: 118, width: 40, height: 158, hasRoof: true),
        Tower(x: 168, width: 66, height: 62, hasRoof: false),
        Tower(x: 212, width: 30, height: 104, hasRoof: true),
        Tower(x: 330, width: 26, height: 54, hasRoof: true)
    ]

    /// Hrad se zmenšuje s výškou scény, na podlaze stojí pořád.
    static func unit(_ floor: CGFloat) -> CGFloat { max(0.55, min(1.35, floor / 560)) }

    var body: some View {
        Canvas { context, size in
            let unit = Self.unit(floor)
            context.fill(
                Path(CGRect(origin: .zero, size: size)),
                with: .linearGradient(
                    Gradient(stops: [
                        .init(color: Color(hex: 0x2A1B4D), location: 0),
                        .init(color: Color(hex: 0x6E2F63), location: 0.36),
                        .init(color: Color(hex: 0xD9603F), location: 0.68),
                        .init(color: Color(hex: 0xFFC46B), location: 0.92)
                    ]),
                    startPoint: .zero, endPoint: CGPoint(x: 0, y: floor)
                )
            )
            drawStars(context, size)
            drawSun(context, size, unit)
            drawClouds(context, size)
            hills(context, size, height: 112 * unit, wave: 26, length: 0.021, phase: 0.6, color: 0x8C3B52)
            for tower in Self.towers { draw(tower, context, unit) }
            hills(context, size, height: 64 * unit, wave: 15, length: 0.03, phase: 2.2, color: 0x3D2347)
            drawTrees(context, size, unit)
            drawGround(context, size)
        }
    }

    private func drawStars(_ context: GraphicsContext, _ size: CGSize) {
        for index in 0..<34 {
            let point = CGPoint(x: pick(index, 4) * size.width, y: pick(index, 5) * floor * 0.34)
            let radius = 0.6 + pick(index, 6)
            context.fill(
                Path(ellipseIn: CGRect(x: point.x, y: point.y, width: radius * 2, height: radius * 2)),
                with: .color(Color(hex: 0xFFE9C7).opacity(0.3 + 0.5 * pick(index, 7)))
            )
        }
    }

    private func drawSun(_ context: GraphicsContext, _ size: CGSize, _ unit: CGFloat) {
        let center = CGPoint(x: size.width * 0.52, y: floor - 150 * unit)
        context.fill(
            Path(ellipseIn: CGRect(x: center.x - 190, y: center.y - 190, width: 380, height: 380)),
            with: .radialGradient(
                Gradient(colors: [Color(hex: 0xFFE3A1).opacity(0.75), Color(hex: 0xFFB55E).opacity(0.25), .clear]),
                center: center, startRadius: 20, endRadius: 190
            )
        )
        context.fill(
            Path(ellipseIn: CGRect(x: center.x - 42 * unit, y: center.y - 42 * unit, width: 84 * unit, height: 84 * unit)),
            with: .color(Color(hex: 0xFFF0C4))
        )
    }

    private func drawClouds(_ context: GraphicsContext, _ size: CGSize) {
        for index in 0..<5 {
            let x = pick(index, 8) * size.width, y = floor * (0.32 + 0.26 * pick(index, 9))
            let width = 90 + 90 * pick(index, 10)
            for part in 0..<3 {
                let offset = CGFloat(part) * width * 0.2
                context.fill(
                    Path(roundedRect: CGRect(x: x - width / 2 + offset, y: y + CGFloat(part) * 7, width: width * (1 - CGFloat(part) * 0.22), height: 7), cornerRadius: 3.5),
                    with: .color(Color(hex: 0xFFB08A).opacity(0.32))
                )
            }
        }
    }

    private func hills(
        _ context: GraphicsContext, _ size: CGSize,
        height: CGFloat, wave: CGFloat, length: CGFloat, phase: CGFloat, color: UInt32
    ) {
        var path = Path()
        path.move(to: CGPoint(x: 0, y: floor + 10))
        for x in stride(from: CGFloat(0), through: size.width + 8, by: 8) {
            path.addLine(to: CGPoint(x: x, y: floor - height - sin(x * length + phase) * wave - sin(x * length * 2.3 + phase) * wave * 0.35))
        }
        path.addLine(to: CGPoint(x: size.width + 8, y: floor + 10))
        path.closeSubpath()
        context.fill(path, with: .color(Color(hex: color)))
    }

    private func draw(_ tower: Tower, _ context: GraphicsContext, _ unit: CGFloat) {
        let stone = Color(hex: 0x4F2A55), light = Color(hex: 0x74406A)
        let bottom = floor - 40 * unit, top = floor - (Self.base + tower.height) * unit
        let left = (tower.x - tower.width / 2) * unit, width = tower.width * unit
        context.fill(Path(CGRect(x: left, y: top, width: width, height: bottom - top)), with: .color(stone))
        context.fill(Path(CGRect(x: left + width * 0.66, y: top, width: width * 0.34, height: bottom - top)), with: .color(light.opacity(0.7)))

        // Cimbuří.
        let teeth = max(3, Int(tower.width / 11))
        let step = (width + 6 * unit) / CGFloat(teeth * 2 - 1)
        for tooth in 0..<teeth {
            context.fill(
                Path(CGRect(x: left - 3 * unit + CGFloat(tooth * 2) * step, y: top - 7 * unit, width: step, height: 9 * unit)),
                with: .color(stone)
            )
        }
        if tower.hasRoof {
            var roof = Path()
            roof.move(to: CGPoint(x: left - 5 * unit, y: top - 5 * unit))
            roof.addLine(to: CGPoint(x: left + width / 2, y: top - tower.width * 1.08 * unit))
            roof.addLine(to: CGPoint(x: left + width + 5 * unit, y: top - 5 * unit))
            roof.closeSubpath()
            context.fill(roof, with: .color(Color(hex: 0x9E2B43)))
            var shade = Path()
            shade.move(to: CGPoint(x: left + width / 2, y: top - tower.width * 1.08 * unit))
            shade.addLine(to: CGPoint(x: left + width + 5 * unit, y: top - 5 * unit))
            shade.addLine(to: CGPoint(x: left + width * 0.62, y: top - 5 * unit))
            shade.closeSubpath()
            context.fill(shade, with: .color(Color(hex: 0xD24E50)))
        }
        // Rozsvícená okna.
        let rows = max(1, Int(tower.height / 46))
        for row in 0..<rows {
            let window = CGRect(x: left + width / 2 - 3.5 * unit, y: top + (14 + CGFloat(row) * 34) * unit, width: 7 * unit, height: 13 * unit)
            context.fill(Path(roundedRect: window, cornerRadius: 3.5 * unit), with: .color(Color(hex: 0xFFD98A)))
        }
    }

    private func drawTrees(_ context: GraphicsContext, _ size: CGSize, _ unit: CGFloat) {
        for index in 0..<Int(size.width / 26) {
            let x = (CGFloat(index) + pick(index, 11)) * 26
            let height = (24 + 26 * pick(index, 12)) * unit, bottom = floor - (24 + 14 * pick(index, 13)) * unit
            var tree = Path()
            tree.move(to: CGPoint(x: x, y: bottom - height))
            tree.addLine(to: CGPoint(x: x + height * 0.3, y: bottom))
            tree.addLine(to: CGPoint(x: x - height * 0.3, y: bottom))
            tree.closeSubpath()
            context.fill(tree, with: .color(Color(hex: 0x24183A)))
        }
    }

    private func drawGround(_ context: GraphicsContext, _ size: CGSize) {
        let top = floor - 30
        let ground = CGRect(x: 0, y: top, width: size.width, height: size.height - top)
        context.fill(Path(ground), with: .linearGradient(
            Gradient(colors: [Color(hex: 0x4E6B2F), Color(hex: 0x24391F)]),
            startPoint: CGPoint(x: 0, y: top), endPoint: CGPoint(x: 0, y: top + 90)
        ))
        for index in 0..<Int(size.width / 6) {
            let x = (CGFloat(index) + pick(index, 14)) * 6
            var blade = Path()
            blade.move(to: CGPoint(x: x, y: top + 2))
            blade.addLine(to: CGPoint(x: x + 2 - 4 * pick(index, 15), y: top - 3 - 5 * pick(index, 16)))
            context.stroke(blade, with: .color(Color(hex: 0x5D7D36)), lineWidth: 1.6)
        }
        for index in 0..<Int(size.width / 30) {
            let x = (CGFloat(index) + pick(index, 17)) * 30, y = top + 10 + 18 * pick(index, 18)
            let width = 14 + 10 * pick(index, 19)
            context.fill(
                Path(ellipseIn: CGRect(x: x, y: y, width: width, height: width * 0.42)),
                with: .color(Color(hex: 0x8A8F7C).opacity(0.5))
            )
        }
    }
}

// MARK: - Budoucnost

struct FutureWorld: View {
    let floor: CGFloat
    let time: Double

    var body: some View {
        ZStack {
            FutureScenery(floor: floor).equatable()
            Canvas { context, size in
                context.clip(to: Path(CGRect(origin: .zero, size: size)))
                drawTraffic(context, size)
                drawBeacons(context, size)
                drawGrid(context, size)
            }
        }
    }

    /// Létající auta ve třech hladinách, sudé jezdí opačně.
    private func drawTraffic(_ context: GraphicsContext, _ size: CGSize) {
        for index in 0..<11 {
            let lane = index % 3
            let direction: Double = lane == 1 ? -1 : 1
            let span = Double(size.width) + 160
            let travel = pick(index, 21) * span + time * (46 + 34 * pick(index, 22))
            let along = travel.truncatingRemainder(dividingBy: span) - 80
            let x = direction > 0 ? along : Double(size.width) - along
            let y = floor * (0.34 + 0.11 * Double(lane)) + sin(time + Double(index)) * 3
            let tail = CGRect(x: direction > 0 ? x - 34 : x, y: y - 1, width: 34, height: 2)
            let color = Color(hex: lane == 1 ? 0xFF4FD8 : 0x3DF5FF)
            context.fill(Path(tail), with: .linearGradient(
                Gradient(colors: [.clear, color.opacity(0.8)]),
                startPoint: CGPoint(x: direction > 0 ? tail.minX : tail.maxX, y: y), endPoint: CGPoint(x: x, y: y)
            ))
            context.fill(Path(roundedRect: CGRect(x: x - 7, y: y - 3, width: 14, height: 6), cornerRadius: 3), with: .color(Color(hex: 0x1B1446)))
            context.fill(Path(ellipseIn: CGRect(x: x + direction * 6 - 2, y: y - 2, width: 4, height: 4)), with: .color(.white))
        }
    }

    private func drawBeacons(_ context: GraphicsContext, _ size: CGSize) {
        for (index, tower) in FutureScenery.towers(size, floor).enumerated() where tower.hasMast {
            let isOn = sin(time * 3 + Double(index) * 1.9) > 0.2
            guard isOn else { continue }
            let point = CGPoint(x: tower.frame.midX, y: tower.frame.minY - 24)
            context.fill(
                Path(ellipseIn: CGRect(x: point.x - 9, y: point.y - 9, width: 18, height: 18)),
                with: .radialGradient(Gradient(colors: [Color(hex: 0xFF3B6B), .clear]), center: point, startRadius: 0, endRadius: 9)
            )
        }
    }

    /// Neonová mřížka ubíhá k divákovi.
    private func drawGrid(_ context: GraphicsContext, _ size: CGSize) {
        let top = floor - 30, depth = max(size.height - top, 60), center = size.width / 2
        for index in 0..<8 {
            let share = (Double(index) + (time * 0.5).truncatingRemainder(dividingBy: 1)) / 8
            let y = top + depth * share * share
            var line = Path()
            line.move(to: CGPoint(x: 0, y: y))
            line.addLine(to: CGPoint(x: size.width, y: y))
            context.stroke(line, with: .color(Color(hex: 0x3DF5FF).opacity(0.15 + 0.6 * share)), lineWidth: 1.4)
        }
        for index in -14...14 {
            var line = Path()
            line.move(to: CGPoint(x: center + CGFloat(index) * 22, y: top))
            line.addLine(to: CGPoint(x: center + CGFloat(index) * 90, y: top + depth))
            context.stroke(line, with: .color(Color(hex: 0xFF4FD8).opacity(0.45)), lineWidth: 1.2)
        }
        var edge = Path()
        edge.move(to: CGPoint(x: 0, y: top))
        edge.addLine(to: CGPoint(x: size.width, y: top))
        context.stroke(edge, with: .color(Color(hex: 0x3DF5FF).opacity(0.9)), lineWidth: 2)
    }
}

private struct FutureScenery: View, Equatable {
    let floor: CGFloat

    struct Tower {
        let frame: CGRect
        let isRound, hasMast: Bool
    }

    static func towers(_ size: CGSize, _ floor: CGFloat) -> [Tower] {
        let unit = max(0.55, min(1.35, floor / 560))
        var result: [Tower] = []
        var x: CGFloat = -14
        var index = 0
        while x < size.width {
            let width = (34 + 30 * pick(index, 31)) * unit
            // K pravému okraji město roste.
            let rise = 0.45 + 0.75 * min(x / max(size.width, 1), 1)
            let height = (120 + 130 * pick(index, 32)) * rise * unit
            result.append(Tower(
                frame: CGRect(x: x, y: floor - 30 - height, width: width, height: height),
                isRound: pick(index, 33) > 0.6, hasMast: pick(index, 34) > 0.45
            ))
            x += width + (3 + 9 * pick(index, 35)) * unit
            index += 1
        }
        return result
    }

    var body: some View {
        Canvas { context, size in
            context.fill(
                Path(CGRect(origin: .zero, size: size)),
                with: .linearGradient(
                    Gradient(stops: [
                        .init(color: Color(hex: 0x080A2B), location: 0),
                        .init(color: Color(hex: 0x27135F), location: 0.4),
                        .init(color: Color(hex: 0x8A2A93), location: 0.74),
                        .init(color: Color(hex: 0xFF6FB5), location: 0.96)
                    ]),
                    startPoint: .zero, endPoint: CGPoint(x: 0, y: floor)
                )
            )
            drawStars(context, size)
            drawPlanet(context, size)
            drawBackRow(context, size)
            for (index, tower) in Self.towers(size, floor).enumerated() { draw(tower, index, context) }
            context.fill(
                Path(CGRect(x: 0, y: floor - 30, width: size.width, height: size.height)),
                with: .linearGradient(
                    Gradient(colors: [Color(hex: 0x2A1258), Color(hex: 0x0B0726)]),
                    startPoint: CGPoint(x: 0, y: floor - 30), endPoint: CGPoint(x: 0, y: floor + 60)
                )
            )
        }
    }

    private func drawStars(_ context: GraphicsContext, _ size: CGSize) {
        for index in 0..<46 {
            let radius = 0.5 + 0.9 * pick(index, 41)
            context.fill(
                Path(ellipseIn: CGRect(x: pick(index, 42) * size.width, y: pick(index, 43) * floor * 0.5, width: radius * 2, height: radius * 2)),
                with: .color(.white.opacity(0.25 + 0.6 * pick(index, 44)))
            )
        }
    }

    /// Planeta s prstencem.
    private func drawPlanet(_ context: GraphicsContext, _ size: CGSize) {
        let radius: CGFloat = 40, center = CGPoint(x: size.width * 0.82, y: floor * 0.17)
        let ring = Path(ellipseIn: CGRect(x: -radius * 1.75, y: -radius * 0.42, width: radius * 3.5, height: radius * 0.84))
            .applying(CGAffineTransform(rotationAngle: -0.36).concatenating(CGAffineTransform(translationX: center.x, y: center.y)))
        context.stroke(ring, with: .color(Color(hex: 0x9BE8FF).opacity(0.7)), lineWidth: 3)
        context.fill(
            Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)),
            with: .linearGradient(
                Gradient(colors: [Color(hex: 0xFFC1EC), Color(hex: 0xB650E0), Color(hex: 0x3B1A86)]),
                startPoint: CGPoint(x: center.x - radius, y: center.y - radius), endPoint: CGPoint(x: center.x + radius, y: center.y + radius)
            )
        )
        // Přední půlka prstence leží přes planetu.
        var front = context
        front.clip(to: Path(CGRect(x: center.x - radius * 2, y: center.y, width: radius * 4, height: radius * 2)))
        front.stroke(ring, with: .color(Color(hex: 0x9BE8FF)), lineWidth: 3)
    }

    private func drawBackRow(_ context: GraphicsContext, _ size: CGSize) {
        for index in 0..<Int(size.width / 24) + 1 {
            let height = 90 + 120 * pick(index, 51)
            context.fill(
                Path(CGRect(x: CGFloat(index) * 24 - 6, y: floor - 30 - height, width: 21, height: height)),
                with: .color(Color(hex: 0x6A2490).opacity(0.55))
            )
        }
    }

    private func draw(_ tower: Tower, _ index: Int, _ context: GraphicsContext) {
        let frame = tower.frame
        let corner = tower.isRound ? frame.width / 2 : 4
        let shape = Path(roundedRect: frame, cornerRadii: RectangleCornerRadii(topLeading: corner, topTrailing: corner))
        context.fill(shape, with: .linearGradient(
            Gradient(colors: [Color(hex: 0x2C1C6E), Color(hex: 0x160C3F)]),
            startPoint: CGPoint(x: frame.midX, y: frame.minY), endPoint: CGPoint(x: frame.midX, y: frame.maxY)
        ))
        let neon = Color(hex: index.isMultiple(of: 2) ? 0x3DF5FF : 0xFF4FD8)
        context.stroke(shape, with: .color(neon.opacity(0.65)), lineWidth: 1.2)
        if tower.hasMast {
            var mast = Path()
            mast.move(to: CGPoint(x: frame.midX, y: frame.minY))
            mast.addLine(to: CGPoint(x: frame.midX, y: frame.minY - 24))
            context.stroke(mast, with: .color(Color(hex: 0x2C1C6E)), lineWidth: 2.4)
        }
        let columns = max(2, Int(frame.width / 10))
        let gap = frame.width / CGFloat(columns)
        var y = frame.minY + (tower.isRound ? frame.width * 0.45 : 9), row = 0
        while y < frame.maxY - 8 {
            for column in 0..<columns where pick(index * 97 + row * 13 + column, 52) > 0.45 {
                let window = CGRect(x: frame.minX + (CGFloat(column) + 0.5) * gap - 2, y: y, width: 4, height: 5)
                let warm = pick(index * 31 + row * 7 + column, 53) > 0.75
                context.fill(Path(window), with: .color(warm ? Color(hex: 0xFFE27A) : neon.opacity(0.75)))
            }
            y += 11
            row += 1
        }
    }
}

// MARK: - Hranice světů

/// Část obrazovky napravo od rozvlněné hranice.
struct WorldSeam: Shape {
    var x: CGFloat
    var time: Double

    func path(in rect: CGRect) -> Path {
        var path = WorldSeamLine(x: x, time: time).path(in: rect)
        path.addLine(to: CGPoint(x: rect.maxX + 400, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX + 400, y: rect.minY))
        path.closeSubpath()
        return path
    }
}

struct WorldSeamLine: Shape {
    var x: CGFloat
    var time: Double

    func path(in rect: CGRect) -> Path {
        Path { path in
            var y = rect.minY
            path.move(to: CGPoint(x: offset(y), y: y))
            while y < rect.maxY {
                y = min(y + 9, rect.maxY)
                path.addLine(to: CGPoint(x: offset(y), y: y))
            }
        }
    }

    private func offset(_ y: CGFloat) -> CGFloat {
        let wide = sin(y * 0.018 + time * 1.7) * 9 + sin(y * 0.043 - time * 2.6) * 5
        // Drobné trhání, ať to praská jako výboj.
        let spark = sin(y * 0.31 + time * 23) * sin(y * 0.11 - time * 9) * 3.4
        return x + wide + spark
    }
}
