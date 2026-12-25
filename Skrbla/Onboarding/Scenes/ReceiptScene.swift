//
//  ReceiptScene.swift
//  Skrbla
//
//  Čtení účtenky: paprsek z brýlí se táhne prstem dolů a papír se po řádcích rozsvěcí.
//

import SwiftUI

/// Kde na jevišti leží účtenka.
enum ReceiptSpots {
    static let paper = CGRect(x: 72, y: 124, width: 216, height: 292)

    static func y(_ share: Double) -> CGFloat { paper.minY + paper.height * share }
}

struct ReceiptScene: View {
    let play: OnboardingPlay
    /// Kde byl paprsek, když na něj prst sáhl.
    @State private var grabbed: Double?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var paper: CGRect { ReceiptSpots.paper }

    var body: some View {
        ZStack {
            ReceiptPaper(read: play.read)
                .frame(width: paper.width, height: paper.height)
                .scaleEffect(play.isScanned ? 0.86 : 1, anchor: .top)
                .rotationEffect(.degrees(play.isScanned ? -4 : -1.5))
                .entrance(0)
                .position(x: paper.midX, y: paper.midY)
            if !play.isScanned {
                light
                    .transition(.opacity)
            } else {
                FoundCard()
                    .position(x: 180, y: 330)
                    .transition(.scaling(from: 0.6, anchor: UnitPoint(x: 0.5, y: 0.7)))
            }
        }
        .frame(width: StageFrame.size.width, height: StageFrame.size.height)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .named(OnboardingStage.space))
                .onChanged { drag in
                    let start = grabbed ?? play.beam
                    grabbed = start
                    play.scan(to: start + drag.translation.height / paper.height * 1.1)
                }
                .onEnded { _ in grabbed = nil }
        )
        // Předvedení jede pomalu, prst paprsek vede napřímo.
        .animation(play.isShowing ? .easeInOut(duration: OnboardingPlay.showTime) : .interactiveSpring(response: 0.16), value: play.beam)
        .animation(.spring(response: 0.5, dampingFraction: 0.72), value: play.isScanned)
        .sensoryFeedback(.selection, trigger: ReceiptPaper.rows.filter { $0 < play.read }.count)
        .sensoryFeedback(.success, trigger: play.isScanned) { _, isScanned in isScanned }
    }

    private var light: some View {
        let y = ReceiptSpots.y(play.beam)
        return ZStack {
            LightCone(source: CGPoint(x: 180, y: 74), opening: 64, floor: y, spread: paper.width + 24)
                .fill(LinearGradient(
                    colors: [SkrblaTheme.lime.opacity(0.65), SkrblaTheme.lime.opacity(0.12)], startPoint: UnitPoint(x: 0.5, y: 0.17), endPoint: .bottom
                ))
                .allowsHitTesting(false)
            Capsule()
                .fill(SkrblaTheme.lime)
                .overlay { Capsule().fill(.white.opacity(0.7)).padding(1.5) }
                .frame(width: paper.width + 60, height: 6)
                .shadow(color: SkrblaTheme.lime.opacity(0.9), radius: 10)
                .overlay(alignment: .trailing) { handle }
                .position(x: 192, y: y)
        }
        .entrance(1)
        .accessibilityHidden(true)
    }

    /// Za tohle se paprsek táhne.
    private var handle: some View {
        Image(systemName: "chevron.down")
            .font(.system(size: 18, weight: .black))
            .foregroundStyle(SkrblaTheme.ink)
            .symbolEffect(.wiggle.down.byLayer, options: .repeat(.periodic(delay: 1.2)), isActive: !reduceMotion)
            .frame(width: 50, height: 50)
            .background(SkrblaTheme.lime, in: Circle())
            .overlay { Circle().strokeBorder(.white.opacity(0.7), lineWidth: 2) }
            .inkShadow(0.35)
            .offset(x: 14)
    }
}

/// Účtenka z pizzerie. Přečtené řádky zůstanou podtržené limetkou.
private struct ReceiptPaper: View, Animatable {
    var read: Double

    var animatableData: Double {
        get { read }
        set { read = newValue }
    }

    /// Kde jsou středy čtených řádků, 0 nahoře a 1 dole.
    static let rows: [Double] = [0.12, 0.205, 0.36, 0.45, 0.54, 0.69]

