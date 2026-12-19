//
//  AnalyticsDetailView.swift
//  Skrbla
//
//  Detail jednoho ukazatele: graf se listuje do stran po obdobích,
//  pod ním je rozpad na kategorie, prodejce a transakce.
//

import SwiftUI

struct AnalyticsDetailView: View {
    let route: AnalyticsRoute

    @EnvironmentObject private var financeStore: FinanceStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openExpense) private var openExpense
    @Environment(\.colorScheme) private var colorScheme

    @AppStorage("analytics.style.expenses") private var expensesStyle: AnalyticsChartStyle = .line
    @AppStorage("analytics.style.income") private var incomeStyle: AnalyticsChartStyle = .bars
    @AppStorage("analytics.style.cashflow") private var cashflowStyle: AnalyticsChartStyle = .bars

    @State private var span: AnalyticsSpan
    @State private var selectedStart: Date?
    @State private var custom: AnalyticsPeriod?
    @State private var breakdown: Breakdown = .categories
    @State private var isPickingDates = false
    @Namespace private var selection

    private static let heroHeight: CGFloat = 414
    private static let titleHeight: CGFloat = 104

    private enum Breakdown: CaseIterable, Identifiable {
        case categories, merchants, transactions
        var id: Self { self }
    }

    init(route: AnalyticsRoute) {
        self.route = route
        _span = State(initialValue: route.period.span ?? .month)
        _selectedStart = State(initialValue: route.period.start)
    }

    private var metric: AnalyticsMetric { route.metric }

    private var styleBinding: Binding<AnalyticsChartStyle> {
        switch metric {
        case .expenses: return $expensesStyle
        case .income: return $incomeStyle
        case .cashflow: return $cashflowStyle
        }
    }

    /// Cashflow sčítá plus a minus, podíly by u něj nedávaly smysl.
    private var styles: [AnalyticsChartStyle] {
        metric == .cashflow ? [.line, .bars] : AnalyticsChartStyle.allCases
    }

    private var scopeName: String { route.category?.rawValue ?? "Osobní" }

    var body: some View {
        let data = AnalyticsData(expenses: financeStore.expenses, category: route.category)
        let periods = custom.map { [$0] } ?? AnalyticsPeriod.all(span: span, dates: data.dates)
        let period = periods.first { $0.start == selectedStart } ?? periods[periods.count - 1]
        let entries = data.entries(metric, in: period)
        let style = styleBinding.wrappedValue
        let change = data.change(metric, in: period)
        let isRing = style == .donut && !entries.isEmpty

        ScrollView(showsIndicators: false) {
            VStack(spacing: 0) {
                ZStack(alignment: .topLeading) {
                    pager(data: data, periods: periods, style: style)
                    title(
                        total: AnalyticsData.total(entries, metric),
                        change: style == .line && !entries.isEmpty ? change : nil,
                        period: period
                    )
                    .opacity(isRing ? 0 : 1)
                    .accessibilityHidden(isRing)
                }
                .frame(height: Self.heroHeight)

                spanBar(period: period)
                    .padding(.horizontal, 16)

                if entries.isEmpty {
                    emptyRow
                        .padding(16)
                } else {
                    breakdownTabs
                        .padding(.top, 32)
                    list(entries: entries, style: style)
                        .padding(16)
                }
            }
            .padding(.bottom, 24)
            .animation(.smooth(duration: 0.3), value: style)
            .animation(.smooth(duration: 0.3), value: entries.isEmpty)
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
        .safeAreaBar(edge: .top) {
            HStack {
                GlassIconButton(systemImage: "arrow.left", label: "Zpět") { dismiss() }
                Spacer()
                styleSwitch
            }
            .padding(.horizontal, 16)
        }
        .background { backdrop(entries: entries, change: change, style: style) }
        .toolbarVisibility(.hidden, for: .navigationBar)
        .sheet(isPresented: $isPickingDates) {
            AnalyticsDatePanel(period: period) { new in
                custom = new
                selectedStart = new.start
            }
            .hiddenWhenLocked()
        }
        .navigationDestination(for: AnalyticsEntriesRoute.self) { AnalyticsEntriesView(route: $0) }
    }

    // MARK: - Hlavička

    private var styleSwitch: some View {
        HStack(spacing: 0) {
            ForEach(styles) { style in
                let isSelected = styleBinding.wrappedValue == style
                Button {
                    withAnimation(.smooth(duration: 0.3)) { styleBinding.wrappedValue = style }
                } label: {
                    style.icon
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(isSelected ? .primary : .secondary)
                        .frame(width: 44, height: 44)
                        .background {
                            if isSelected {
                                Circle()
                                    .fill(.primary.opacity(0.16))
                                    .padding(2)
                                    .matchedGeometryEffect(id: "style", in: selection)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(style.title)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .glassEffect(.regular.interactive(), in: Capsule())
        .sensoryFeedback(.selection, trigger: styleBinding.wrappedValue)
    }

    private func title(total: Double, change: Double?, period: AnalyticsPeriod) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("\(Text(metric.title).foregroundStyle(.primary)) · \(scopeName)")
                .font(.body.weight(.medium))
                .foregroundStyle(.secondary)
            Text(SkrblaTheme.formatCurrency(total))
                .font(.system(size: 32, weight: .bold))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .contentTransition(.numericText(value: total))
            HStack(spacing: 4) {
                if let change {
                    AnalyticsChange(value: change, metric: metric)
                    Text("·").foregroundStyle(.secondary)
                }
                Text(period.title).foregroundStyle(.secondary)
            }
            .font(.subheadline)
            .padding(.top, 4)
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .frame(height: Self.titleHeight, alignment: .top)
        .animation(.smooth(duration: 0.3), value: period)
        .allowsHitTesting(false)
    }

    // MARK: - Graf

    private func pager(data: AnalyticsData, periods: [AnalyticsPeriod], style: AnalyticsChartStyle) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: 0) {
                ForEach(periods) { period in
                    chart(data: data, period: period, style: style)
                        .containerRelativeFrame(.horizontal)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $selectedStart)
        .scrollDisabled(periods.count < 2)
        .id(periods.count == 1 ? "jedno" : span.rawValue)
        .sensoryFeedback(.selection, trigger: selectedStart)
    }

    @ViewBuilder
    private func chart(data: AnalyticsData, period: AnalyticsPeriod, style: AnalyticsChartStyle) -> some View {
        let entries = data.entries(metric, in: period)
        if entries.isEmpty {
            emptyChart
                .padding(.top, Self.titleHeight)
        } else {
            switch style {
            case .line: lineChart(data: data, period: period)
            case .bars: barChart(data: data, period: period)
            case .donut: ring(entries: entries, period: period)
            }
        }
    }

    private func lineChart(data: AnalyticsData, period: AnalyticsPeriod) -> some View {
        AnalyticsLineChart(
            current: data.line(metric, in: period),
            previous: period.previous.map { data.line(metric, in: $0) } ?? [],
            count: period.bucketCount(unit: period.lineUnit),
            showsValues: true
        )
        .padding(.bottom, 34)
        .overlay(alignment: .bottom) {
            edgeLabels(period).padding(.horizontal, 16).padding(.bottom, 10)
        }
        .padding(.top, Self.titleHeight)
        .padding(.bottom, 10)
    }

    private func barChart(data: AnalyticsData, period: AnalyticsPeriod) -> some View {
        let points = data.bars(metric, in: period)
        let top = points.map(\.value).max() ?? 0
        let bottom = min(points.map(\.value).min() ?? 0, 0)
        let peak = top > 0 ? top : bottom
        let zero = max(top, 0) - bottom > 0 ? max(top, 0) / (max(top, 0) - bottom) : 1

        return HStack(alignment: top > 0 ? .top : .bottom, spacing: 0) {
            VStack(spacing: 8) {
                AnalyticsBarChart(
                    points: points,
                    color: metric == .cashflow ? SkrblaTheme.mint : .primary,
                    negativeColor: metric == .cashflow ? SkrblaTheme.coral : nil
                )
                .background {
                    VStack(spacing: 0) {
                        ForEach(0..<7, id: \.self) { _ in
                            Spacer(minLength: 0)
                            Rectangle().fill(.primary.opacity(0.06)).frame(height: 1)
                        }
                    }
                }
                .overlay {
                    // Osa leží na nule; jen u cashflow to nemusí být spodní okraj.
                    GeometryReader { geometry in
                        Rectangle()
                            .fill(.primary.opacity(0.3))
                            .frame(height: 1)
                            .offset(y: (geometry.size.height - 1) * zero)
                    }
                }
                edgeLabels(period).padding(.horizontal, 10)
            }
            Text(AnalyticsLineChart.plainNumber(peak))
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(width: 52, alignment: .trailing)
                .padding(.bottom, top > 0 ? 0 : 24)
        }
        .padding(.horizontal, 16)
        .padding(.top, Self.titleHeight + 10)
        .padding(.bottom, 20)
    }

    private func edgeLabels(_ period: AnalyticsPeriod) -> some View {
        HStack {
            Text(period.startLabel)
            Spacer()
            Text(period.endLabel)
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }

    private func ring(entries: [Expense], period: AnalyticsPeriod) -> some View {
        AnalyticsDonut(groups: AnalyticsData.byCategory(entries, metric), lineWidth: 10)
            .frame(width: 330, height: 330)
            .overlay {
                VStack(spacing: 2) {
                    Text("\(metric.title) · \(scopeName)")
                        .font(.subheadline.weight(.medium))
                    Text(SkrblaTheme.formatCurrency(AnalyticsData.total(entries, metric)))
                        .font(.system(size: 44, weight: .bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                    Text(period.title)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 32)
                .accessibilityElement(children: .combine)
            }
            .frame(maxHeight: .infinity)
            .padding(.top, 20)
    }

    private var emptyChart: some View {
        VStack(spacing: 6) {
            Image(systemName: "binoculars.fill")
                .font(.system(size: 38))
                .padding(.bottom, 36)
            Text(metric == .income ? "Během této doby nic nepřišlo" : metric == .expenses
                ? "Žádné výdaje během tohoto období" : "Žádný pohyb během tohoto období")
                .font(.body.weight(.medium))
            Text("Podívej se na jiné období")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Rozsah

    private func spanBar(period: AnalyticsPeriod) -> some View {
        HStack(spacing: 0) {
            ForEach(AnalyticsSpan.allCases) { item in
                let isSelected = custom == nil && span == item
                Button {
                    select(item, from: period)
                } label: {
                    Text(item.rawValue)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(isSelected ? .primary : .secondary)
                        .frame(maxWidth: .infinity)
                        .frame(height: 36)
                        .background {
                            if isSelected {
                                Capsule()
                                    .fill(.primary.opacity(0.1))
                                    .matchedGeometryEffect(id: "span", in: selection)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(item.accessibilityName)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }

            Button {
                isPickingDates = true
            } label: {
                Image(systemName: "calendar")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(custom == nil ? .primary : Color(.systemBackground))
                    .frame(width: 36, height: 36)
                    .background(.primary.opacity(custom == nil ? 0.1 : 1), in: Circle())
            }
            .buttonStyle(.plain)
            .padding(.leading, 8)
            .accessibilityLabel("Vlastní období")
        }
        .sensoryFeedback(.selection, trigger: span)
    }

    private func select(_ new: AnalyticsSpan, from period: AnalyticsPeriod) {
        let anchor = min(period.end.addingTimeInterval(-1), Date())
        withAnimation(.smooth(duration: 0.3)) {
            custom = nil
            selectedStart = new == .max ? nil : AnalyticsPeriod.containing(anchor, span: new).start
            span = new
        }
    }

    // MARK: - Rozpad

    private func title(of item: Breakdown) -> String {
        switch item {
        case .categories: return "Kategorie"
        case .merchants: return metric == .expenses ? "Prodejci" : metric == .income ? "Plátci" : "Protistrany"
        case .transactions: return "Transakce"
        }
    }

    private var breakdownTabs: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 0) {
                ForEach(Breakdown.allCases) { item in
                    let isSelected = breakdown == item
                    Button {
                        withAnimation(.smooth(duration: 0.3)) { breakdown = item }
                    } label: {
                        Text(title(of: item))
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(isSelected ? .primary : .secondary)
                            .padding(.horizontal, 16)
                            .frame(height: 36)
                            .background {
                                if isSelected {
                                    Capsule()
                                        .fill(.primary.opacity(0.1))
                                        .strokeBorder(.primary.opacity(0.18), lineWidth: 0.5)
                                        .matchedGeometryEffect(id: "breakdown", in: selection)
                                }
                            }
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
        }
        .contentMargins(.horizontal, 16, for: .scrollContent)
    }

    @ViewBuilder
    private func list(entries: [Expense], style: AnalyticsChartStyle) -> some View {
        LazyVStack(spacing: 0) {
            switch breakdown {
            case .categories:
                groupRows(AnalyticsData.byCategory(entries, metric), isColored: style == .donut)
            case .merchants:
                groupRows(AnalyticsData.byMerchant(entries, metric), isColored: style == .donut)
            case .transactions:
                ForEach(entries) { expense in
                    Button {
                        openExpense?(expense)
                    } label: {
                        ExpenseRowView(expense: expense).padding(16)
                    }
                    .buttonStyle(ExpenseRowPressStyle())
                }
            }
        }
        .homeCard(translucent: true)
    }

    private func groupRows(_ groups: [AnalyticsData.Group], isColored: Bool) -> some View {
        let whole = groups.reduce(0) { $0 + abs($1.total) }

        return ForEach(groups) { group in
            NavigationLink(value: AnalyticsEntriesRoute(title: group.title, ids: group.entries.map(\.id))) {
                HStack(spacing: 16) {
                    Image(systemName: group.category.systemImage)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(isColored ? .white : .primary)
                        .frame(width: 40, height: 40)
                        .background(isColored ? group.category.color : .primary.opacity(0.1), in: Circle())
                    VStack(alignment: .leading, spacing: 1) {
                        Text(group.title)
                            .font(.body.weight(.medium))
                            .lineLimit(1)
                        Text(AnalyticsData.countText(group.entries.count))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 8)
                    VStack(alignment: .trailing, spacing: 1) {
                        Text(signed(group.total))
                        if metric != .cashflow, whole > 0 {
                            Text("\(Int((abs(group.total) / whole * 100).rounded()))\u{00A0}%")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .lineLimit(1)
                }
                .padding(16)
                .contentShape(Rectangle())
                .accessibilityElement(children: .combine)
            }
            .buttonStyle(ExpenseRowPressStyle())
        }
    }

    private func signed(_ total: Double) -> String {
        let value = metric == .expenses ? -total : total
        return (value > 0 ? "+" : "") + SkrblaTheme.formatCurrency(value)
    }

    private var emptyRow: some View {
        HStack(spacing: 16) {
            Image(systemName: "clock.fill").frame(width: 40)
            Text("Žádné transakce")
            Spacer()
        }
        .foregroundStyle(.tertiary)
        .padding(16)
        .frame(height: 72)
        .homeCard(translucent: true)
    }

    // MARK: - Pozadí

    private func backdrop(entries: [Expense], change: Double?, style: AnalyticsChartStyle) -> some View {
        let isRing = style == .donut && !entries.isEmpty
        let tint: Color = if style == .line, !entries.isEmpty, let change {
            AnalyticsChange.isGood(change, metric) ? SkrblaTheme.mint : SkrblaTheme.coral
        } else {
            .primary
        }
        let strength = tint == .primary ? 0.13 : 0.24

        return ZStack(alignment: .top) {
            colorScheme == .dark ? Color(hex: 0x0B0B0C) : SkrblaTheme.background(colorScheme)
            LinearGradient(colors: [tint.opacity(strength), .clear], startPoint: .top, endPoint: .bottom)
                .frame(height: 420)
                .opacity(isRing ? 0 : 1)
            ZStack {
                ForEach(AnalyticsDonut.slices(AnalyticsData.byCategory(entries, metric))) { slice in
                    Circle()
                        .trim(from: slice.range.lowerBound, to: slice.range.upperBound)
                        .stroke(slice.color.opacity(0.2), lineWidth: 170)
                        .rotationEffect(.degrees(-90))
                }
            }
            .frame(width: 260, height: 260)
            .blur(radius: 60)
            .padding(.top, 215)
            .opacity(isRing ? 1 : 0)
        }
        .ignoresSafeArea()
        .animation(.smooth(duration: 0.5), value: tint)
        .animation(.smooth(duration: 0.5), value: isRing)
        .accessibilityHidden(true)
    }
}

// MARK: - Transakce jedné skupiny

struct AnalyticsEntriesRoute: Hashable {
    let title: String
    let ids: [UUID]
}

private struct AnalyticsEntriesView: View {
    let route: AnalyticsEntriesRoute

    @EnvironmentObject private var financeStore: FinanceStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openExpense) private var openExpense
    @Environment(\.colorScheme) private var colorScheme

    /// Živě ze skladu, ať se projeví úpravy a smazání v detailu.
    private var entries: [Expense] {
        let ids = Set(route.ids)
        return financeStore.expenses.filter { ids.contains($0.id) }.sorted { $0.date > $1.date }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text(route.title)
                    .font(.system(size: 32, weight: .bold))
                    .accessibilityAddTraits(.isHeader)
                if entries.isEmpty {
                    Text("Žádné transakce").foregroundStyle(.secondary)
                } else {
                    LazyVStack(spacing: 0) {
                        ForEach(entries) { expense in
                            Button {
                                openExpense?(expense)
                            } label: {
                                ExpenseRowView(expense: expense).padding(16)
                            }
                            .buttonStyle(ExpenseRowPressStyle())
                        }
                    }
                    .homeCard(translucent: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
        .safeAreaBar(edge: .top) {
            GlassIconButton(systemImage: "arrow.left", label: "Zpět") { dismiss() }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
        }
        .background {
            (colorScheme == .dark ? Color(hex: 0x0B0B0C) : SkrblaTheme.background(colorScheme)).ignoresSafeArea()
        }
        .toolbarVisibility(.hidden, for: .navigationBar)
    }
}

// MARK: - Vlastní období

private struct AnalyticsDatePanel: View {
    let onSelect: (AnalyticsPeriod) -> Void
    @State private var from: Date
    @State private var to: Date
    @Environment(\.dismiss) private var dismiss

    init(period: AnalyticsPeriod, onSelect: @escaping (AnalyticsPeriod) -> Void) {
        self.onSelect = onSelect
        _from = State(initialValue: period.start)
        _to = State(initialValue: min(period.end.addingTimeInterval(-1), Date()))
    }

    var body: some View {
        NavigationStack {
            Form {
                DatePicker("Od", selection: $from, in: ...to, displayedComponents: .date)
                DatePicker("Do", selection: $to, in: from..., displayedComponents: .date)
            }
            .navigationTitle("Vlastní období")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Zavřít", systemImage: "xmark") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Zobrazit", systemImage: "checkmark") {
                        onSelect(.custom(from: from, to: to))
                        dismiss()
                    }
                }
            }
        }
        .environment(\.locale, Locale(identifier: "cs_CZ"))
        .presentationDetents([.height(260)])
    }
}
