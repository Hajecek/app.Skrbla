//
//  TimeMachine.swift
//  Skrbla
//
//  Stroj času: obruč napůl z mosazi a napůl z neonu, uprostřed vír a pod ním letopočet.
//

import SwiftUI

struct TimeMachine: View {
    /// Průměr obruče.
    let size: CGFloat
    let time: Double
    /// Otáčky víru a ozubených kol.
    let spin: Double
    /// 0 v klidu, 1 když se přetěžuje.
    let energy: Double
    let year: Int

    private let canvas: CGFloat = 400

    var body: some View {
        ZStack {
            halo
            gears
            vortex
            ring
            clamps
            display.offset(y: 232)
        }
        .frame(width: canvas, height: canvas)
        .scaleEffect(size / canvas)
        .frame(width: size, height: size)
    }

    private var halo: some View {
        Circle()
            .fill(RadialGradient(
                colors: [Color(hex: 0x7C5CFF).opacity(0.55 + 0.45 * energy), Color(hex: 0x3DF5FF).opacity(0.16 + 0.3 * energy), .clear],
                center: .center, startRadius: 120, endRadius: 330 + 60 * energy
            ))
            .frame(width: 800, height: 800)
    }

    private var vortex: some View {
        Circle()
            .fill(Color(hex: 0x0D0730))
            .colorEffect(ShaderLibrary.timeVortex(
                .boundingRect, .float(time), .float(spin.truncatingRemainder(dividingBy: 1)), .float(energy)
            ))
            .frame(width: 318, height: 318)
    }

    private var ring: some View {
        ZStack {
            Circle().strokeBorder(Machine.ink, lineWidth: 62).frame(width: 412, height: 412)
            // Levá polovina je z minulosti, pravá z budoucnosti.
            Circle().inset(by: 25).trim(from: 0.25, to: 0.75).stroke(Machine.brass, lineWidth: 46).frame(width: 412, height: 412)
            Circle().inset(by: 25).trim(from: -0.001, to: 0.25).stroke(Machine.shell, lineWidth: 46).frame(width: 412, height: 412)
            Circle().inset(by: 25).trim(from: 0.75, to: 1).stroke(Machine.shell, lineWidth: 46).frame(width: 412, height: 412)
            Circle().inset(by: 9).trim(from: 0.25, to: 0.75).stroke(.white.opacity(0.4), lineWidth: 5).frame(width: 412, height: 412)
            ticks
            lights
            Circle().strokeBorder(Color(hex: 0x3DF5FF).opacity(0.55 + 0.45 * energy), lineWidth: 6)
                .frame(width: 326, height: 326)
                .shadow(color: Color(hex: 0x3DF5FF), radius: 10 + 20 * energy)
        }
    }

    /// Rysky ciferníku obíhají proti víru.
    private var ticks: some View {
        ForEach(0..<24, id: \.self) { index in
            let turn = Double(index) / 24 - spin * 0.25
            let isLeft = sin(turn * 2 * .pi) > 0
            Capsule()
                .fill(isLeft ? Color(hex: 0x6B3E08) : Color(hex: 0x5B64A8))
                .frame(width: index.isMultiple(of: 6) ? 10 : 5, height: index.isMultiple(of: 6) ? 30 : 18)
                .offset(y: -181)
                .rotationEffect(.degrees(turn * 360 + 180))
        }
    }

    private var lights: some View {
        ForEach(0..<8, id: \.self) { index in
            let isLit = Int(time * (4 + 14 * energy)) % 8 == index || energy > 0.85
            Circle()
                .fill(isLit ? Color(hex: 0xFFF6C2) : Color(hex: 0x7A5A2A))
                .stroke(Machine.ink, lineWidth: 5)
                .frame(width: 24, height: 24)
                .shadow(color: isLit ? Color(hex: 0xFFD75E) : .clear, radius: 14)
                .offset(y: -181)
                .rotationEffect(.degrees(Double(index) * 45 + 22.5))
        }
    }

