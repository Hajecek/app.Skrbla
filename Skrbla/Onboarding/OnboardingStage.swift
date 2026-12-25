//
//  OnboardingStage.swift
//  Skrbla
//
//  Jeviště 360 × 430 bodů, na kterém se všechno odehrává. Na každém displeji se jen
//  zvětší nebo zmenší, scény tak můžou počítat s pevnými místy.
//

import SwiftUI

struct OnboardingStage: View {
    let play: OnboardingPlay
    @Binding var topic: FinaleTopic?

    /// Souřadnice jeviště pro gesta.
    static let space = "stage"

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { room in
            ZStack {
                layer { behind }
                HostView(play: play)
                layer { front }
                if play.step == .hello || play.step == .finale { touch }
            }
            .frame(width: StageFrame.size.width, height: StageFrame.size.height)
            .coordinateSpace(.named(Self.space))
            .animation(reduceMotion ? .easeInOut(duration: 0.3) : nil, value: play.step)
            .scaleEffect(StageFrame.scale(for: room.size))
            .frame(width: room.size.width, height: room.size.height)
        }
        // Obraz má pevné rozměry, velké písmo mají slova pod ním.
        .dynamicTypeSize(.large)
    }

    /// Odehraná scéna se rychle uklidí, nová si rekvizity přinese sama.
    private func layer(@ViewBuilder _ content: () -> some View) -> some View {
        ZStack { content() }
            .frame(width: StageFrame.size.width, height: StageFrame.size.height)
            .id(play.step)
            .transition(.asymmetric(
                insertion: .identity,
                removal: .scaling(from: 0.86).animation(.easeIn(duration: 0.2))
            ))
    }

    /// Za maskotem.
    @ViewBuilder
    private var behind: some View {
        switch play.step {
        case .receipt: ReceiptScene(play: play)
        case .lineup: LineupLight(play: play)
        case .budget: BudgetScene(play: play)
        case .finale: CoinRain()
        case .hello, .payday, .expense, .split, .assistant, .lock: EmptyView()
        }
    }

    /// Před maskotem.
    @ViewBuilder
    private var front: some View {
        switch play.step {
        case .hello: HelloScene(play: play)
        case .payday: PaydayScene(play: play)
        case .expense: ExpenseScene(play: play)
        case .split: SplitScene(play: play)
        case .lineup: LineupScene(play: play)
        case .assistant: AssistantScene(play: play)
        case .lock: LockScene(play: play)
        case .finale: FinaleScene(play: play, topic: $topic)
        case .receipt, .budget: EmptyView()
        }
    }

    /// Maskot kouká za prstem a je lechtivý.
    private var touch: some View {
        let spot = HostSpot.of(play)
        return Color.clear
            .contentShape(Circle())
            .frame(width: spot.size, height: spot.size)
            .position(spot.center)
            .onTapGesture { play.tickle() }
            .simultaneousGesture(
                DragGesture(minimumDistance: 4, coordinateSpace: .named(Self.space))
                    .onChanged { play.focus = $0.location }
                    .onEnded { _ in play.focus = nil }
            )
            .accessibilityHidden(true)
    }
}
