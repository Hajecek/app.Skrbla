//
//  TransactionsView.swift
//  Skrbla
//
//  Všechny transakce: připnutý zůstatek, pod ním hledání. Po odscrollování hledání
//  vystřídá pás měsíců a zůstatek ukazuje stav po transakci, která právě projíždí
//  pod hlavičkou. Každá taková transakce je cítit v ruce.
//

import SwiftUI

/// Stav scrollování. Řádky do něj jen zapisují, čte ho hlavička, takže se seznam
/// při scrollování nepřekresluje.
@MainActor
@Observable
private final class TransactionsScroll {
    /// Transakce pod spodní hranou hlavičky; `nil` nahoře.
    var currentID: UUID?
    /// Jak daleko hledání odjelo, 0 až `slideRange`.
    var slide: CGFloat = 0
    /// Spodní hrana hlavičky; mění se jen při rozložení, ne při scrollování.
    var headerBottom: CGFloat = 0

    static let slideRange: CGFloat = 44
}

private struct TransactionDay: Identifiable {
    let date: Date
    let items: [Expense]
    var id: Date { date }

    var total: Double {
        items.reduce(0) { $0 + $1.signedAmount }
    }
}

private extension Expense {
    var signedAmount: Double { kind == .income ? amount : -amount }
}

private enum TransactionFormat {
    static let day = formatter("d. MMMM yyyy")
    static let time = formatter("H:mm")
    static let moment = formatter("d. MMMM yyyy, H:mm")
    static let month = formatter("LLLL yyyy")

    private static func formatter(_ format: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "cs_CZ")
        formatter.dateFormat = format
        return formatter
    }

    static func monthTitle(_ date: Date) -> String {
        let text = month.string(from: date)
        return text.prefix(1).uppercased() + text.dropFirst()
    }

    /// „−857 Kč“, „+409,35 Kč“, nula bez znaménka.
    static func signed(_ value: Double) -> String {
        let amount = SkrblaTheme.formatCurrency(abs(value))
        if value == 0 { return amount }
        return (value > 0 ? "+" : "−") + amount
    }
}

struct TransactionsView: View {
    /// Kořen záložky Historie: bez šipky zpět a se spodní lištou.
    var isTab = false

    @EnvironmentObject private var financeStore: FinanceStore
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openExpense) private var openExpense
    @AppStorage("home.hideBalances") private var hideBalances = false

    @State private var scroll = TransactionsScroll()
    @State private var searchText = ""
    @State private var selectedCategory: ExpenseCategory?

    private var sorted: [Expense] {
        financeStore.expenses.sorted { $0.date > $1.date }
    }

    private var days: [TransactionDay] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let visible = sorted.filter { expense in
            (selectedCategory == nil || expense.category == selectedCategory)
                && (query.isEmpty
                    || expense.title.localizedStandardContains(query)
                    || expense.note.localizedStandardContains(query))
        }
        let calendar = Calendar.current
        var result: [TransactionDay] = []
        var items: [Expense] = []
        var current: Date?
        for expense in visible {
            let day = calendar.startOfDay(for: expense.date)
            if day != current {
                if let current { result.append(TransactionDay(date: current, items: items)) }
                current = day
                items = []
            }
            items.append(expense)
        }
        if let current { result.append(TransactionDay(date: current, items: items)) }
        return result
    }

    var body: some View {
        let sorted = sorted
        let days = days
        let total = sorted.reduce(0) { $0 + $1.signedAmount }

        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if days.isEmpty {
                        ContentUnavailableView(
                            sorted.isEmpty ? "Zatím žádné transakce" : "Nic nenalezeno",
                            systemImage: sorted.isEmpty ? "clock" : "magnifyingglass"
                        )
                        .frame(maxWidth: .infinity)
                        .padding(.top, 80)
                    }
                    ForEach(days) { day in
                        TransactionDaySection(day: day, scroll: scroll, isAmountHidden: hideBalances) {
                            openExpense?($0)
                        }
                        .id(day.id)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .onScrollGeometryChange(for: CGFloat.self) { geometry in
                min(max(geometry.contentOffset.y + geometry.contentInsets.top, 0), TransactionsScroll.slideRange)
            } action: { _, slide in
                scroll.slide = slide
                if slide < 8 { scroll.currentID = nil }
            }
            .collapsesTabBar(isTab)
            .scrollDismissesKeyboard(.immediately)
            .scrollEdgeEffectStyle(.soft, for: .top)
            .safeAreaBar(edge: .top) {
                TransactionsHeader(
                    scroll: scroll,
                    sorted: sorted,
                    total: total,
                    months: months(of: days),
                    isAmountHidden: hideBalances,
                    searchText: $searchText,
                    selectedCategory: $selectedCategory,
                    onBack: isTab ? nil : { dismiss() },
                    onSelectMonth: { month in
                        guard let day = days.first(where: { $0.date < month.end }) else { return }
                        withAnimation(.smooth(duration: 0.45)) { proxy.scrollTo(day.id, anchor: .top) }
                        // Pod hlavičkou zůstane konec předchozího měsíce; platí ten vybraný.
                        Task {
                            try? await Task.sleep(for: .seconds(0.55))
                            if scroll.slide >= 8 { scroll.currentID = day.items.first?.id }
                        }
                    }
                )
            }
        }
        .background(SkrblaTheme.background(colorScheme).ignoresSafeArea())
        .toolbarVisibility(.hidden, for: .navigationBar)
        .toolbarVisibility(isTab ? .automatic : .hidden, for: .tabBar)
    }

    /// Měsíce, ve kterých něco je, od nejstaršího.
    private func months(of days: [TransactionDay]) -> [TransactionMonth] {
        let calendar = Calendar.current
        var result: [TransactionMonth] = []
        for day in days.reversed() {
            guard let interval = calendar.dateInterval(of: .month, for: day.date),
                  result.last?.start != interval.start else { continue }
            result.append(TransactionMonth(start: interval.start, end: interval.end))
        }
        return result
    }
}

