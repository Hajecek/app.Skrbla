//
//  AnalyticsCharts.swift
//  Skrbla
//
//  Grafy společné pro přehled Analýz i jejich detail.
//

import SwiftUI

enum AnalyticsChartStyle: String, CaseIterable, Identifiable {
    case line
    case bars
    case donut

    var id: String { rawValue }

    @ViewBuilder
    var icon: some View {
        switch self {
        case .line: ZigzagIcon()
        case .bars: Image(systemName: "chart.bar.fill")
        case .donut: Image(systemName: "chart.pie.fill")
        }
    }

    var title: String {
        switch self {
        case .line: return "Průběh"
        case .bars: return "Sloupce"
        case .donut: return "Podíly"
        }
    }
}

/// Hladká křivka, která mezi body nikdy nepřestřelí (Fritsch–Carlson).
/// Nakreslená přímo, protože první načtení Swift Charts zastavilo animaci otevření.
private struct MonotoneCurve: Shape {
    let points: [AnalyticsData.Point]
    let lastIndex: Int
    let domain: ClosedRange<Double>
    var isClosed = false

    static func y(_ value: Double, in domain: ClosedRange<Double>, height: CGFloat) -> CGFloat {
        height * (domain.upperBound - value) / (domain.upperBound - domain.lowerBound)
    }

    func path(in rect: CGRect) -> Path {
        let places = points.map {
            CGPoint(
                x: rect.width * CGFloat($0.id) / CGFloat(max(lastIndex, 1)),
                y: Self.y($0.value, in: domain, height: rect.height)
            )
        }
        guard let first = places.first, let last = places.last else { return Path() }

        let slopes = zip(places, places.dropFirst()).map { ($1.y - $0.y) / max($1.x - $0.x, 0.001) }
        let tangents = places.indices.map { index -> CGFloat in
            guard index > 0 else { return slopes.first ?? 0 }
            guard index < slopes.count else { return slopes.last ?? 0 }
            let (before, after) = (slopes[index - 1], slopes[index])
            return before * after > 0 ? 2 * before * after / (before + after) : 0
        }

        return Path { path in
            path.move(to: first)
            // Jediný bod se díky kulatému konci nakreslí jako tečka.
            if places.count == 1 { path.addLine(to: first) }
            for index in places.indices.dropLast() {
                let (from, to) = (places[index], places[index + 1])
                let third = (to.x - from.x) / 3
                path.addCurve(
                    to: to,
                    control1: CGPoint(x: from.x + third, y: from.y + tangents[index] * third),
                    control2: CGPoint(x: to.x - third, y: to.y - tangents[index + 1] * third)
                )
            }
            if isClosed {
                path.addLine(to: CGPoint(x: last.x, y: rect.height))
                path.addLine(to: CGPoint(x: first.x, y: rect.height))
                path.closeSubpath()
            }
        }
    }
}

/// Průběžný součet období a za ním šedě období předchozí.
struct AnalyticsLineChart: View {
    private let current: [AnalyticsData.Point]
    private let previous: [AnalyticsData.Point]
    private let count: Int
    private let showsValues: Bool

    init(current: [AnalyticsData.Point], previous: [AnalyticsData.Point], count: Int, showsValues: Bool = false) {
        self.current = current
        self.count = count
        self.showsValues = showsValues
        // Delší předchozí měsíc by z grafu přetekl; jeho poslední den proto drží celý součet.
        let visible = previous.prefix(max(count, 2))
        if let last = previous.last, let edge = visible.last, last.id > edge.id {
            self.previous = visible.dropLast() + [.init(id: edge.id, value: last.value)]
        } else {
            self.previous = Array(visible)
        }
    }

    /// Prázdné období ukáže aspoň to předchozí.
    private var isEmpty: Bool { current.allSatisfy { $0.value == 0 } }
    private var hasPrevious: Bool { previous.contains { $0.value != 0 } }

    private var domain: ClosedRange<Double> {
        let values = (current + previous).map(\.value) + [0]
        let low = values.min() ?? 0
        let high = values.max() ?? 0
        guard high > low else { return -1...1 }
        return (low - (high - low) * 0.02)...(high + (high - low) * 0.06)
    }

