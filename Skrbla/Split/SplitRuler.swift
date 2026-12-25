//
//  SplitRuler.swift
//  Skrbla
//
//  Posuvné pravítko pod koulemi. Scrollováním do stran se jednomu člověku přidává nebo ubírá.
//

import SwiftUI

/// Převod mezi částkou a místem na pravítku. Všechno v haléřích.
struct SplitScale: Equatable {
    let range: ClosedRange<Int>
    let equal: Int
    /// Kolik bodů je jeden haléř. Celé pravítko má nejvýš 2 400 bodů, ať se dá projet pár tahy.
    let density: CGFloat
    /// Na kolik se částka při scrollování zaokrouhluje.
    let unit: Int
    /// Vzdálenost čárek a popsaných čárek.
    let minor: Int
    let major: Int

    init(range: ClosedRange<Int>, equal: Int) {
        self.range = range
        self.equal = equal
        let span = CGFloat(max(1, range.upperBound - range.lowerBound))
        let density = min(0.12, 2400 / span)
        self.density = density
        let steps = (0...9).flatMap { power -> [Int] in
            let base = Int(pow(10, Double(power)))
            return [10 * base, 50 * base]
        }
        func step(_ points: CGFloat, from least: Int) -> Int {
            steps.first { $0 >= least && CGFloat($0) * density >= points } ?? steps[steps.count - 1]
        }
        // U drobných po deseti haléřích, jinak po korunách.
        unit = step(1.9, from: span < 2_000 ? 10 : 100)
        let minor = step(8, from: 10)
        self.minor = minor
        major = [2, 5, 10].map { $0 * minor }.first { CGFloat($0) * density >= 64 } ?? minor * 10
    }

    var length: CGFloat { CGFloat(range.upperBound - range.lowerBound) * density }

    func x(_ cents: Int) -> CGFloat { CGFloat(cents - range.lowerBound) * density }

    func cents(at x: CGFloat) -> Int {
        if x <= 0 { return range.lowerBound }
        if x >= length { return range.upperBound }
        let exact = CGFloat(range.lowerBound) + x / density
        // Rovný díl přitahuje.
        if range.contains(equal), abs(exact - CGFloat(equal)) * density < 5 { return equal }
        return clamped(Int((exact / CGFloat(unit)).rounded()) * unit)
    }

    func clamped(_ cents: Int) -> Int { min(max(cents, range.lowerBound), range.upperBound) }
}

/// Dojezd skončí vždycky na celé částce.
private struct SplitSnap: ScrollTargetBehavior {
    let scale: SplitScale

    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        target.rect.origin.x = scale.x(scale.cents(at: target.rect.minX))
    }
}

struct SplitRuler: View {
    let cents: Int
    let scale: SplitScale
    /// O kolik částku posune plus a minus.
    let step: Int
    let label: String
    let onChange: (Int) -> Void

    @State private var position = ScrollPosition()
    @State private var offset: CGFloat = 0
    /// Pravítkem hýbe prst nebo jeho dojezd, ne tlačítko.
    @State private var isScrolling = false

    static let height: CGFloat = 50

    init(cents: Int, scale: SplitScale, step: Int = 100, label: String, onChange: @escaping (Int) -> Void) {
        self.cents = cents
        self.scale = scale
        self.step = step
        self.label = label
        self.onChange = onChange
        _offset = State(initialValue: scale.x(cents))
    }

    var body: some View {
        HStack(spacing: 10) {
            nudge("minus", -step)
            ruler
            nudge("plus", step)
        }
        .frame(height: Self.height)
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue(SkrblaTheme.formatCurrency(Double(cents) / 100))
        .accessibilityAdjustableAction { onChange(scale.clamped(cents + ($0 == .increment ? scale.minor : -scale.minor))) }
        .sensoryFeedback(.selection, trigger: cents / scale.minor)
        .sensoryFeedback(.impact(weight: .medium), trigger: isAtStop) { _, new in new }
    }