private struct TransactionMonth: Identifiable, Equatable {
    let start: Date
    let end: Date
    var id: Date { start }
}

// MARK: - Hlavička

private struct TransactionsHeader: View {
    let scroll: TransactionsScroll
    let sorted: [Expense]
    let total: Double
    let months: [TransactionMonth]
    let isAmountHidden: Bool
    @Binding var searchText: String
    @Binding var selectedCategory: ExpenseCategory?
    let onBack: (() -> Void)?
    let onSelectMonth: (TransactionMonth) -> Void

    /// Transakce pod hlavičkou a zůstatek hned po ní.
    private var current: (expense: Expense, balance: Double)? {
        guard let id = scroll.currentID else { return nil }
        var balance = total
        for expense in sorted {
            if expense.id == id { return (expense, balance) }
            balance -= expense.signedAmount
        }
        return nil
    }

    var body: some View {
        let current = current
        let progress = scroll.slide / TransactionsScroll.slideRange
        let balance = current?.balance ?? total
        let currentMonth = months.last { $0.start <= (current?.expense.date ?? .distantFuture) }?.id

        VStack(alignment: .leading, spacing: 0) {
            if let onBack {
                GlassIconButton(systemImage: "arrow.left", label: "Zpět", action: onBack)
            }

            RollingAmount(amount: balance, isHidden: isAmountHidden)
                .padding(.top, onBack == nil ? 4 : 14)

            Text(current.map { TransactionFormat.moment.string(from: $0.expense.date) } ?? "Aktuální zůstatek")
                .font(.footnote)
                .foregroundStyle(.primary.opacity(0.45))
                .padding(.top, 2)

            ZStack {
                searchRow
                    .offset(y: -scroll.slide * 0.5)
                    .opacity(1 - progress * 1.6)
                    .allowsHitTesting(progress < 0.2)
                TransactionMonthStrip(months: months, current: currentMonth, onSelect: onSelectMonth)
                    .padding(.horizontal, -16)
                    .opacity(progress * 1.6 - 0.6)
                    .allowsHitTesting(progress > 0.8)
            }
            .frame(height: 44)
            .padding(.top, 12)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).maxY } action: { scroll.headerBottom = $0 }
        .sensoryFeedback(.selection, trigger: scroll.currentID) { _, new in new != nil }
    }

    private var searchRow: some View {
        HStack(spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 17, weight: .semibold))
                TextField("Hledat", text: $searchText)
                    .font(.subheadline)
                    .submitLabel(.search)
                    .autocorrectionDisabled()
            }
            .padding(.horizontal, 13)
            .frame(height: 44)
            .glassEffect(.regular, in: Capsule())

            Menu {
                Button("Všechny kategorie") { selectedCategory = nil }
                Divider()
                ForEach(ExpenseCategory.allCases) { category in
                    Button {
                        selectedCategory = category
                    } label: {
                        Label(category.rawValue, systemImage: category.systemImage)
                    }
                }
            } label: {
                Image(systemName: "line.3.horizontal.decrease")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(selectedCategory == nil ? Color.primary : SkrblaTheme.lime)
                    .frame(width: 44, height: 44)
                    .glassEffect(.regular.interactive(), in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Filtrovat kategorii")
        }
    }
}

