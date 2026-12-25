//
//  ExpenseFormMotion.swift
//  Skrbla
//
//  Pohyblivé části formuláře transakce: kolotoč kategorií, záře a mince.
//

import SwiftUI

/// Kde kolotoč právě je, i mezi dvěma kategoriemi. Čte ho jen pozadí,
/// aby se při tažení nepřekresloval celý formulář.
@Observable
final class CategoryCarouselPosition {
    var value: CGFloat

    init(_ category: ExpenseCategory) {
        value = CGFloat(ExpenseCategoryCarousel.index(of: category))
    }
}

/// Kategorie, které se táhnou prstem; prostřední je vybraná a největší.
struct ExpenseCategoryCarousel: View {
    @Binding var selection: ExpenseCategory
    let position: CategoryCarouselPosition

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Výchozí „Ostatní“ je uprostřed, nejběžnější kategorie má hned vedle sebe.
    static let order: [ExpenseCategory] = [
        .housing, .transport, .food, .other, .shopping, .entertainment, .health, .subscriptions
    ]

    static func index(of category: ExpenseCategory) -> Int {
        order.firstIndex(of: category) ?? 0
    }

    private static let pitch: CGFloat = 78
    private static let diameter: CGFloat = 84

    var body: some View {
        VStack(spacing: 4) {
            SnapCarousel(ids: Self.order, centered: $selection, pitch: Self.pitch) {
                position.value = $0
            } item: {
                item($0)
            }
            .scrollClipDisabled()
            .frame(height: 100)

            Text(selection.rawValue)
                .font(.headline)
                .id(selection.rawValue)
                .transition(reduceMotion ? .opacity : AnyTransition(.blurReplace))
                .accessibilityHidden(true)
        }
        .animation(.smooth(duration: 0.22), value: selection)
        .sensoryFeedback(.selection, trigger: selection)
    }

    private func item(_ category: ExpenseCategory) -> some View {
        let isFlat = reduceMotion
        return Button {
            selection = category
        } label: {
            Image(systemName: category.systemImage)
                .font(.system(size: 34, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: Self.diameter, height: Self.diameter)
                .background(category.color.gradient, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(SkrblaPressStyle())
        .frame(height: 100)
        .visualEffect { content, proxy in
            // Vzdálenost od středu kolotoče v počtu ikon, vlevo záporná.
            let center = proxy.bounds(of: .scrollView(axis: .horizontal))?.midX ?? proxy.size.width / 2
            let distance = (proxy.size.width / 2 - center) / proxy.size.width
            let amount = min(abs(distance), 3)
            return content
                .scaleEffect(1 - min(amount, 1) * 0.4 - max(0, amount - 1) * 0.07)
                .rotation3DEffect(.degrees(isFlat ? 0 : max(-1, min(1, distance)) * -28), axis: (0, 1, 0), perspective: 0.5)
                .offset(y: isFlat ? 0 : amount * amount * 2.5)
                .opacity(1 - amount * 0.24)
        }
        .accessibilityLabel(category.rawValue)
        .accessibilityAddTraits(category == selection ? .isSelected : [])
    }
}

/// Vodorovná řada stejně širokých položek, která zacvakává na střed.
/// Posun se počítá z rozteče, takže sedí i při prvním rozložení a při změně šířky.
/// Výběr mění jen prst nebo klepnutí, nikdy samotné rozložení.
struct SnapCarousel<ID: Hashable, Item: View>: View {
    let ids: [ID]
    @Binding var centered: ID
    let pitch: CGFloat
    /// Průběžná poloha v počtu položek, i mezi dvěma.
    var onMove: (CGFloat) -> Void = { _ in }
    @ViewBuilder let item: (ID) -> Item

    @State private var position: ScrollPosition
    @State private var isDragged = false
    @State private var nearest: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(
        ids: [ID], centered: Binding<ID>, pitch: CGFloat,
        onMove: @escaping (CGFloat) -> Void = { _ in }, @ViewBuilder item: @escaping (ID) -> Item
    ) {
        self.ids = ids
        _centered = centered
        self.pitch = pitch
        self.onMove = onMove
        self.item = item
        let index = ids.firstIndex(of: centered.wrappedValue) ?? 0
        _nearest = State(initialValue: index)
        _position = State(initialValue: ScrollPosition(x: CGFloat(index) * pitch))
    }

    var body: some View {
        GeometryReader { geometry in
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 0) {
                    ForEach(ids, id: \.self) { id in
                        item(id).frame(width: pitch)
                    }
                }
                .frame(width: CGFloat(ids.count) * pitch, alignment: .leading)
                // Díky okrajům dojede na střed i krajní položka.
                .padding(.horizontal, max(0, (geometry.size.width - pitch) / 2))
            }
            .scrollTargetBehavior(PitchSnap(pitch: pitch))
            .scrollPosition($position)
            .onScrollPhaseChange { _, phase in
                switch phase {
                case .tracking, .interacting, .decelerating: isDragged = true
                default: isDragged = false
                }
            }
            // Na šířku začíná posun záporně o okraj u kamery.
            .onScrollGeometryChange(for: CGFloat.self) { ($0.contentOffset.x + $0.contentInsets.leading) / pitch } action: { _, value in
                onMove(value)
                nearest = min(max(Int(value.rounded()), 0), ids.count - 1)
                if isDragged, ids[nearest] != centered { centered = ids[nearest] }
            }
            // Se šířkou se mění okraj před první položkou a systém by o stejný kus posunul i řadu.
            .onChange(of: geometry.size.width) {
                guard !isDragged, let index = ids.firstIndex(of: centered) else { return }
                position.scrollTo(x: CGFloat(index) * pitch)
            }
            .onChange(of: centered) { _, new in
                guard !isDragged, let index = ids.firstIndex(of: new), index != nearest else { return }
                withAnimation(reduceMotion ? nil : .smooth(duration: 0.4)) {
                    position.scrollTo(x: CGFloat(index) * pitch)
                }
            }
        }
    }

    private struct PitchSnap: ScrollTargetBehavior {
        let pitch: CGFloat

        func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
            target.rect.origin.x = (target.rect.minX / pitch).rounded() * pitch
        }
    }
}

