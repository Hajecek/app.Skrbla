//
//  SplitScene.swift
//  Skrbla
//
//  Dělení účtu: Eva se přetáhne na pizzu, ta se roztrhne na dvě půlky a s ní i celá obrazovka.
//

import SwiftUI

struct SplitScene: View {
    let play: OnboardingPlay
    /// O kolik prst vzal Evu vedle jejího středu.
    @State private var grip: CGSize?

    var body: some View {
        ZStack {
            PizzaView(size: SplitSpots.pizzaSize, gap: play.isShared ? 78 : play.isOverPizza ? 9 : 0, lean: play.isShared ? 5 : 0)
                .scaleEffect(play.isOverPizza ? 1.05 : 1)
                .entrance(0)
                .position(x: 180, y: play.isShared ? 262 : SplitSpots.pizza.y)
                .zIndex(1)
            if !play.isShared, play.friendAt == nil {
                Invitation()
                    .entrance(3)
                    .zIndex(2)
                    .transition(.opacity)
            }
            friend
                // Přisedne si za svou půlku, při tažení je nade vším.
                .zIndex(play.isShared ? 0 : 3)
            if play.isShared {
                HStack(spacing: 0) {
                    share("Ty")
                    share(OnboardingStory.friend)
                }
                .frame(width: 352)
                .position(x: 180, y: 402)
                .zIndex(2)
                .transition(.scaling(from: 0.6, anchor: UnitPoint(x: 0.5, y: 0.9)))
            }
            if play.hasMessage {
                FriendMessage()
                    .position(x: 180, y: 34)
                    .zIndex(4)
                    .transition(.sliding(from: -150))
            }
        }
        .animation(.spring(response: 0.52, dampingFraction: 0.62), value: play.isShared)
        .animation(.spring(response: 0.3, dampingFraction: 0.6), value: play.isOverPizza)
        .animation(.spring(response: 0.5, dampingFraction: 0.72), value: play.hasMessage)
        .sensoryFeedback(.impact(weight: .medium), trigger: play.isOverPizza) { _, isOver in isOver }
        .sensoryFeedback(.impact(weight: .heavy), trigger: play.isShared) { _, isShared in isShared }
        .sensoryFeedback(.success, trigger: play.hasMessage) { _, hasMessage in hasMessage }
    }

    private var friend: some View {
        let spot = play.isShared ? CGPoint(x: 268, y: 152) : play.friendAt ?? SplitSpots.friend
        let isHeld = play.friendAt != nil
        return LivelyFriend(feeling: play.isShared || isHeld ? .happy : .calm, look: CGPoint(x: play.isShared ? -0.7 : -0.6, y: play.isShared ? 0.3 : -0.7))
            .scaleEffect(play.isShared ? 1 : isHeld ? 0.78 : 0.7)
            .rotationEffect(.degrees(play.isShared ? 3 : isHeld ? -5 : 0))
            .entrance(2)
            .contentShape(Circle().inset(by: -14))
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .named(OnboardingStage.space))
                    .onChanged { drag in
                        let grip = grip ?? CGSize(width: SplitSpots.friend.x - drag.startLocation.x, height: SplitSpots.friend.y - drag.startLocation.y)
                        self.grip = grip
                        play.carry(to: CGPoint(x: drag.location.x + grip.width, y: drag.location.y + grip.height))
                    }
                    .onEnded { _ in
                        grip = nil
                        play.drop()
                    }
            )
            .position(spot)
            .animation(play.isShowing ? .easeInOut(duration: OnboardingPlay.showTime) : isHeld ? .interactiveSpring(response: 0.14) : .spring(response: 0.5, dampingFraction: 0.64), value: spot)
            .accessibilityLabel(OnboardingStory.friend)
    }

    private func share(_ name: String) -> some View {
        VStack(spacing: 0) {
            Text(name).font(.system(size: 15, weight: .semibold)).opacity(0.85)
            Text(OnboardingStory.money(OnboardingStory.share)).font(.system(size: 27, weight: .heavy, design: .rounded))
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

/// Kamarádka se pohupuje a mrká, i když ji nikdo nedrží.
private struct LivelyFriend: View {
    let feeling: Feeling
    let look: CGPoint
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate
            let motion = reduceMotion ? 0.0 : 1.0
            FriendMascot(size: 140, pose: CostumePose(
                feeling: feeling, look: look, isBlinking: feeling == .calm && motion > 0 && time.truncatingRemainder(dividingBy: 4.3) > 4.16
            ))
            .animation(.smooth(duration: 0.28), value: look)
            .rotationEffect(.degrees(sin(time * 1.7 + 1) * 3 * motion))
            .offset(y: sin(time * 2.5 + 2) * 2.4 * motion)
        }
        .frame(width: 140, height: 140)
    }
}

/// Čárkovaná cesta od Evy k pizze.
private struct Invitation: View {
    @State private var isMarching = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Path { path in
                path.move(to: CGPoint(x: 316, y: 306))
                path.addQuadCurve(to: CGPoint(x: 262, y: 220), control: CGPoint(x: 330, y: 236))
            }
            .stroke(.white, style: StrokeStyle(lineWidth: 4, lineCap: .round, dash: [1, 10], dashPhase: isMarching ? -22 : 0))
            Path { path in
                path.move(to: CGPoint(x: 274, y: 209))
                path.addLine(to: CGPoint(x: 259, y: 219))
                path.addLine(to: CGPoint(x: 273, y: 231))
            }
            .stroke(.white, style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
        }
        .shadow(color: SkrblaTheme.ink.opacity(0.4), radius: 3)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.linear(duration: 0.9).repeatForever(autoreverses: false)) { isMarching = true }
        }
    }
}

/// Oznámení, jaké pak chodí doopravdy.
private struct FriendMessage: View {
    var body: some View {
        HStack(spacing: 12) {
            FriendMascot(size: 40, pose: CostumePose(feeling: .happy))
                .frame(width: 44, height: 44)
                .background(Color(hex: 0xFBE3F0), in: Circle())
            VStack(alignment: .leading, spacing: 1) {
                HStack {
                    Text(OnboardingStory.friend).font(.system(size: 15, weight: .bold))
                    Spacer()
                    Text("teď").font(.system(size: 13)).foregroundStyle(.secondary)
                }
                Text("Potvrdila rozdělení, platí \(OnboardingStory.money(OnboardingStory.share))")
                    .font(.system(size: 14, weight: .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
        .foregroundStyle(SkrblaTheme.ink)
        .padding(.horizontal, 14)
        .frame(width: 346, height: 66)
        .background(.white, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .inkShadow(0.3)
        .accessibilityElement(children: .combine)
    }
}