    private var gears: some View {
        ZStack {
            gear(teeth: 12, size: 150, turn: spin * 120).offset(x: -188, y: 96)
            gear(teeth: 9, size: 104, turn: -spin * 160 + 14).offset(x: -214, y: -34)
            // Naproti svítící cívky.
            ForEach([-52.0, 30, 112], id: \.self) { y in
                Capsule()
                    .fill(Machine.shell)
                    .stroke(Machine.ink, lineWidth: 8)
                    .frame(width: 92, height: 50)
                    .overlay {
                        Capsule().fill(Color(hex: 0xFF4FD8)).frame(width: 44, height: 12).offset(x: 14)
                            .shadow(color: Color(hex: 0xFF4FD8), radius: 8 + 12 * energy)
                    }
                    .offset(x: 206 - abs(y - 30) * 0.16, y: y)
            }
        }
    }

    private func gear(teeth: Int, size: CGFloat, turn: Double) -> some View {
        ZStack {
            Gear(teeth: teeth).fill(Machine.brass)
            Gear(teeth: teeth).stroke(Machine.ink, style: StrokeStyle(lineWidth: 8, lineJoin: .round))
            Circle().fill(Color(hex: 0x6B3E08)).stroke(Machine.ink, lineWidth: 7).padding(size * 0.34)
        }
        .frame(width: size, height: size)
        .rotationEffect(.degrees(turn))
    }

    /// Svorky drží obě poloviny pohromadě.
    private var clamps: some View {
        ForEach([-1.0, 1.0], id: \.self) { side in
            RoundedRectangle(cornerRadius: 14)
                .fill(LinearGradient(colors: [Color(hex: 0x8B95B8), Color(hex: 0x464E74)], startPoint: .top, endPoint: .bottom))
                .stroke(Machine.ink, lineWidth: 9)
                .frame(width: 66, height: 68)
                .overlay { Circle().fill(Machine.ink).frame(width: 20, height: 20) }
                .offset(y: side * 181)
        }
    }

    private var display: some View {
        Text(String(year))
            .font(.system(size: 62, weight: .heavy, design: .monospaced))
            .foregroundStyle(Color(hex: 0xFFB43D))
            .shadow(color: Color(hex: 0xFF8A00), radius: 12)
            .frame(width: 214, height: 82)
            .background(Color(hex: 0x1A0E05), in: RoundedRectangle(cornerRadius: 20))
            .overlay { RoundedRectangle(cornerRadius: 20).strokeBorder(Color(hex: 0x8B95B8), lineWidth: 7) }
            .padding(5)
            .background(Machine.ink, in: RoundedRectangle(cornerRadius: 25))
    }
}

private enum Machine {
    static let ink = Color(hex: 0x1E1931)
    static let brass = LinearGradient(
        colors: [Color(hex: 0xFFDB7D), Color(hex: 0xD18A26), Color(hex: 0x8C4F12)], startPoint: .topLeading, endPoint: .bottomTrailing
    )
    static let shell = LinearGradient(
        colors: [.white, Color(hex: 0xD5DCF2), Color(hex: 0x8F99C4)], startPoint: .topLeading, endPoint: .bottomTrailing
    )
}

private struct Gear: Shape {
    let teeth: Int

    func path(in rect: CGRect) -> Path {
        let outer = rect.width / 2, inner = outer * 0.78
        let step = 2 * CGFloat.pi / CGFloat(teeth)
        return Path { path in
            for tooth in 0..<teeth {
                let start = CGFloat(tooth) * step
                for (share, radius) in [(0.0, inner), (0.14, outer), (0.42, outer), (0.56, inner)] {
                    let angle = start + step * CGFloat(share)
                    let point = CGPoint(x: rect.midX + cos(angle) * radius, y: rect.midY + sin(angle) * radius)
                    if tooth == 0, share == 0 { path.move(to: point) } else { path.addLine(to: point) }
                }
            }
            path.closeSubpath()
        }
    }
}

#Preview {
    TimelineView(.animation) { timeline in
        let time = timeline.date.timeIntervalSinceReferenceDate
        TimeMachine(size: 220, time: time.truncatingRemainder(dividingBy: 1000), spin: time * 0.2, energy: 0.2, year: 2026)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(.black)
}
