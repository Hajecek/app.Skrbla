//
//  BudgetScene.swift
//  Skrbla
//
//  Měsíční rozpočet: posouvá se stejným pravítkem jako dělení účtu, pod maskotem
//  přibývají mince a podle částky se mění jeho nálada i počasí.
//

import SwiftUI

struct BudgetScene: View {
    @Bindable var play: OnboardingPlay

    /// Pravítko počítá v haléřích a dosáhne i na neobvyklý rozpočet, který už v aplikaci je.
    private var scale: SplitScale {
        let range = OnboardingStory.Budget.range, usual = OnboardingStory.Budget.usual, stored = play.stored ?? usual
        return SplitScale(range: min(range.lowerBound, stored) * 100...max(range.upperBound, stored) * 100, equal: usual * 100)
    }

    var body: some View {
        ZStack {
            CoinStack(count: OnboardingStory.Budget.coins(play.budget))
                .entrance(0)
            HostBubble(text: play.budgetLine, tail: 0.12, width: 136, size: 15)
                .id(play.budgetLine)
                .transition(.scaling(from: 0.4, anchor: .bottomLeading))
                .entrance(4)
                // Drží se u maskotovy hlavy, i když ho mince zvedají.
                .position(x: 290, y: max(28, HostSpot.of(play).y - 52))
                .animation(.spring(response: 0.46, dampingFraction: 0.68), value: play.budget)
            Text(OnboardingStory.money(play.budget))
                .font(.system(size: 50, weight: .bold, design: .rounded))
                .foregroundStyle(SkrblaTheme.ink)
                .contentTransition(.numericText(value: Double(play.budget)))
                .animation(.snappy(duration: 0.2), value: play.budget)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .entrance(1)
                .position(x: 180, y: 335)
                .accessibilityHidden(true)
            SplitRuler(cents: play.budget * 100, scale: scale, step: 50_000, label: "Měsíční rozpočet") { play.budget = $0 / 100 }
                .padding(.horizontal, 14)
                .padding(.top, 8)
                .frame(width: 348, height: 64)
                .background(SkrblaTheme.ink.opacity(0.92), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
                .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                .entrance(2)
                .position(x: 180, y: 396)
        }
        .animation(.spring(response: 0.34, dampingFraction: 0.62), value: play.budgetLine)
    }
}

/// Sloupeček mincí, na kterém maskot stojí.
private struct CoinStack: View {
    let count: Int

    var body: some View {
        ZStack {
            Ellipse()
                .fill(SkrblaTheme.ink.opacity(0.18))
                .frame(width: 190, height: 34)
                .blur(radius: 6)
                .position(x: 180, y: BudgetSpots.floor + 14)
            ForEach(0..<count, id: \.self) { index in
                CoinDisc()
                    .position(x: 180 + CGFloat([0, 3, -2, 4, -4, 1][index % 6]), y: BudgetSpots.floor - CGFloat(index) * BudgetSpots.coin)
                    .zIndex(Double(index))
                    .transition(.sliding(from: -46))
            }
        }
        .animation(.spring(response: 0.34, dampingFraction: 0.66), value: count)
        .sensoryFeedback(.impact(weight: .light), trigger: count)
        .accessibilityHidden(true)
    }
}

/// Mince naležato.
private struct CoinDisc: View {
    private static let ink = Color(hex: 0x1E1931)

    var body: some View {
        ZStack {
            // Hrana s vroubky.
            ZStack {
                Ellipse().offset(y: 14)
                Rectangle().frame(height: 14).offset(y: 7)
                Ellipse()
            }
            .foregroundStyle(LinearGradient(colors: [Color(hex: 0xB87512), Color(hex: 0xF2B632), Color(hex: 0xA5640C)], startPoint: .leading, endPoint: .trailing))
            HStack(spacing: 9) {
                ForEach(0..<13, id: \.self) { _ in Rectangle().fill(Color(hex: 0x8A5208).opacity(0.55)).frame(width: 2, height: 10) }
            }
            .offset(y: 25)
            .mask { Ellipse().offset(y: 14) }
            Ellipse()
                .fill(LinearGradient(colors: [Color(hex: 0xFFE68A), Color(hex: 0xF2B632)], startPoint: .top, endPoint: .bottom))
                .overlay { Ellipse().strokeBorder(Color(hex: 0xFFF3B8).opacity(0.9), lineWidth: 3).padding(7) }
        }
        .frame(width: 148, height: 42)
        .overlay {
            CoinOutline().stroke(Self.ink, style: StrokeStyle(lineWidth: 3.5, lineJoin: .round))
            Ellipse().stroke(Self.ink, lineWidth: 2.5)
        }
    }
}

private struct CoinOutline: Shape {
    func path(in rect: CGRect) -> Path {
        Path(ellipseIn: rect)
            .union(Path(CGRect(x: rect.minX, y: rect.midY, width: rect.width, height: 14)))
            .union(Path(ellipseIn: rect.offsetBy(dx: 0, dy: 14)))
    }
}
