//
//  FlowLinesBackground.swift
//  Skrbla
//
//  Svazek linek, který se sbíhá k pravému hornímu rohu a jemně se vlní.
//

import SwiftUI

struct FlowLinesBackground: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var isPaused = false

    /// Rozměr, pro který jsou souřadnice křivek navržené.
    private static let designWidth: CGFloat = 402
    private static let designHeight: CGFloat = 470

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion || isPaused)) { timeline in
            Canvas { context, size in
                let time = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate
                let scale = size.width / Self.designWidth
                context.scaleBy(x: scale, y: scale)
                draw(in: &context, time: time)
            }
        }
        .mask {
            LinearGradient(
                stops: [
                    .init(color: .white, location: 0),
                    .init(color: .white.opacity(0.75), location: 0.5),
                    .init(color: .clear, location: 1)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .aspectRatio(Self.designWidth / Self.designHeight, contentMode: .fit)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func draw(in context: inout GraphicsContext, time: TimeInterval) {
        let sway = CGFloat(sin(time * 0.35)) * 7
        let breathe = CGFloat(cos(time * 0.27)) * 6

        let shading = GraphicsContext.Shading.linearGradient(
            Gradient(colors: [SkrblaTheme.violet.opacity(0.62), SkrblaTheme.violet.opacity(0.3)]),
            startPoint: CGPoint(x: 390, y: 0),
            endPoint: CGPoint(x: 60, y: 420)
        )

        // Levá část: linky stoupají zleva a sbíhají se do svazku.
        let leftCount = 25
        for index in 0..<leftCount {
            let t = CGFloat(index) / CGFloat(leftCount - 1)
            let start = t < 0.68
                ? CGPoint(x: -10, y: -30 + t / 0.68 * 450)
                : CGPoint(x: (t - 0.68) / 0.32 * 205, y: 430 + (t - 0.68) * 120)
            var path = Path()
            path.move(to: start)
            path.addCurve(
                to: CGPoint(x: 425, y: -38 + t * 34),
                control1: CGPoint(x: start.x + 120 - t * 60 + sway, y: start.y - 60 - t * 150 + breathe),
                control2: CGPoint(x: 215 + t * 45 + sway, y: 60 + t * 130)
            )
            context.stroke(path, with: shading, lineWidth: 2.2)
        }

        // Pravá část: linky vybíhají ze svazku a přepadají přes oblouk doprava.
        let rightCount = 13
        for index in 0..<rightCount {
            let t = CGFloat(index) / CGFloat(rightCount - 1)
            let peak = 22 + t * 380 + breathe
            var path = Path()
            path.move(to: CGPoint(x: 188 + t * 40, y: 490))
            path.addCurve(
                to: CGPoint(x: 330 + t * 8 + sway, y: peak),
                control1: CGPoint(x: 205 + t * 30, y: 350 + t * 90),
                control2: CGPoint(x: 262 + t * 14 + sway, y: peak + 12)
            )
            path.addCurve(
                to: CGPoint(x: 440, y: peak + 58),
                control1: CGPoint(x: 368 + sway, y: peak - 8),
                control2: CGPoint(x: 405, y: peak + 22)
            )
            context.stroke(path, with: shading, lineWidth: 2.2)
        }
    }
}

#Preview {
    FlowLinesBackground()
        .frame(maxHeight: .infinity, alignment: .top)
        .background(.black)
}