private struct TransactionMonthStrip: View {
    let months: [TransactionMonth]
    let current: Date?
    let onSelect: (TransactionMonth) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let slide = Animation.spring(duration: 0.45, bounce: 0.2)

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 0) {
                    ForEach(months) { month in
                        let isCurrent = month.id == current
                        Button {
                            onSelect(month)
                        } label: {
                            Text(TransactionFormat.monthTitle(month.start))
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(.primary.opacity(isCurrent ? 1 : 0.7))
                                .padding(.horizontal, 16)
                                .frame(height: 36)
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(isCurrent ? .isSelected : [])
                        .anchorPreference(key: CurrentMonthBounds.self, value: .bounds) { isCurrent ? $0 : nil }
                        .id(month.id)
                    }
                }
                .backgroundPreferenceValue(CurrentMonthBounds.self) { anchor in
                    GeometryReader { geometry in
                        if let anchor { pill(geometry[anchor]) }
                    }
                }
                .padding(.horizontal, 16)
                .frame(height: 44)
            }
            .scrollClipDisabled()
            .onAppear {
                if let current { proxy.scrollTo(current, anchor: .center) }
            }
            .onChange(of: current) { _, month in
                guard let month else { return }
                withAnimation(reduceMotion ? nil : Self.slide) { proxy.scrollTo(month, anchor: .center) }
            }
        }
    }

    /// Jediná skleněná pilulka: k novému měsíci přejede a cestou se trochu nafoukne.
    private func pill(_ frame: CGRect) -> some View {
        Color.clear
            .frame(width: frame.width, height: frame.height)
            .glassEffect(.regular, in: Capsule())
            .keyframeAnimator(initialValue: 1.0, trigger: current) { content, scale in
                content.scaleEffect(x: 1 + (scale - 1) * 0.4, y: scale)
            } keyframes: { _ in
                CubicKeyframe(reduceMotion ? 1 : 1.18, duration: 0.16)
                SpringKeyframe(1, duration: 0.4, spring: .bouncy)
            }
            .position(x: frame.midX, y: frame.midY)
            .animation(reduceMotion ? nil : Self.slide, value: current)
    }
}

private struct CurrentMonthBounds: PreferenceKey {
    static let defaultValue: Anchor<CGRect>? = nil

    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = value ?? nextValue()
    }
}

// MARK: - Zůstatek

/// Částka, jejíž číslice se odvalují ve sloupcích jako na počítadle.
private struct RollingAmount: View {
    let amount: Double
    let isHidden: Bool

    private struct Glyph: Identifiable {
        /// Pořadí od konce, ať si řády drží svůj sloupec i při změně délky.
        let id: Int
        let character: Character
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            row(size: 32)
            row(size: 24)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(isHidden ? "Částka je skrytá" : SkrblaTheme.formatCurrency(amount))
    }

    private func row(size: CGFloat) -> some View {
        let parts = isHidden ? (whole: "••••", fraction: "") : SkrblaTheme.splitAmount(amount)
        return HStack(alignment: .firstTextBaseline, spacing: 0) {
            glyphs(parts.whole, font: .system(size: size, weight: .bold))
            if !isHidden {
                glyphs(parts.fraction, font: .system(size: size * 0.6, weight: .semibold))
                Text("\u{00A0}Kč").font(.system(size: size * 0.6, weight: .semibold))
            }
        }
        .fixedSize()
    }

    private func glyphs(_ text: String, font: Font) -> some View {
        let count = text.count
        let items = text.enumerated().map { Glyph(id: count - $0.offset, character: $0.element) }
        return ForEach(items) { item in
            if let digit = item.character.wholeNumberValue {
                RollingDigit(digit: digit, place: item.id)
            } else {
                Text(String(item.character))
            }
        }
        .font(font.monospacedDigit())
    }
}

private struct RollingDigit: View {
    let digit: Int
    let place: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Text("0")
            .hidden()
            .modifier(DigitRoll(position: Double(digit)))
            // Nižší řády se rozjedou dřív, vyšší je dobíhají.
            .animation(
                reduceMotion ? nil : .spring(duration: 0.4, bounce: 0.1).delay(Double(min(place, 6)) * 0.02),
                value: digit
            )
    }
}