    var body: some View {
        ZStack(alignment: .top) {
            TornPaper().fill(Color(hex: 0xF4F1E8))
            Group {
                row(0) {
                    Text(OnboardingStory.shop).font(.system(size: 16, weight: .heavy))
                }
                row(1) {
                    Text(Date(), format: .dateTime.day().month().year()).environment(\.locale, Locale(identifier: "cs_CZ"))
                }
                dashes(0.28)
                ForEach(Array(OnboardingStory.receipt.enumerated()), id: \.offset) { index, line in
                    row(index + 2) { pair(line.name, line.price) }
                }
                dashes(0.615)
                row(5) { pair("Celkem", OnboardingStory.price).font(.system(size: 16, weight: .heavy, design: .monospaced)) }
                bars.position(x: ReceiptSpots.paper.width / 2, y: ReceiptSpots.paper.height * 0.845)
            }
            .font(.system(size: 13, weight: .medium, design: .monospaced))
            .foregroundStyle(Color(hex: 0x2A2926))
        }
        .compositingGroup()
        .shadow(color: .black.opacity(0.3), radius: 18, y: 10)
        .accessibilityHidden(true)
    }

    private func row(_ index: Int, @ViewBuilder _ content: () -> some View) -> some View {
        let light = max(0, min(1, (read - Self.rows[index] + 0.01) / 0.03))
        return content()
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, 7)
            .frame(width: ReceiptSpots.paper.width - 22, height: 25)
            .background(SkrblaTheme.lime.opacity(0.85 * light), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .scaleEffect(1 + 0.05 * sin(light * .pi))
            .position(x: ReceiptSpots.paper.width / 2, y: ReceiptSpots.paper.height * Self.rows[index])
    }

    private func pair(_ name: String, _ price: Int) -> some View {
        HStack(spacing: 4) {
            Text(name)
            Spacer(minLength: 0)
            Text("\(price)")
        }
    }

    private func dashes(_ share: Double) -> some View {
        Path { path in
            path.move(to: CGPoint(x: 16, y: ReceiptSpots.paper.height * share))
            path.addLine(to: CGPoint(x: ReceiptSpots.paper.width - 16, y: ReceiptSpots.paper.height * share))
        }
        .stroke(Color(hex: 0x2A2926).opacity(0.35), style: StrokeStyle(lineWidth: 1.5, dash: [5, 5]))
    }

    private var bars: some View {
        HStack(spacing: 3) {
            ForEach(0..<26, id: \.self) { index in Rectangle().frame(width: [2, 4, 1, 3, 2, 1][index * 7 % 6], height: 34) }
        }
        .opacity(0.8)
    }
}

/// Papír utržený z pokladny.
private struct TornPaper: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.minY + 4))
            let teeth = 18, width = rect.width / CGFloat(teeth)
            for index in 0..<teeth {
                let x = rect.minX + CGFloat(index) * width
                path.addLine(to: CGPoint(x: x + width / 2, y: rect.minY))
                path.addLine(to: CGPoint(x: x + width, y: rect.minY + 4))
            }
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - 6))
            for index in (0..<teeth).reversed() {
                let x = rect.minX + CGFloat(index) * width
                path.addLine(to: CGPoint(x: x + width / 2, y: rect.maxY))
                path.addLine(to: CGPoint(x: x, y: rect.maxY - 6))
            }
            path.closeSubpath()
        }
    }
}

/// Co z účtenky vypadlo: z papíru je seznam položek.
private struct FoundCard: View {
    var body: some View {
        VStack(spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    Text(OnboardingStory.shop).font(.system(size: 17, weight: .bold))
                    Text(ExpenseItem.countText(OnboardingStory.receipt.count))
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                Text(OnboardingStory.money(OnboardingStory.price)).font(.system(size: 21, weight: .bold, design: .rounded))
            }
            ForEach(Array(OnboardingStory.receipt.enumerated()), id: \.offset) { index, line in
                HStack(spacing: 10) {
                    Image(systemName: ExpenseCategory.food.systemImage)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 24, height: 24)
                        .background(ExpenseCategory.food.color, in: Circle())
                    Text(line.name)
                    Spacer(minLength: 8)
                    Text(OnboardingStory.money(line.price)).fontWeight(.semibold)
                }
                .font(.system(size: 15, weight: .medium))
                .modifier(LateRow(order: index))
            }
        }
        .foregroundStyle(SkrblaTheme.ink)
        .padding(18)
        .frame(width: 326)
        .background(.white, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .inkShadow(0.34)
        .accessibilityElement(children: .combine)
    }
}

/// Řádky seznamu naskáčou jeden po druhém.
private struct LateRow: ViewModifier {
    let order: Int
    @State private var isIn = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(isIn ? 1 : 0)
            .offset(x: isIn || reduceMotion ? 0 : -18)
            .onAppear { withAnimation(.spring(response: 0.4, dampingFraction: 0.7).delay(0.15 + Double(order) * 0.1)) { isIn = true } }
    }
}