/// Záře, která při tažení kolotoče plynule přechází z barvy do barvy a putuje s ním.
struct ExpenseFormBackdrop: View {
    let position: CategoryCarouselPosition
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let order = ExpenseCategoryCarousel.order
        let last = CGFloat(order.count - 1)
        let value = min(max(position.value, 0), last)
        let lower = Int(value)
        let upper = min(lower + 1, order.count - 1)
        ZStack {
            PanelStyle.background(colorScheme)
            CategoryGlow(
                color: order[lower].color.mix(with: order[upper].color, by: value - CGFloat(lower)),
                centerX: 0.25 + 0.5 * value / last
            )
        }
    }
}

/// Mince: příjem padá shora a odráží se od částky, výdaj od ní vystřelí a spadne.
struct CoinBurst: View {
    let kind: ExpenseKind
    /// Každá změna spustí nové mince.
    let trigger: Int
    /// Jak vysoko nad středem se padající mince odrazí.
    var reach = 24.0

    @State private var start: Date?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let count = 22
    private static let duration = 1.7
    private static let gravity = 1500.0

    var body: some View {
        TimelineView(.animation(paused: start == nil)) { timeline in
            Canvas { context, size in
                guard let start else { return }
                let elapsed = timeline.date.timeIntervalSince(start)
                for index in 0..<Self.count {
                    draw(index, elapsed: elapsed, in: size, context: context)
                }
            }
        }
        .frame(width: 400, height: 700)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: trigger) { if !reduceMotion { start = Date() } }
        .task(id: start) {
            guard start != nil else { return }
            try? await Task.sleep(for: .seconds(Self.duration))
            if !Task.isCancelled { start = nil }
        }
    }

    /// Poloha od středu částky a krytí mince v čase `time` od jejího vypuštění.
    private func flight(_ time: Double, random: (Double) -> Double) -> (x: Double, y: Double, opacity: Double) {
        let side = random(2) * 2 - 1
        let gravity = Self.gravity
        if kind == .expense {
            let y = -(380 + random(3) * 330) * time + gravity * time * time / 2
            return (side * 210 * time, y, min(1, time * 12) * min(1, max(0, (1.1 - time) * 4)))
        }
        // Pád na horní hranu částky nebo velké mince a jeden odskok do strany.
        let height = 270 + random(3) * 60
        let floor = -reach
        let impact = (2 * height / gravity).squareRoot()
        let lane = side * 120
        guard time > impact else {
            return (lane, floor - height + gravity * time * time / 2, min(1, time * 8))
        }
        let after = time - impact
        let y = floor - gravity * impact * (0.3 + random(7) * 0.2) * after + gravity * after * after / 2
        return (lane + side * 130 * after, y, min(1, max(0, (0.6 - after) * 4)))
    }

    private func draw(_ index: Int, elapsed: Double, in size: CGSize, context: GraphicsContext) {
        // Stálá „náhoda“: každá mince má v každém snímku stejnou dráhu.
        func random(_ salt: Double) -> Double {
            let value = sin(Double(index) * 12.9898 + salt * 78.233) * 43758.5453
            return value - value.rounded(.down)
        }
        let time = elapsed - random(1) * 0.35
        guard time > 0 else { return }
        let place = flight(time, random: random)
        guard place.opacity > 0 else { return }

        let diameter = 16 + random(4) * 12
        // Otáčení kolem svislé osy, z boku je vidět hrana.
        let angle = random(5) * .pi + time * (7 + random(6) * 7)
        let width = max(2, diameter * abs(cos(angle)))
        let edge = diameter * 0.16 * abs(sin(angle))
        let face = CGRect(
            x: size.width / 2 + place.x - width / 2, y: size.height / 2 + place.y - diameter / 2,
            width: width, height: diameter
        )
        var context = context
        context.opacity = place.opacity
        context.fill(Path(ellipseIn: face.offsetBy(dx: edge, dy: 0)), with: .color(Color(hex: 0x8A6414)))
        context.fill(Path(ellipseIn: face), with: .linearGradient(
            Gradient(colors: [Color(hex: 0xFFE9A8), SkrblaTheme.mustard, Color(hex: 0xB9821F)]),
            startPoint: CGPoint(x: face.minX, y: face.minY), endPoint: CGPoint(x: face.maxX, y: face.maxY)
        ))
        context.stroke(
            Path(ellipseIn: face.insetBy(dx: width * 0.17, dy: diameter * 0.17)),
            with: .color(Color(hex: 0x8A6414).opacity(0.7)), lineWidth: 1.2
        )
    }
}

