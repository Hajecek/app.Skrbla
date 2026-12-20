//
//  AssistantBreakdownCard.swift
//  Skrbla
//
//  Odpověď asistenta na to, za co odchází peníze. Klepnutím na výseč nebo řádek
//  se kategorie otevře a ukáže konkrétní výdaje.
//

import SwiftUI

struct AssistantBreakdownCard: View {
    let breakdown: AssistantBreakdown

    @Environment(\.openExpense) private var openExpense
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isDrawn = false
    @State private var selected: ExpenseCategory?
    @State private var showsAllCategories = false
    @State private var showsAllEntries = false

    private static let visibleCategories = 4
    private static let visibleEntries = 3
    private static let ringSize: CGFloat = 196
    private static let ringWidth: CGFloat = 22

    private var selectedSlice: AssistantBreakdown.Slice? {
        breakdown.slices.first { $0.category == selected }
    }

    private var rows: ArraySlice<AssistantBreakdown.Slice> {
        breakdown.slices.prefix(showsAllCategories ? breakdown.slices.count : Self.visibleCategories)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text(breakdown.title)
                .font(.system(size: 17))

            ring.frame(maxWidth: .infinity)

            VStack(spacing: 4) {
                ForEach(Array(rows.enumerated()), id: \.element.id) { index, slice in
                    row(slice, order: index)
                }
                let hidden = breakdown.slices.count - rows.count
                if hidden > 0 {
                    moreButton("Všechny kategorie (\(breakdown.slices.count))") { showsAllCategories = true }
                        .opacity(isDrawn ? 1 : 0)
                        .animation(appearing(order: rows.count), value: isDrawn)
                }
            }
        }
        .onAppear { isDrawn = true }
        .sensoryFeedback(.selection, trigger: selected)
    }

    private func appearing(order: Int) -> Animation? {
        reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.8).delay(0.35 + 0.08 * Double(order))
    }

    private func change(_ update: () -> Void) {
        withAnimation(reduceMotion ? nil : .spring(response: 0.4, dampingFraction: 0.82), update)
    }

    private func toggle(_ category: ExpenseCategory) {
        change {
            selected = selected == category ? nil : category
            showsAllEntries = false
            // Výseč může patřit kategorii, která v seznamu ještě není vidět.
            if selected != nil, !rows.contains(where: { $0.category == category }) { showsAllCategories = true }
        }
    }

    // MARK: - Prstenec

    private var ring: some View {
        let gap = breakdown.slices.count > 1 ? 0.004 : 0

        return ZStack {
            Circle().stroke(.primary.opacity(0.08), lineWidth: Self.ringWidth)

            ForEach(Array(breakdown.slices.enumerated()), id: \.element.id) { index, slice in
                let start = breakdown.slices.prefix(index).reduce(0) { $0 + $1.share }
                let isSelected = selected == slice.category
                Circle()
                    .trim(
                        from: isDrawn ? start + gap : 0,
                        to: isDrawn ? max(start + slice.share - gap, start + gap + 0.002) : 0
                    )
                    .stroke(slice.category.color, lineWidth: Self.ringWidth + (isSelected ? 8 : 0))
                    .rotationEffect(.degrees(-90))
                    .opacity(selected == nil || isSelected ? 1 : 0.25)
            }
            .animation(reduceMotion ? nil : .smooth(duration: 1).delay(0.2), value: isDrawn)

            ringLabel
        }
        .padding(Self.ringWidth / 2 + 4)
        .frame(width: Self.ringSize, height: Self.ringSize)
        .contentShape(Circle())
        .gesture(SpatialTapGesture().onEnded { tapRing(at: $0.location) })
        // Totéž nabízejí řádky pod prstencem.
        .accessibilityHidden(true)
    }

    private var ringLabel: some View {
        let amount = selectedSlice?.total ?? breakdown.total
        let shown = isDrawn || reduceMotion ? amount.rounded() : 0

        return VStack(spacing: 2) {
            Text(selectedSlice?.category.rawValue ?? "Celkem")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.secondary)
                .contentTransition(.opacity)
            Text(SkrblaTheme.formatCurrency(shown))
                .font(.system(size: 23, weight: .bold))
                .monospacedDigit()
                .contentTransition(.numericText(value: shown))
            if let selectedSlice {
                Text(percent(selectedSlice.share))
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(selectedSlice.category.color)
                    .transition(.blurReplace)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .padding(.horizontal, Self.ringWidth)
        .animation(reduceMotion ? nil : .smooth(duration: 0.9).delay(0.2), value: isDrawn)
    }

    private func tapRing(at point: CGPoint) {
        let x = point.x - Self.ringSize / 2
        let y = point.y - Self.ringSize / 2
        // Klepnutí doprostřed výběr zruší.
        guard hypot(x, y) > Self.ringSize / 2 - Self.ringWidth * 2 else {
            change { selected = nil }
            return
        }
        let turn = atan2(x, -y) / (2 * .pi)
        if let category = breakdown.category(at: turn < 0 ? turn + 1 : turn) { toggle(category) }
    }

    // MARK: - Řádky

    private func row(_ slice: AssistantBreakdown.Slice, order: Int) -> some View {
        let isSelected = selected == slice.category
        // Nejdelší pruh má největší kategorie, ostatní jsou k ní v poměru.
        let length = slice.total / max(breakdown.slices.first?.total ?? 1, 0.01)

        return VStack(spacing: 0) {
            Button {
                toggle(slice.category)
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: slice.category.systemImage)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 34, height: 34)
                        .background(slice.category.color.gradient, in: Circle())
                    VStack(spacing: 7) {
                        HStack(spacing: 8) {
                            Text(slice.category.rawValue).fontWeight(.semibold)
                            Spacer(minLength: 0)
                            Text(SkrblaTheme.formatCurrency(slice.total.rounded()))
                                .monospacedDigit()
                            Image(systemName: "chevron.down")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(.secondary)
                                .rotationEffect(.degrees(isSelected ? 180 : 0))
                        }
                        .font(.system(size: 16))
                        .lineLimit(1)
                        Capsule()
                            .fill(.primary.opacity(0.08))
                            .overlay(alignment: .leading) {
                                Capsule()
                                    .fill(slice.category.color)
                                    .scaleEffect(x: isDrawn ? max(length, 0.02) : 0, anchor: .leading)
                            }
                            .clipShape(Capsule())
                            .frame(height: 5)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 9)
                .contentShape(Rectangle())
            }
            .buttonStyle(SkrblaPressStyle())
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel("\(slice.category.rawValue), \(SkrblaTheme.formatCurrency(slice.total.rounded())), \(percent(slice.share))")
            .accessibilityValue(isSelected ? "Rozbaleno" : "Sbaleno")

            if isSelected {
                entries(slice).transition(.opacity)
            }
        }
        .background(.primary.opacity(isSelected ? 0.07 : 0), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .opacity(isDrawn ? 1 : 0)
        .offset(y: isDrawn || reduceMotion ? 0 : 18)
        .animation(appearing(order: order), value: isDrawn)
    }

    private func entries(_ slice: AssistantBreakdown.Slice) -> some View {
        let visible = slice.entries.prefix(showsAllEntries ? slice.entries.count : Self.visibleEntries)

        return VStack(spacing: 0) {
            ForEach(visible) { expense in
                Button {
                    openExpense?(expense)
                } label: {
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(expense.title)
                            Text(SkrblaTheme.formatDate(expense.date))
                                .font(.system(size: 13))
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                        Text(SkrblaTheme.formatCurrency(expense.amount))
                            .monospacedDigit()
                            .layoutPriority(1)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(.tertiary)
                    }
                    .font(.system(size: 15))
                    .lineLimit(1)
                    .padding(.leading, 56)
                    .padding(.trailing, 10)
                    .frame(minHeight: 46)
                    .contentShape(Rectangle())
                }
                .buttonStyle(SkrblaPressStyle())
                .accessibilityElement(children: .combine)
                .accessibilityHint("Otevře detail výdaje")
            }
            if slice.entries.count > visible.count {
                moreButton("Všechny výdaje (\(slice.entries.count))") { showsAllEntries = true }
            }
        }
        .padding(.bottom, 6)
    }

    private func moreButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button {
            change(action)
        } label: {
            Text(title)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(SkrblaPressStyle())
    }

    private func percent(_ share: Double) -> String {
        "\(Int((share * 100).rounded()))\u{00A0}%"
    }
}