/// Kreslí jen dvě číslice, mezi kterými válec právě je. Celý sloupec by i oříznutý
/// zvětšil hlavičku a systém by rozmazal půlku seznamu.
private struct DigitRoll: ViewModifier, Animatable {
    var position: Double

    var animatableData: Double {
        get { position }
        set { position = newValue }
    }

    func body(content: Content) -> some View {
        let lower = Int(position.rounded(.down))
        let shift = position - Double(lower)
        content
            .overlay {
                GeometryReader { geometry in
                    let height = geometry.size.height
                    ZStack {
                        number(lower).offset(y: -shift * height)
                        if shift > 0.001 {
                            number(lower + 1).offset(y: (1 - shift) * height)
                        }
                    }
                    .frame(width: geometry.size.width, height: height)
                }
            }
            .clipped()
    }

    private func number(_ value: Int) -> Text {
        Text(String(((value % 10) + 10) % 10))
    }
}

// MARK: - Seznam

private extension View {
    /// Čím výš pod hlavičkou prvek je, tím víc se rozmaže. Barvu ani jas nemění.
    func blursUnderHeader(_ headerBottom: CGFloat) -> some View {
        visualEffect { content, proxy in
            let depth = headerBottom + 4 - proxy.frame(in: .global).midY
            return content.blur(radius: min(max(depth / 7, 0), 14))
        }
    }
}

private struct TransactionDaySection: View {
    let day: TransactionDay
    let scroll: TransactionsScroll
    let isAmountHidden: Bool
    let onOpen: (Expense) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(TransactionFormat.day.string(from: day.date))
                    .font(.body.weight(.medium))
                Spacer(minLength: 8)
                Text(isAmountHidden ? "••••" : TransactionFormat.signed(day.total))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 2)
            .blursUnderHeader(scroll.headerBottom)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)

            VStack(spacing: 0) {
                ForEach(day.items) { expense in
                    Button {
                        onOpen(expense)
                    } label: {
                        TransactionRow(expense: expense, isAmountHidden: isAmountHidden, headerBottom: scroll.headerBottom)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                    }
                    .buttonStyle(ExpenseRowPressStyle())
                    .expenseRowActions(expense, isAmountHidden: isAmountHidden) { onOpen(expense) }
                    .onGeometryChange(for: Bool.self) { [line = scroll.headerBottom + 6] proxy in
                        let frame = proxy.frame(in: .global)
                        return frame.minY <= line && frame.maxY > line
                    } action: { isUnderHeader in
                        if isUnderHeader, scroll.slide >= 8 { scroll.currentID = expense.id }
                    }
                }
            }
            .homeCard()
        }
        .padding(.top, 22)
    }
}

private struct TransactionRow: View {
    let expense: Expense
    let isAmountHidden: Bool
    let headerBottom: CGFloat

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            IconCircle(systemImage: expense.category.systemImage, color: expense.category.color)
                .overlay(alignment: .bottomTrailing) {
                    Group {
                        if let split = expense.split, !split.isOver {
                            SplitBadge(split: split)
                        } else {
                            Image(systemName: expense.kind == .income ? "plus" : "arrow.right")
                                .font(.system(size: 8, weight: .bold))
                                .foregroundStyle(.black)
                                .frame(width: 14, height: 14)
                                .background(.white, in: Circle())
                        }
                    }
                    .padding(2)
                        .background(SkrblaTheme.surface(colorScheme), in: Circle())
                        .offset(x: 4, y: 4)
                }
                .blursUnderHeader(headerBottom)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 1) {
                Text(expense.title)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .blursUnderHeader(headerBottom)
                Text(TransactionFormat.time.string(from: expense.date))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .blursUnderHeader(headerBottom)
                if let detail = expense.split?.summary ?? (expense.note.isEmpty ? nil : expense.note) {
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .blursUnderHeader(headerBottom)
                }
            }

            Spacer(minLength: 8)

            Text(isAmountHidden ? "••••" : TransactionFormat.signed(expense.signedAmount))
                .font(.subheadline)
                .foregroundStyle(SkrblaTheme.amount(expense.kind, colorScheme))
                .lineLimit(1)
                .blursUnderHeader(headerBottom)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    NavigationStack {
        TransactionsView()
    }
    .environmentObject(FinanceStore.shared)
    .preferredColorScheme(.dark)
}