/// Příjem částku nadhodí, výdaj ji stlačí dolů; za ní se rozběhne vlna v barvě typu.
struct AmountKick: ViewModifier {
    let kind: ExpenseKind
    let trigger: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct Kick {
        var offset: CGFloat = 0
        var scale: CGFloat = 1
    }

    private struct Wave {
        var scale: CGFloat = 0.2
        var opacity: Double = 0
    }

    func body(content: Content) -> some View {
        let strength: CGFloat = reduceMotion ? 0 : 1
        let direction: CGFloat = kind == .income ? -1 : 1
        content
            .keyframeAnimator(initialValue: Kick(), trigger: trigger) { view, kick in
                view.scaleEffect(kick.scale).offset(y: kick.offset)
            } keyframes: { _ in
                KeyframeTrack(\.offset) {
                    CubicKeyframe(direction * 16 * strength, duration: 0.16)
                    SpringKeyframe(0, duration: 0.6, spring: .bouncy)
                }
                KeyframeTrack(\.scale) {
                    CubicKeyframe(1 - direction * 0.08 * strength, duration: 0.16)
                    SpringKeyframe(1, duration: 0.6, spring: .bouncy)
                }
            }
            .background {
                Circle()
                    .strokeBorder(kind == .income ? SkrblaTheme.mint : SkrblaTheme.coral, lineWidth: 22)
                    .blur(radius: 14)
                    .frame(width: 300, height: 300)
                    .keyframeAnimator(initialValue: Wave(), trigger: trigger) { view, wave in
                        view.scaleEffect(wave.scale).opacity(wave.opacity)
                    } keyframes: { _ in
                        KeyframeTrack(\.scale) {
                            MoveKeyframe(0.2)
                            CubicKeyframe(1.7, duration: 0.8)
                        }
                        KeyframeTrack(\.opacity) {
                            CubicKeyframe(0.55 * strength, duration: 0.15)
                            CubicKeyframe(0, duration: 0.65)
                        }
                    }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
    }
}

/// Část formuláře přiletí se zpožděním podle pořadí.
struct FormEntrance: ViewModifier {
    let order: Int
    let isShown: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let isMoving = !isShown && !reduceMotion
        content
            .scaleEffect(isMoving ? 0.94 : 1)
            .offset(y: isMoving ? 36 : 0)
            .opacity(isShown ? 1 : 0)
            .animation(
                reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.5, dampingFraction: 0.78).delay(Double(order) * 0.06),
                value: isShown
            )
    }
}