    private var flatLine: [AnalyticsData.Point] {
        [.init(id: 0, value: 0), .init(id: max(count - 1, 1), value: 0)]
    }

    private func shade(_ opacity: Double) -> LinearGradient {
        LinearGradient(
            colors: [Color.primary.opacity(opacity), Color.primary.opacity(0.02)],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    var body: some View {
        let domain = domain
        let muted = isEmpty ? (hasPrevious ? previous : flatLine) : previous
        let last = max(count - 1, 1)

        func curve(_ points: [AnalyticsData.Point], closed: Bool = false) -> MonotoneCurve {
            MonotoneCurve(points: points, lastIndex: last, domain: domain, isClosed: closed)
        }

        return ZStack {
            AnalyticsGrid()
            if isEmpty {
                curve(muted, closed: true).fill(shade(0.25))
            }
            if hasPrevious || isEmpty {
                curve(muted).stroke(
                    Color.primary.opacity(0.25), style: StrokeStyle(lineWidth: 1.5, lineCap: muted.count == 1 ? .round : .butt, lineJoin: .round)
                )
            }
            if !isEmpty {
                curve(current, closed: true).fill(shade(0.28))
                curve(current).stroke(
                    Color.primary, style: StrokeStyle(lineWidth: 1.8, lineCap: current.count == 1 ? .round : .butt, lineJoin: .round)
                )
            }
        }
        .overlay {
            if showsValues {
                GeometryReader { geometry in
                    valueLabels(domain: domain, size: geometry.size)
                }
            }
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func valueLabels(domain: ClosedRange<Double>, size: CGSize) -> some View {
        let currentValue = isEmpty ? nil : current.last?.value
        let previousValue = hasPrevious ? previous.last?.value : nil
        let currentY = currentValue.map { MonotoneCurve.y($0, in: domain, height: size.height) }
        let previousY = previousValue.map { MonotoneCurve.y($0, in: domain, height: size.height) }

        if let previousValue, let previousY,
           currentY.map({ abs($0 - previousY) > 28 }) ?? true {
            valueLabel(previousValue, isMuted: true)
                .frame(width: size.width - 4, alignment: .trailing)
                .offset(y: previousY - 13)
        }
        if let currentValue, let currentY {
            valueLabel(currentValue, isMuted: false)
                .frame(width: size.width - 4, alignment: .trailing)
                .offset(y: currentY - 13)
        }
    }

    private func valueLabel(_ value: Double, isMuted: Bool) -> some View {
        Text(Self.plainNumber(value))
            .font(.caption)
            .foregroundStyle(isMuted ? .secondary : .primary)
            .padding(.horizontal, 10)
            .frame(height: 26)
            .background(.background.opacity(0.75), in: RoundedRectangle(cornerRadius: 6))
            .background(.primary.opacity(0.1), in: RoundedRectangle(cornerRadius: 6))
    }

    static func plainNumber(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0)).locale(Locale(identifier: "cs_CZ")))
    }
}

private struct AnalyticsGrid: View {
    var body: some View {
        Canvas { context, size in
            var path = Path()
            let columns = size.width > 250 ? 9 : 4
            let rows = size.height > 200 ? 7 : 4
            for column in 1..<columns {
                let x = size.width * CGFloat(column) / CGFloat(columns)
                path.move(to: CGPoint(x: x, y: 0))
                path.addLine(to: CGPoint(x: x, y: size.height))
            }
            for row in 1...rows {
                let y = size.height * CGFloat(row) / CGFloat(rows)
                path.move(to: CGPoint(x: 0, y: y))
                path.addLine(to: CGPoint(x: size.width, y: y))
            }
            context.stroke(path, with: .color(.primary.opacity(0.07)), lineWidth: 1)
        }
    }
}

struct AnalyticsBarChart: View {
    let points: [AnalyticsData.Point]
    var color: Color = .primary
    var negativeColor: Color?
    /// Místo prázdných dnů slabé sloupky přes celou výšku.
    var showsPlaceholders = false

