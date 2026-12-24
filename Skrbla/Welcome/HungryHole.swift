//
//  HungryHole.swift
//  Skrbla
//
//  Hladová díra, tunel času přes celou obrazovku a barevné stopy za maskoty.
//

import SwiftUI

/// Příprava scény, dokud maskot ještě stojí na úvodní obrazovce.
enum WelcomeWarmUp {
    private static let doneKey = "Skrbla.welcomeWarmUp"
    /// Po instalaci a aktualizaci si grafika všechno chystá napoprvé, potom už to má uložené.
    private static let version: String = {
        let info = Bundle.main.infoDictionary
        let app = ["CFBundleShortVersionString", "CFBundleVersion"].map { info?[$0] as? String ?? "" }
        // Stejné číslo verze může mít víc sestavení, pozná se podle data souboru.
        let built = try? Bundle.main.executableURL?.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
        return (app + [ProcessInfo.processInfo.operatingSystemVersionString, built.map { "\(Int($0.timeIntervalSince1970))" } ?? ""])
            .joined(separator: " ")
    }()

    /// První spuštění tohohle sestavení, scéna se za úvodem nakreslí nanečisto.
    static let isNeeded = UserDefaults.standard.string(forKey: doneKey) != version

    static func run() async {
        // Efekty se jinak překládají až při prvním použití a obraz by se zasekl.
        let area = Shader.Argument.boundingRect, zero = Shader.Argument.float(0)
        let effects: [(Shader, Shader.UsageType)] = [
            (ShaderLibrary.hungryHole(area, zero, zero, zero, zero), .colorEffect),
            (ShaderLibrary.holePull(.float2(0, 0), zero, zero, zero), .layerEffect),
            (ShaderLibrary.timeTunnel(area, .float2(0, 0), zero, zero, zero), .colorEffect)
        ]
        // Když se příprava nepovede, efekt se přeloží při použití.
        for (shader, use) in effects { try? await shader.compile(as: use) }
        guard isNeeded else { return }
        // Grafika nedá vědět, kdy s kresbou nanečisto skončí.
        try? await Task.sleep(for: .milliseconds(700))
        UserDefaults.standard.set(version, forKey: doneKey)
    }
}

struct HungryHole: View {
    let hole: WelcomeFrame.Hole
    let time: Double

    var body: some View {
        // Kolem díry víří ramena, plátno je proto větší.
        Rectangle()
            .fill(.white)
            .frame(width: hole.radius * 3.6, height: hole.radius * 3.6)
            .colorEffect(ShaderLibrary.hungryHole(
                .boundingRect, .float(time), .float(hole.spin.truncatingRemainder(dividingBy: 1)),
                .float(hole.wobble), .float(hole.hunger)
            ))
            .scaleEffect(hole.stretch)
            .opacity(hole.opacity)
            .position(hole.center)
            .allowsHitTesting(false)
    }
}

struct TimeTunnel: View {
    let tunnel: WelcomeFrame.Tunnel
    let time: Double

    var body: some View {
        Rectangle()
            .fill(.white)
            .colorEffect(ShaderLibrary.timeTunnel(
                .boundingRect, .float2(tunnel.center), .float(tunnel.radius), .float(time), .float(tunnel.split)
            ))
            .allowsHitTesting(false)
    }
}

/// Letopočet, který v tunelu proletí kolem kamery.
struct TunnelYear: View {
    let year: WelcomeFrame.Year

    var body: some View {
        Text(String(year.year))
            .font(.system(size: 64, weight: .black, design: .monospaced))
            .foregroundStyle(year.year < 1950 ? Color(hex: 0xFFD75E) : Color(hex: 0x9BF4FF))
            .shadow(color: Color(hex: 0x1E1931), radius: 0, x: 3, y: 4)
            .fixedSize()
            .scaleEffect(year.scale)
            .opacity(year.opacity)
            .position(year.center)
            .allowsHitTesting(false)
    }
}

/// Zužující se šmouhy, které za sebou nechají vyplivnutí maskoti.
struct TrailLayer: View {
    let trails: [WelcomeFrame.Trail]

    var body: some View {
        Canvas { context, _ in
            for trail in trails {
                var layer = context
                layer.opacity = trail.opacity
                let isKnight = trail.side == .knight
                let colors = isKnight
                    ? [Color(hex: 0xFFF1B8), Color(hex: 0xFFB43D), Color(hex: 0xE2552C)]
                    : [Color.white, Color(hex: 0x3DF5FF), Color(hex: 0xFF4FD8)]
                layer.stroke(
                    Self.ribbon(trail, 1), with: .color(Color(hex: 0x1E1931)), style: StrokeStyle(lineWidth: 6, lineJoin: .round)
                )
                for (color, share) in zip(colors.reversed(), [1.0, 0.66, 0.3]) {
                    layer.fill(Self.ribbon(trail, share), with: .color(color))
                }
            }
        }
        .allowsHitTesting(false)
    }

    /// Stuha od maskota ke špičce, `share` je díl plné šířky.
    private static func ribbon(_ trail: WelcomeFrame.Trail, _ share: CGFloat) -> Path {
        let points = trail.points
        var left: [CGPoint] = [], right: [CGPoint] = []
        for index in points.indices {
            let before = points[max(0, index - 1)], after = points[min(points.count - 1, index + 1)]
            let dx = after.x - before.x, dy = after.y - before.y
            let length = max(0.01, hypot(dx, dy))
            let thin = 1 - CGFloat(index) / CGFloat(max(1, points.count - 1))
            let half = trail.width / 2 * share * thin
            left.append(CGPoint(x: points[index].x - dy / length * half, y: points[index].y + dx / length * half))
            right.append(CGPoint(x: points[index].x + dy / length * half, y: points[index].y - dx / length * half))
        }
        return Path { path in
            path.addLines(left + right.reversed())
            path.closeSubpath()
        }
    }
}
