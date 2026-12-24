//
//  DuelHUD.swift
//  Skrbla
//
//  Souboj jako z bojové hry: nahoře ukazatele sil s letopočty, přes scénu velké nápisy.
//

import SwiftUI

private let ink = Color(hex: 0x1E1931)

struct DuelBars: View {
    let bars: WelcomeFrame.Bars

    var body: some View {
        GeometryReader { proxy in
            // Uprostřed je místo na minci.
            let width = min(proxy.size.width / 2 - 52, 220)
            HStack(spacing: 64) {
                bar(.knight, width)
                bar(.future, width)
            }
            .position(x: bars.center.x, y: bars.center.y - 90 * (1 - bars.shown))
        }
        .allowsHitTesting(false)
    }

    private func bar(_ side: TugOfWar.Side, _ width: CGFloat) -> some View {
        let isKnight = side == .knight
        let shape = BarShape(slant: 9).scale(x: isKnight ? 1 : -1)
        let colors = isKnight ? [Color(hex: 0xFFD75E), Color(hex: 0xE5384A)] : [Color(hex: 0x3DF5FF), Color(hex: 0x7C5CFF)]
        return VStack(alignment: isKnight ? .leading : .trailing, spacing: 5) {
            ZStack(alignment: isKnight ? .trailing : .leading) {
                Rectangle().fill(Color(hex: 0x120E2B).opacity(0.85))
                // Síly ubývají od kraje směrem k minci.
                Rectangle().fill(.white).frame(width: width * bars.ghost[side])
                Rectangle()
                    .fill(LinearGradient(colors: colors, startPoint: isKnight ? .trailing : .leading, endPoint: isKnight ? .leading : .trailing))
                    .overlay(alignment: .top) { Rectangle().fill(.white.opacity(0.45)).frame(height: 5) }
                    .frame(width: width * bars.health[side])
            }
            .frame(width: width, height: 17)
            .clipShape(shape)
            .overlay { shape.stroke(ink, style: StrokeStyle(lineWidth: 4, lineJoin: .round)) }
            Text(String(isKnight ? WelcomeDirector.pastYear : WelcomeDirector.futureYear))
                .font(.system(size: 14, weight: .black, design: isKnight ? .serif : .monospaced))
                .foregroundStyle(isKnight ? Color(hex: 0xFFE68A) : Color(hex: 0x9BF4FF))
                .shadow(color: ink, radius: 0, x: 1.5, y: 1.5)
        }
    }
}

/// Zkosený pruh, vyšší hranou k minci.
private struct BarShape: Shape {
    let slant: CGFloat

    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX - slant, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX + slant, y: rect.maxY))
            path.closeSubpath()
        }
    }
}

/// Nápis, který do scény práskne, chvíli drží a rozplyne se.
struct DuelCard: View {
    let card: WelcomeFrame.Card

    var body: some View {
        let slam = Ease.outBack(card.age / 0.2), leave = Ease.inOut((card.age - WelcomeFrame.Card.life + 0.2) / 0.2)
        VStack(spacing: 2) {
            outlined(card.title, size: 62, border: 5)
            if let note = card.note { outlined(note, size: 21, border: 3).opacity(Ease.inOut((card.age - 0.25) / 0.15)) }
        }
        .fixedSize()
        .rotationEffect(.degrees(-6))
        .scaleEffect(2.4 - 1.4 * slam + 0.35 * leave)
        .opacity(min(1, card.age / 0.06) * (1 - leave))
        .position(card.center)
        .allowsHitTesting(false)
    }

    /// Tlustý obrys jako v komiksu, vlevo zlatá minulost a vpravo neonová budoucnost.
    private func outlined(_ text: String, size: CGFloat, border: CGFloat) -> some View {
        let label = Text(text).font(.system(size: size, weight: .black, design: .rounded)).italic()
        return label
            .foregroundStyle(LinearGradient(
                stops: [
                    .init(color: Color(hex: 0xFFF1B8), location: 0), .init(color: Color(hex: 0xFFB43D), location: 0.48),
                    .init(color: Color(hex: 0x9BF4FF), location: 0.52), .init(color: Color(hex: 0x3DD6F5), location: 1)
                ],
                startPoint: .leading, endPoint: .trailing
            ))
            .background {
                ZStack {
                    ForEach(0..<12, id: \.self) { index in
                        let angle = Double(index) * .pi / 6
                        label.offset(x: cos(angle) * border, y: sin(angle) * border + 1)
                    }
                    label.offset(x: border * 0.6, y: border * 1.9)
                }
                .foregroundStyle(ink)
            }
            .padding(12)
            .drawingGroup()
    }
}
