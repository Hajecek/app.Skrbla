//
//  FinaleScene.swift
//  Skrbla
//
//  Konec úvodu: maskot kraluje na hromadě mincí a na kartách kolem je to, na co se v příběhu nedostalo.
//

import SwiftUI

struct FinaleScene: View {
    let play: OnboardingPlay
    @Binding var topic: FinaleTopic?

    private static let spots: [FinaleTopic: CGPoint] = [
        .subscriptions: CGPoint(x: 58, y: 62), .widgets: CGPoint(x: 302, y: 62),
        .messages: CGPoint(x: 58, y: 186), .shortcut: CGPoint(x: 302, y: 186)
    ]

    var body: some View {
        ZStack {
            CoinHeap().equatable()
                .frame(width: StageFrame.size.width, height: CoinHeap.height)
                .entrance(0)
                .position(x: 180, y: 338)
                .allowsHitTesting(false)
            CoinBurst(kind: .income, trigger: play.tickles, reach: 90)
                .position(x: 180, y: 214)
            ForEach(Array(FinaleTopic.allCases.enumerated()), id: \.element) { index, item in
                card(item)
                    .entrance(index + 2)
                    .position(Self.spots[item] ?? .zero)
            }
        }
        .sensoryFeedback(.selection, trigger: topic)
    }

    private func card(_ item: FinaleTopic) -> some View {
        let isOn = topic == item, shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        return Button { topic = isOn ? nil : item } label: {
            VStack(spacing: 7) {
                FinaleCard(topic: item)
                    .frame(width: 106, height: 76)
                    .background(.white, in: shape)
                    .clipShape(shape)
                    .overlay { shape.strokeBorder(SkrblaTheme.ink, lineWidth: isOn ? 4 : 0) }
                    .inkShadow(0.2)
                    .scaleEffect(isOn ? 1.07 : 1)
                Text(item.title)
                    .font(.system(size: 14, weight: .bold))
                    .fixedSize()
            }
            .foregroundStyle(SkrblaTheme.ink)
            .modifier(Floating(phase: Double(FinaleTopic.allCases.firstIndex(of: item) ?? 0)))
            .contentShape(Rectangle())
        }
        .buttonStyle(SkrblaPressStyle())
        .animation(.spring(response: 0.3, dampingFraction: 0.6), value: isOn)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(item.title)
        .accessibilityHint(item.text)
        .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
    }
}

/// Zmenšenina toho, co uživatele v aplikaci čeká. Každá ukazuje dva stavy a sama mezi nimi přechází.
private struct FinaleCard: View {
    let topic: FinaleTopic
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.periodic(from: .now, by: reduceMotion ? 3_600 : 2.2)) { timeline in
            // Karty se nepřepínají najednou.
            let beat = Int(timeline.date.timeIntervalSinceReferenceDate / 2.2) + (FinaleTopic.allCases.firstIndex(of: topic) ?? 0)
            let isSecond = !reduceMotion && beat.isMultiple(of: 2)
            Group {
                switch topic {
                case .subscriptions: SubscriptionCard(isSecond: isSecond)
                case .widgets: WidgetCard(isBroke: isSecond)
                case .messages: ChatCard(isAnswered: !isSecond)
                case .shortcut: ControlCard(isPressed: isSecond)
                }
            }
            .animation(.spring(response: 0.42, dampingFraction: 0.7), value: isSecond)
        }
    }
}

