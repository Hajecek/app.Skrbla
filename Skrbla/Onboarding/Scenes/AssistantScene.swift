//
//  AssistantScene.swift
//  Skrbla
//
//  Skrbla AI: maskot spí, stažením prstu se mu stáhne peřina a rozsvítí. Potom odpoví na vybranou
//  otázku skutečným výpočtem nad útratou z příběhu a ptát se dá dál.
//

import SwiftUI

struct AssistantScene: View {
    let play: OnboardingPlay

    /// Počítá se jednou pro každou otázku, ne při každém snímku.
    @State private var answer = ""
    /// Otázka zodpovězená už dřív: při návratu do scény se nevypisuje znovu, jen naskočí s ostatním.
    @State private var settled: String?

    init(play: OnboardingPlay) {
        self.play = play
        _settled = State(initialValue: play.talk == .answered ? play.question : nil)
    }

    /// Na co se jde zeptat. Položená otázka mezitím odletěla do bubliny.
    private var offers: [String] {
        switch play.talk {
        case .asleep, .asked, .thinking: []
        case .awake: OnboardingStory.questions
        case .answered: OnboardingStory.questions.filter { $0 != play.question }
        }
    }

    var body: some View {
        let isTalking = play.talk > .awake, isBack = settled != nil
        ZStack {
            if play.talk == .asleep {
                Snore()
                    .entrance(1)
                    .opacity(1 - min(1, play.pull / 60))
                    .transition(.opacity)
                Blanket()
                    .entrance(0)
                    .position(x: 180, y: 346 + play.pull * 0.75)
                    .transition(.sliding(from: 330))
            }
            ForEach(Array(offers.enumerated()), id: \.element) { index, question in
                QuestionChip(text: question, order: index, isSmall: isTalking) { play.consult(question) }
                    .position(x: 180, y: isTalking ? 369 + CGFloat(index) * 41 : 290 + CGFloat(index) * 53)
                    .transition(.asymmetric(insertion: .identity, removal: .scaling(from: 0.7).animation(.easeIn(duration: 0.16))))
            }
            if isTalking, let question = play.question {
                HostBubble(text: question, tail: 0.84)
                    .frame(maxWidth: 344, alignment: .trailing)
                    // Vyletí z místa, kde se na ni ťuklo.
                    .modifier(FlyUp(from: isBack ? 0 : 270 + CGFloat(OnboardingStory.questions.firstIndex(of: question) ?? 0) * 53))
                    .entrance(0, if: isBack)
                    .position(x: 180, y: 24)
                    // VoiceOver čte otázku před odpovědí.
                    .accessibilitySortPriority(1)
                    .id(question)
                    .transition(.asymmetric(insertion: .identity, removal: .opacity.animation(.easeOut(duration: 0.15))))
            }
            if play.talk == .thinking {
                Image(systemName: "ellipsis")
                    .font(.system(size: 34, weight: .bold))
                    .foregroundStyle(.white)
                    .symbolEffect(.variableColor.iterative)
                    .position(x: 180, y: 158)
                    .transition(.opacity)
                    .accessibilityHidden(true)
            }
            if play.talk == .answered {
                AnswerBubble(text: answer, isWritten: isBack)
                    .frame(height: 146, alignment: .bottom)
                    .entrance(1, if: isBack)
                    .position(x: 180, y: 122)
                    .transition(.scaling(from: 0.3, anchor: UnitPoint(x: 0.42, y: 0.5)))
            }
        }
        .frame(width: StageFrame.size.width, height: StageFrame.size.height)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .named(OnboardingStage.space))
                .onChanged { play.pull(by: $0.translation.height) }
                .onEnded { _ in play.release() },
            isEnabled: play.talk == .asleep
        )
        .onChange(of: play.question, initial: true) { old, question in
            if let question { answer = OnboardingStory.answer(to: question).tied }
            if question != old { settled = nil }
        }
        .animation(.spring(response: 0.5, dampingFraction: 0.7), value: play.talk)
        .animation(
            play.isShowing ? .easeInOut(duration: OnboardingPlay.showTime) : play.pull == 0 ? .spring(response: 0.4, dampingFraction: 0.6) : .interactiveSpring(response: 0.14),
            value: play.pull
        )
        .sensoryFeedback(.impact(weight: .medium), trigger: play.isPullArmed) { _, isArmed in isArmed }
        .sensoryFeedback(.impact(weight: .light), trigger: play.question)
        .sensoryFeedback(.success, trigger: play.talk) { _, talk in talk == .answered }
    }
}

/// Otázka, na kterou se dá ťuknout.
private struct QuestionChip: View {
    let text: String
    let order: Int
    /// Po odpovědi už jen nabídka, co dál.
    let isSmall: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(text)
                .font(.system(size: isSmall ? 15 : 17, weight: .bold))
                .foregroundStyle(SkrblaTheme.ink)
                .padding(.horizontal, isSmall ? 16 : 22)
                .frame(height: isSmall ? 36 : 45)
                .background(.white, in: Capsule())
                .inkShadow(0.24)
                .contentShape(Rectangle().inset(by: -4))
        }
        .buttonStyle(SkrblaPressStyle())
        .entrance(order)
    }
}

/// Přiletí svisle na své místo, s omezením pohybu se jen objeví.
private struct FlyUp: ViewModifier {
    let from: CGFloat
    @State private var isHome = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .offset(y: isHome || reduceMotion ? 0 : from)
            .opacity(isHome || !reduceMotion ? 1 : 0)
            .onAppear {
                withAnimation(reduceMotion ? .easeOut(duration: 0.3) : .spring(response: 0.5, dampingFraction: 0.74)) { isHome = true }
            }
    }
}