    private var isAtStop: Bool { cents == scale.equal || cents == scale.range.lowerBound || cents == scale.range.upperBound }

    private var ruler: some View {
        GeometryReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                Color.clear
                    .frame(width: proxy.size.width + scale.length, height: Self.height)
                    .contentShape(Rectangle())
            }
            .scrollPosition($position)
            .scrollTargetBehavior(SplitSnap(scale: scale))
            .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.x } action: { _, x in
                offset = x
                if isScrolling { report(x) }
            }
            .onScrollPhaseChange { _, phase in
                isScrolling = phase == .tracking || phase == .interacting || phase == .decelerating
            }
            .onAppear { position.scrollTo(x: scale.x(cents)) }
            .onChange(of: cents) {
                guard !isScrolling else { return }
                withAnimation(.snappy(duration: 0.25)) { position.scrollTo(x: scale.x(cents)) }
            }
            .background { ticks.allowsHitTesting(false) }
            .overlay {
                Capsule()
                    .fill(SkrblaTheme.lime)
                    .frame(width: 4, height: 32)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .allowsHitTesting(false)
            }
        }
        .mask {
            LinearGradient(
                stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.18), .init(color: .black, location: 0.82), .init(color: .clear, location: 1)],
                startPoint: .leading, endPoint: .trailing
            )
        }
    }

    private func report(_ x: CGFloat) {
        let next = scale.cents(at: x)
        if next != cents { onChange(next) }
    }

    private var ticks: some View {
        Canvas { context, size in
            let middle = size.width / 2
            func place(_ value: Int) -> CGFloat { middle + scale.x(value) - offset }
            let reach = middle / scale.density
            let center = CGFloat(scale.range.lowerBound) + offset / scale.density
            let first = max(scale.range.lowerBound, Int(center - reach)) / scale.minor
            let last = min(scale.range.upperBound, Int(center + reach)) / scale.minor
            guard first <= last else { return }
            for index in first...last {
                let value = index * scale.minor
                guard scale.range.contains(value) || value == 0 else { continue }
                let x = place(value), isMajor = value % scale.major == 0
                // Čárky pod ukazatelem se zvednou.
                let lift = max(0, 1 - abs(x - middle) / 46)
                let height = (isMajor ? 20 : 12) + 9 * lift * lift
                context.fill(
                    Path(roundedRect: CGRect(x: x - 1, y: 16 - height / 2, width: 2, height: height), cornerRadius: 1),
                    with: .color(.white.opacity(isMajor ? 0.75 : 0.28 + 0.3 * lift))
                )
                if isMajor {
                    context.draw(
                        Text(SkrblaTheme.formatCurrency(Double(value) / 100))
                            .font(.system(size: 10, weight: .medium)).foregroundStyle(.white.opacity(0.5)),
                        at: CGPoint(x: x, y: 42)
                    )
                }
            }
            if scale.range.contains(scale.equal) {
                // Kde je rovný díl.
                context.fill(Path(ellipseIn: CGRect(x: place(scale.equal) - 2.5, y: 31, width: 5, height: 5)), with: .color(SkrblaTheme.lime))
            }
        }
    }

    private func nudge(_ icon: String, _ delta: Int) -> some View {
        let isOff = delta < 0 ? cents <= scale.range.lowerBound : cents >= scale.range.upperBound
        return Button { onChange(scale.clamped(cents + delta)) } label: {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.white.opacity(isOff ? 0.3 : 1))
                .frame(width: 34, height: 34)
                .background(.white.opacity(0.12), in: Circle())
                .contentShape(Circle().inset(by: -5))
        }
        .buttonStyle(SkrblaPressStyle())
        .buttonRepeatBehavior(.enabled)
        .disabled(isOff)
        .frame(maxHeight: .infinity, alignment: .top)
    }
}