    var body: some View {
        let high = max(points.map(\.value).max() ?? 0, 0)
        let low = min(points.map(\.value).min() ?? 0, 0)
        let range = high > low ? high - low : 1

        GeometryReader { geometry in
            let step = geometry.size.width / CGFloat(max(points.count, 1))
            let width = min(max(step * 0.35, 2), 28)
            let height = geometry.size.height
            let zero = height * high / range

            ForEach(points) { point in
                let x = step * (CGFloat(point.id) + 0.5)
                if showsPlaceholders {
                    RoundedRectangle(cornerRadius: min(width / 2, 5))
                        .fill(
                            LinearGradient(
                                colors: [.primary.opacity(0.1), .primary.opacity(0.02)],
                                startPoint: .bottom, endPoint: .top
                            )
                        )
                        .frame(width: width, height: height)
                        .position(x: x, y: height / 2)
                }
                if point.value != 0 {
                    let length = max(height * abs(point.value) / range, 2)
                    RoundedRectangle(cornerRadius: min(width / 2, 5))
                        .fill(point.value < 0 ? negativeColor ?? color : color)
                        .frame(width: width, height: length)
                        .position(x: x, y: point.value > 0 ? zero - length / 2 : zero + length / 2)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// Klikatá čára na přepínači grafů; SF Symbols ji bez os nemají.
struct ZigzagIcon: View {
    var body: some View {
        Path { path in
            path.move(to: CGPoint(x: 1, y: 10))
            path.addLine(to: CGPoint(x: 5, y: 5))
            path.addLine(to: CGPoint(x: 8, y: 9))
            path.addLine(to: CGPoint(x: 11.5, y: 3.5))
            path.addLine(to: CGPoint(x: 13, y: 6))
            path.addLine(to: CGPoint(x: 16, y: 1))
        }
        .stroke(style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
        .frame(width: 17, height: 11)
    }
}

/// Prstenec dvou největších kategorií; zbytek je šedý.
struct AnalyticsDonut: View {
    struct Slice: Identifiable {
        let id: Int
        let color: Color
        let range: ClosedRange<CGFloat>
    }

    let slices: [Slice]
    let lineWidth: CGFloat

    init(groups: [AnalyticsData.Group], lineWidth: CGFloat) {
        self.lineWidth = lineWidth
        slices = Self.slices(groups)
    }

    static func slices(_ groups: [AnalyticsData.Group]) -> [Slice] {
        let total = groups.reduce(0) { $0 + abs($1.total) }
        guard total > 0 else { return [] }
        // Samotná třetí kategorie šedou „ostatní“ nepotřebuje.
        let coloredCount = groups.count == 3 ? 3 : 2
        var parts = groups.prefix(coloredCount).map { (color: $0.category.color, share: abs($0.total) / total) }
        let rest = groups.dropFirst(coloredCount).reduce(0) { $0 + abs($1.total) } / total
        if rest > 0 { parts.append((color: .gray.opacity(0.75), share: rest)) }

        let gap: CGFloat = parts.count > 1 ? 0.008 : 0
        var position: CGFloat = 0
        return parts.enumerated().map { index, part in
            let start = position + gap / 2
            position += part.share
            return Slice(id: index, color: part.color, range: start...max(position - gap / 2, start + 0.002))
        }
    }

    var body: some View {
        ZStack {
            if slices.isEmpty {
                Circle().stroke(.primary.opacity(0.22), lineWidth: lineWidth)
            }
            ForEach(slices) { slice in
                Circle()
                    .trim(from: slice.range.lowerBound, to: slice.range.upperBound)
                    .stroke(slice.color, lineWidth: lineWidth)
                    .rotationEffect(.degrees(-90))
            }
        }
        .padding(lineWidth / 2)
        .accessibilityHidden(true)
    }
}

/// „▲ 617 Kč“; jestli je růst dobrá zpráva, záleží na ukazateli.
struct AnalyticsChange: View {
    let value: Double
    let metric: AnalyticsMetric

    static func isGood(_ value: Double, _ metric: AnalyticsMetric) -> Bool {
        metric == .expenses ? value < 0 : value > 0
    }

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: value > 0 ? "arrowtriangle.up.fill" : "arrowtriangle.down.fill")
                .font(.system(size: 8))
            Text(SkrblaTheme.formatCurrency(abs(value)))
        }
        .foregroundStyle(Self.isGood(value, metric) ? SkrblaTheme.mint : SkrblaTheme.coral)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("O \(SkrblaTheme.formatCurrency(abs(value))) \(value > 0 ? "více" : "méně") než v předchozím období")
    }
}