/// Odpověď, která se vypisuje písmeno po písmenu.
private struct AnswerBubble: View {
    let text: String
    let isWritten: Bool
    @State private var progress = 0.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let parts = text.components(separatedBy: "\n\n")
        VStack(alignment: .leading, spacing: 5) {
            ForEach(Array(parts.enumerated()), id: \.offset) { index, part in
                Text(part)
                    // Druhý odstavec začne, až je první dopsaný.
                    .textRenderer(StreamRenderer(progress: progress * Double(parts.count) - Double(index)))
            }
        }
        .font(.system(size: 15, weight: .semibold))
        .foregroundStyle(SkrblaTheme.ink)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
        .background { SpeechShape(tail: 0.42).fill(.white) }
        .frame(maxWidth: 336)
        .inkShadow(0.18)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
        .onAppear {
            guard !reduceMotion, !isWritten else { return progress = 1 }
            withAnimation(.linear(duration: 0.35 + Double(text.count) * 0.006).delay(0.12)) { progress = 1 }
        }
    }
}

private struct StreamRenderer: TextRenderer, Animatable {
    /// 0 nic, 1 celý odstavec.
    var progress: Double

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        let glyphs = layout.flatMap { line in line.flatMap { run in Array(run) } }
        for (index, glyph) in glyphs.enumerated() {
            // Kolem místa, kde se zrovna píše, písmena teprve vystupují.
            let share = min(1, (progress * Double(glyphs.count + 8) - Double(index)) / 8)
            guard share > 0 else { return }
            var letter = context
            letter.opacity = share
            letter.translateBy(x: 0, y: (1 - share) * 6)
            letter.draw(glyph)
        }
    }
}

/// Písmena Z, která stoupají od spícího maskota.
private struct Snore: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 40, paused: reduceMotion)) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate
            Canvas { context, _ in
                // Písmo má pořád stejnou velikost a zvětšuje se měřítkem, jinak by se v každém snímku chystalo nové.
                let snore = context.resolve(Text("Z").font(.system(size: 50, weight: .black).width(.expanded)).foregroundStyle(.white))
                for index in 0..<3 {
                    let share = reduceMotion ? 0.3 + Double(index) * 0.25 : (time / 3.6 + Double(index) / 3).truncatingRemainder(dividingBy: 1)
                    let scale = 0.4 + share * 0.6
                    var letter = context
                    letter.translateBy(x: 262 + share * 56 + sin(share * 7 + Double(index)) * 9, y: 168 - share * 150)
                    letter.rotate(by: .degrees(-8 + sin(share * 6) * 14))
                    letter.scaleBy(x: scale, y: scale)
                    letter.opacity = sin(share * .pi)
                    letter.draw(snore, at: .zero)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Peřina, která jde stáhnout.
private struct Blanket: View {
    var body: some View {
        ZStack {
            BlanketShape()
                .fill(LinearGradient(colors: [Color(hex: 0x6D5BF0), Color(hex: 0x4632B8)], startPoint: .top, endPoint: .bottom))
                .overlay { Quilt().stroke(.white.opacity(0.13), lineWidth: 2).clipShape(BlanketShape()) }
                .overlay { BlanketShape().stroke(Color(hex: 0x1E1931), style: StrokeStyle(lineWidth: 4, lineJoin: .round)) }
            // Ohrnutý okraj, za který se tahá.
            HemShape()
                .stroke(Color(hex: 0x1E1931), style: StrokeStyle(lineWidth: 32, lineCap: .round))
            HemShape()
                .stroke(Color(hex: 0xE9E5FF), style: StrokeStyle(lineWidth: 24, lineCap: .round))
        }
        .frame(width: 300, height: 150)
        .overlay(alignment: .top) {
            Capsule().fill(Color(hex: 0x6D5BF0).opacity(0.55)).frame(width: 46, height: 5).offset(y: 5)
        }
        .inkShadow(0.3)
        .accessibilityHidden(true)
    }
}

private struct HemShape: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX + 8, y: rect.minY + 22))
            path.addCurve(
                to: CGPoint(x: rect.maxX - 8, y: rect.minY + 22),
                control1: CGPoint(x: rect.minX + rect.width * 0.34, y: rect.minY - 4), control2: CGPoint(x: rect.maxX - rect.width * 0.34, y: rect.minY - 4)
            )
        }
    }
}

private struct BlanketShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = HemShape().path(in: rect)
        path.addCurve(
            to: CGPoint(x: rect.maxX + 6, y: rect.maxY - 18),
            control1: CGPoint(x: rect.maxX + 6, y: rect.midY - 20), control2: CGPoint(x: rect.maxX - 6, y: rect.midY + 20)
        )
        path.addQuadCurve(to: CGPoint(x: rect.minX - 6, y: rect.maxY - 18), control: CGPoint(x: rect.midX, y: rect.maxY + 26))
        path.addCurve(
            to: CGPoint(x: rect.minX + 8, y: rect.minY + 22),
            control1: CGPoint(x: rect.minX + 6, y: rect.midY + 20), control2: CGPoint(x: rect.minX - 6, y: rect.midY - 20)
        )
        path.closeSubpath()
        return path
    }
}

/// Prošívání do kosočtverců.
private struct Quilt: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            for start in stride(from: -rect.height, through: rect.width + rect.height, by: 44) {
                path.move(to: CGPoint(x: rect.minX + start, y: rect.minY))
                path.addLine(to: CGPoint(x: rect.minX + start + rect.height, y: rect.maxY + 10))
                path.move(to: CGPoint(x: rect.minX + start, y: rect.minY))
                path.addLine(to: CGPoint(x: rect.minX + start - rect.height, y: rect.maxY + 10))
            }
        }
    }
}