private struct SubscriptionCard: View {
    let isSecond: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 2.5) {
            HStack(spacing: 6) {
                Image(systemName: isSecond ? "app.gift.fill" : "dumbbell.fill")
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(.white)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 22, height: 22)
                    .background(ExpenseCategory.subscriptions.color, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                Text(isSecond ? "za 9 dní" : "za 3 dny")
                    .font(.system(size: 11.5, weight: .semibold))
                    .opacity(0.6)
                    .contentTransition(.numericText())
            }
            Text(isSecond ? "Appka zdarma" : "Posilovna")
                .font(.system(size: 11.5, weight: .semibold))
                .contentTransition(.opacity)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(OnboardingStory.money(isSecond ? 99 : 590))
                .font(.system(size: 16, weight: .heavy, design: .rounded))
                .contentTransition(.numericText())
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Denní limit, nad kterým maskot jásá, nebo trpí.
private struct WidgetCard: View {
    let isBroke: Bool

    var body: some View {
        HStack(spacing: 2) {
            PlainMascot(size: 56, pose: CostumePose(feeling: isBroke ? .straining : .happy))
                .rotationEffect(.degrees(isBroke ? -8 : 5))
                .frame(width: 50)
            VStack(alignment: .leading, spacing: 0) {
                Text("Dnes")
                    .font(.system(size: 11, weight: .semibold))
                    .opacity(0.65)
                Text(isBroke ? "12" : "640")
                    .font(.system(size: 19, weight: .heavy, design: .rounded))
                    .contentTransition(.numericText())
                Text("Kč").font(.system(size: 11, weight: .bold))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.leading, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(isBroke ? Color(hex: 0xFFC2B8) : Color(hex: 0xC4E8FF))
    }
}

private struct ChatCard: View {
    let isAnswered: Bool

    var body: some View {
        VStack(spacing: 5) {
            Text("Kdo platí?")
                .foregroundStyle(SkrblaTheme.ink)
                .modifier(MiniBubble(color: Color(hex: 0xE9E6F2)))
                .frame(maxWidth: .infinity, alignment: .leading)
            Text("Napůl!")
                .foregroundStyle(.white)
                .modifier(MiniBubble(color: Color(hex: 0x7B3FF2)))
                .scaleEffect(isAnswered ? 1 : 0.3, anchor: .bottomTrailing)
                .opacity(isAnswered ? 1 : 0)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(9)
    }

    private struct MiniBubble: ViewModifier {
        let color: Color

        func body(content: Content) -> some View {
            content
                .font(.system(size: 11, weight: .bold))
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(color, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        }
    }
}

/// Kousek Ovládacího centra s tlačítkem na nový výdaj.
private struct ControlCard: View {
    let isPressed: Bool

    var body: some View {
        HStack(spacing: 7) {
            tile("wifi", isOurs: false)
            tile("plus", isOurs: true)
                .scaleEffect(isPressed ? 1.16 : 1)
            tile("flashlight.off.fill", isOurs: false)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(LinearGradient(colors: [Color(hex: 0x3A4152), Color(hex: 0x1B2030)], startPoint: .top, endPoint: .bottom))
    }

    private func tile(_ symbol: String, isOurs: Bool) -> some View {
        Image(systemName: symbol)
            .font(.system(size: isOurs ? 17 : 11, weight: .bold))
            .foregroundStyle(isOurs ? SkrblaTheme.ink : .white.opacity(0.8))
            .frame(width: isOurs ? 38 : 24, height: isOurs ? 38 : 24)
            .background(isOurs ? SkrblaTheme.lime : .white.opacity(0.18), in: Circle())
    }
}

/// Bubliny se zlehka pohupují, každá jinak.
private struct Floating: ViewModifier {
    let phase: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        TimelineView(.animation(minimumInterval: 1 / 40, paused: reduceMotion)) { timeline in
            content.offset(y: reduceMotion ? 0 : sin(timeline.date.timeIntervalSinceReferenceDate * 1.5 + phase * 1.6) * 4)
        }
    }
}

/// Mince, které se na uvítanou vysypou z oblohy. Kreslí se za maskotem.
struct CoinRain: View {
    /// Kdy začnou padat, předtím je na obrazovce ještě stará scéna.
    private static let delay = 0.6
    /// Jak dlouho přibývají nové.
    private static let length = 4.0

    @State private var start = Date()
    @State private var isOver = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(paused: reduceMotion || isOver)) { timeline in
            let time = timeline.date.timeIntervalSince(start) - Self.delay
            Canvas { context, size in
                guard !reduceMotion, !isOver, time > 0 else { return }
                for index in 0..<18 {
                    let fall = 1.3 + scatter(index, 2) * 0.9, first = scatter(index, 3) * fall
                    let lap = ((time - first) / fall).rounded(.down)
                    guard lap >= 0, first + lap * fall < Self.length else { continue }
                    let share = (time - first) / fall - lap
                    let diameter = 17 + scatter(index, 4) * 12
                    let turn = cos(time * (4 + scatter(index, 5) * 4) + Double(index))
                    let lane = scatter(index + Int(lap) * 18, 1)
                    CoinHeap.drawCoin(
                        context, center: CGPoint(x: lane * size.width, y: -40 + share * share * (size.height + 40)),
                        width: max(2.5, diameter * abs(turn)), height: diameter, angle: 0
                    )
                }
            }
        }
        .frame(width: 400, height: 520)
        .mask { LinearGradient(stops: [.init(color: .black, location: 0.86), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom) }
        .position(x: 180, y: 90)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task {
            try? await Task.sleep(for: .seconds(Self.delay + Self.length + 2.4))
            isOver = true
        }
    }
}

/// Hromada, ze které maskot kouká. Kreslí se jednou.
private struct CoinHeap: View, Equatable {
    static let height: CGFloat = 190

    var body: some View {
        Canvas { context, size in
            let ground = size.height * 0.72, rows = 9
            var shade = context
            shade.addFilter(.blur(radius: 7))
            shade.fill(
                Path(ellipseIn: CGRect(x: size.width * 0.05, y: ground - 8, width: size.width * 0.9, height: 54)), with: .color(SkrblaTheme.ink.opacity(0.25))
            )
            // Zezadu dopředu: zadní řada kreslí hřeben, přední obloukem uzavře kopec dole.
            for row in 0..<rows {
                let depth = Double(row) / Double(rows - 1)
                let reach = size.width * (0.36 + 0.06 * sin(depth * .pi))
                for index in 0..<11 {
                    let seed = row * 31 + index
                    let share = ((Double(index) + 0.5 + (scatter(seed, 1) - 0.5) * 0.7) / 11) * 2 - 1
                    let lift = 100 - depth * 116
                    Self.drawCoin(
                        context, center: CGPoint(
                            x: size.width / 2 + share * reach, y: ground - lift * (1 - share * share) + (scatter(seed, 2) - 0.5) * 9
                        ),
                        width: 38 + depth * 8, height: 24 + scatter(seed, 3) * 13, angle: (scatter(seed, 4) - 0.5) * 56
                    )
                }
            }
        }
    }

    static func drawCoin(_ context: GraphicsContext, center: CGPoint, width: CGFloat, height: CGFloat, angle: Double) {
        var coin = context
        coin.translateBy(x: center.x, y: center.y)
        coin.rotate(by: .degrees(angle))
        let face = CGRect(x: -width / 2, y: -height / 2, width: width, height: height)
        let ink = Color(hex: 0x1E1931)
        coin.fill(Path(ellipseIn: face.offsetBy(dx: 0, dy: 4)), with: .color(Color(hex: 0xA5640C)))
        coin.stroke(Path(ellipseIn: face.offsetBy(dx: 0, dy: 4)), with: .color(ink), lineWidth: 2.4)
        coin.fill(Path(ellipseIn: face), with: .linearGradient(
            Gradient(colors: [Color(hex: 0xFFE68A), Color(hex: 0xF2B632), Color(hex: 0xCF8A1B)]),
            startPoint: CGPoint(x: 0, y: face.minY), endPoint: CGPoint(x: 0, y: face.maxY)
        ))
        coin.stroke(Path(ellipseIn: face.insetBy(dx: width * 0.15, dy: height * 0.15)), with: .color(Color(hex: 0xFFF3B8).opacity(0.85)), lineWidth: 1.6)
        coin.stroke(Path(ellipseIn: face), with: .color(ink), lineWidth: 2.4)
    }
}
