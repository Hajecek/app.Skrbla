//
//  ExpenseScene.swift
//  Skrbla
//
//  Zápis výdaje: ťuknutí na plus, částka se napíše sama a kategorie se přejede prstem
//  ve stejném kolotoči jako v opravdovém formuláři.
//

import SwiftUI

struct ExpenseScene: View {
    let play: OnboardingPlay

    @State private var carousel = CategoryCarouselPosition(.other)
    @State private var bursts = 0

    private var isWriting: Bool { play.entry == .typing || play.entry == .category }

    var body: some View {
        ZStack {
            pizza
            if play.entry == .waiting {
                HostBubble(text: "Cože? Kolik?!", tail: 0.14, size: 16)
                    .rotationEffect(.degrees(3))
                    .entrance(4)
                    .position(x: 284, y: 38)
                    .transition(.scaling(from: 0.3, anchor: UnitPoint(x: 0.62, y: 0.16)))
                PlusBar { play.add() }
                    .entrance(1)
                    .position(x: 180, y: 394)
                    .transition(.sliding(from: 24))
            }
            if isWriting {
                EntryCard(play: play, position: carousel)
                    .position(x: 180, y: 290)
                    // Vyroste z tlačítka plus.
                    .transition(.scaling(from: 0.1, anchor: UnitPoint(x: 0.5, y: 394 / StageFrame.size.height)))
            }
            if play.entry == .saved {
                ExpenseRowView(expense: OnboardingStory.expense())
                    .padding(16)
                    .frame(width: 340)
                    .background(.white, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
                    .inkShadow()
                    .position(x: 180, y: 376)
                    .transition(.scaling(from: 0.7, anchor: UnitPoint(x: 0.5, y: 0.7)))
            }
            CoinBurst(kind: .expense, trigger: bursts)
                .position(x: 180, y: 250)
        }
        .animation(.spring(response: 0.5, dampingFraction: 0.76), value: play.entry)
        .onChange(of: play.entry) { _, entry in if entry == .saved { bursts += 1 } }
        .sensoryFeedback(trigger: play.entry) { _, entry in
            switch entry {
            case .typing: .impact(weight: .medium)
            case .saved: .success
            case .waiting, .category: nil
            }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: play.digits)
    }

    private var pizza: some View {
        PizzaView(size: 230)
            .overlay {
                if play.entry == .waiting {
                    PriceFlag(text: OnboardingStory.money(OnboardingStory.price))
                        .offset(x: 74, y: -92)
                        .transition(.scaling(from: 0.2))
                }
            }
            .scaleEffect(isWriting ? 0.56 : play.entry == .saved ? 0.8 : 0.9)
            .entrance(0)
            // Vždycky těsně pod pusou, ať je maskotovi vidět do obličeje.
            .position(x: 180, y: isWriting ? 177 : play.entry == .saved ? 235 : 256)
    }
}

/// Praporek s cenou zapíchnutý do pizzy.
private struct PriceFlag: View {
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(text)
                .font(.system(size: 19, weight: .heavy, design: .rounded))
                .foregroundStyle(SkrblaTheme.ink)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(.white, in: UnevenRoundedRectangle(topLeadingRadius: 3, bottomLeadingRadius: 3, bottomTrailingRadius: 12, topTrailingRadius: 12))
            Capsule()
                .fill(SkrblaTheme.ink)
                .frame(width: 4, height: 44)
        }
        .overlay(alignment: .leading) { Capsule().fill(SkrblaTheme.ink).frame(width: 4) }
        .rotationEffect(.degrees(7), anchor: .bottomLeading)
        .inkShadow(0.18)
        .accessibilityHidden(true)
    }
}

/// Spodní lišta aplikace, funguje v ní jen plus.
private struct PlusBar: View {
    let action: () -> Void

    @State private var isPulsing = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 0) {
            tab(.home)
            tab(.history)
            plus.frame(maxWidth: .infinity)
            tab(.messages)
            tab(.profile)
        }
        .padding(.horizontal, 8)
        .frame(width: 312, height: 62)
        .background(SkrblaTheme.ink.opacity(0.94), in: Capsule())
        .inkShadow()
        .onAppear { isPulsing = !reduceMotion }
    }

    private func tab(_ tab: AppTab) -> some View {
        Image(systemName: tab.systemImage)
            .symbolVariant(.fill)
            .font(.system(size: 19, weight: .semibold))
            .foregroundStyle(.white.opacity(tab == .home ? 1 : 0.5))
            .frame(maxWidth: .infinity)
            .accessibilityHidden(true)
    }

    private var plus: some View {
        Button(action: action) {
            Image(systemName: AppTab.add.systemImage)
                .font(.system(size: 21, weight: .bold))
                .foregroundStyle(SkrblaTheme.ink)
                .frame(width: 60, height: 44)
                .background(SkrblaTheme.lime, in: Capsule())
                .background {
                    // Vlny, ať je jasné, kam sáhnout.
                    ForEach(0..<2, id: \.self) { index in
                        Capsule()
                            .stroke(SkrblaTheme.lime, lineWidth: 3)
                            .scaleEffect(x: isPulsing ? 1.8 : 1, y: isPulsing ? 2.1 : 1)
                            .opacity(isPulsing ? 0 : 0.9)
                            .animation(.easeOut(duration: 1.8).repeatForever(autoreverses: false).delay(Double(index) * 0.9), value: isPulsing)
                    }
                }
                .contentShape(Rectangle().inset(by: -12))
        }
        .buttonStyle(SkrblaPressStyle())
        .accessibilityLabel(AppTab.add.title)
    }
}

/// Zkrácený formulář výdaje.
private struct EntryCard: View {
    let play: OnboardingPlay
    let position: CategoryCarouselPosition

    var body: some View {
        let typed = String(String(OnboardingStory.price).prefix(play.digits))
        VStack(spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(typed.isEmpty ? "0" : typed)
                    .contentTransition(.numericText())
                Text("Kč")
            }
            .font(.system(size: 54, weight: .bold, design: .rounded))
            .foregroundStyle(SkrblaTheme.ink.opacity(typed.isEmpty ? 0.3 : 1))
            .animation(.snappy(duration: 0.2), value: play.digits)
            .accessibilityElement(children: .combine)
            ExpenseCategoryCarousel(selection: Binding(get: { play.category }, set: { play.choose($0) }), position: position)
                .opacity(play.entry == .category ? 1 : 0.22)
                .allowsHitTesting(play.entry == .category)
                .animation(.easeOut(duration: 0.25), value: play.entry)
        }
        .padding(.vertical, 18)
        .frame(width: 340)
        .background { ExpenseCardGlow(color: play.category.color) }
        .clipShape(RoundedRectangle(cornerRadius: 34, style: .continuous))
        .inkShadow(0.3)
    }
}

/// Bílá karta, kterou zespodu prosvítí barva kategorie.
private struct ExpenseCardGlow: View {
    let color: Color

    var body: some View {
        ZStack {
            Color.white
            RadialGradient(colors: [color.opacity(0.32), color.opacity(0)], center: UnitPoint(x: 0.5, y: 0.72), startRadius: 0, endRadius: 190)
        }
        .animation(.easeOut(duration: 0.25), value: color)
    }
}
