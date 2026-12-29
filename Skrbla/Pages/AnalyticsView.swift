//
//  AnalyticsView.swift
//  Skrbla
//
//  Přehled Analýz: karty se listují po obdobích do stran, zbytek stránky stojí.
//

import SwiftUI

/// Otevřený ukazatel a období, na kterém detail začne.
struct AnalyticsRoute: Hashable {
    let metric: AnalyticsMetric
    let period: AnalyticsPeriod
    let category: ExpenseCategory?
}

struct AnalyticsView: View {
    let onClose: () -> Void

    @EnvironmentObject private var financeStore: FinanceStore
    @EnvironmentObject private var authState: AuthState
    @Environment(\.selectAppTab) private var selectAppTab
    @Environment(\.openSubscriptions) private var openSubscriptions
    @AppStorage("analytics.style.expenses") private var expensesStyle: AnalyticsChartStyle = .line
    @State private var span: AnalyticsSpan = .month
    @State private var selectedStart: Date?
    @State private var category: ExpenseCategory?
    @State private var isTitleCompact = false
    @State private var isShowingSettings = false

    private static let cardHeight: CGFloat = 177
    private static let spacing: CGFloat = 16

    var body: some View {
        let data = AnalyticsData(expenses: financeStore.expenses, category: category)
        let periods = AnalyticsPeriod.all(span: span, dates: data.dates)
        let selected = periods.first { $0.start == selectedStart } ?? periods[periods.count - 1]

        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: Self.spacing) {
                Text("Analýzy")
                    .font(.system(size: 32, weight: .bold))
                    .accessibilityAddTraits(.isHeader)
                    .padding(.horizontal, 16)

                filters(selected: selected)
                    .padding(.horizontal, 16)

                VStack(spacing: 8) {
                    pager(data: data, periods: periods)
                    AnalyticsDots(count: periods.count, current: periods.firstIndex(of: selected) ?? 0)
                }

                Group {
                    budgetCard
                    toolsCard
                }
                .padding(.horizontal, 16)
            }
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .onScrollGeometryChange(for: Bool.self) { geometry in
            geometry.contentOffset.y + geometry.contentInsets.top > 44
        } action: { _, isCompact in
            withAnimation(.smooth(duration: 0.25)) { isTitleCompact = isCompact }
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
        .safeAreaBar(edge: .top) {
            HStack {
                GlassIconButton(systemImage: "xmark", label: "Zavřít", action: onClose)
                Spacer()
            }
            .overlay {
                Text("Analýzy")
                    .font(.body.weight(.medium))
                    .opacity(isTitleCompact ? 1 : 0)
                    .blur(radius: isTitleCompact ? 0 : 6)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 16)
        }
        .enablesEdgeSwipeBack()
        .navigationDestination(for: AnalyticsRoute.self) { AnalyticsDetailView(route: $0) }
        .navigationDestination(isPresented: $isShowingSettings) { SettingsView() }
    }

    // MARK: - Filtry

    private func filters(selected: AnalyticsPeriod) -> some View {
        HStack {
            Menu {
                Menu("Filtry", systemImage: "line.3.horizontal.decrease") {
                    Picker("Kategorie", selection: $category) {
                        Text("Všechny kategorie").tag(ExpenseCategory?.none)
                        ForEach(ExpenseCategory.allCases) { item in
                            Label(item.rawValue, systemImage: item.systemImage).tag(Optional(item))
                        }
                    }
                }
                Divider()
                Button {
                    category = nil
                } label: {
                    Image(systemName: "person.crop.circle")
                    Text("Osobní")
                    Text("Všechny kategorie")
                }
            } label: {
                HStack(spacing: 8) {
                    if let category {
                        Image(systemName: category.systemImage)
                            .font(.caption)
                            .foregroundStyle(category.color)
                    } else {
                        UserAvatarView(user: authState.currentUser, size: 18, showsBorder: false)
                    }
                    Text(category?.rawValue ?? "Osobní")
                    Image(systemName: "chevron.down").font(.caption2.weight(.bold))
                }
                .analyticsPill()
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Filtr: \(category?.rawValue ?? "vše")")

            Spacer()

            Menu {
                Picker("Období", selection: spanSelection(keeping: selected)) {
                    Text("Týdně").tag(AnalyticsSpan.week)
                    Text("Měsíčně").tag(AnalyticsSpan.month)
                    Text("Ročně").tag(AnalyticsSpan.year)
                }
            } label: {
                Text(selected.title)
                    .contentTransition(.opacity)
                    .analyticsPill()
                    .animation(.smooth(duration: 0.25), value: selected)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Období: \(selected.title)")
        }
    }

    /// Při změně rozsahu zůstane vybrané období, do kterého patřilo to předchozí.
    private func spanSelection(keeping selected: AnalyticsPeriod) -> Binding<AnalyticsSpan> {
        Binding(
            get: { span },
            set: { new in
                let anchor = min(selected.end.addingTimeInterval(-1), Date())
                selectedStart = AnalyticsPeriod.containing(anchor, span: new).start
                span = new
            }
        )
    }

    // MARK: - Listování

    private func pager(data: AnalyticsData, periods: [AnalyticsPeriod]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: 8) {
                ForEach(periods) { period in
                    page(data: data, period: period)
                        .containerRelativeFrame(.horizontal)
                }
            }
            .scrollTargetLayout()
        }
        .contentMargins(.horizontal, 16, for: .scrollContent)
        .scrollTargetBehavior(.viewAligned(limitBehavior: .alwaysByOne))
        .scrollPosition(id: $selectedStart, anchor: .center)
        .defaultScrollAnchor(.trailing)
        .frame(height: Self.cardHeight * 2 + Self.spacing)
        .id(span)
        .sensoryFeedback(.selection, trigger: selectedStart)
    }

    private func page(data: AnalyticsData, period: AnalyticsPeriod) -> some View {
        VStack(spacing: Self.spacing) {
            NavigationLink(value: AnalyticsRoute(metric: .expenses, period: period, category: category)) {
                expensesCard(data: data, period: period)
            }
            HStack(spacing: Self.spacing) {
                NavigationLink(value: AnalyticsRoute(metric: .income, period: period, category: category)) {
                    incomeCard(data: data, period: period)
                }
                NavigationLink(value: AnalyticsRoute(metric: .cashflow, period: period, category: category)) {
                    cashflowCard(data: data, period: period)
                }
            }
        }
        .buttonStyle(SkrblaPressStyle())
    }

    // MARK: - Karty

    private func heading(_ title: String, _ value: Double) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Text(SkrblaTheme.formatCurrency(value))
                .font(.system(size: 24, weight: .bold))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
    }

    private func card(@ViewBuilder _ content: () -> some View) -> some View {
        content()
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: Self.cardHeight)
            .homeCard(translucent: true)
            .contentShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
            .accessibilityElement(children: .combine)
    }

    private func expensesCard(data: AnalyticsData, period: AnalyticsPeriod) -> some View {
        let entries = data.entries(.expenses, in: period)
        let groups = AnalyticsData.byCategory(entries, .expenses)

        return card {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    heading("Výdaje", AnalyticsData.total(entries, .expenses))
                    if let change = data.change(.expenses, in: period) {
                        AnalyticsChange(value: change, metric: .expenses).font(.footnote)
                    }
                    Spacer()
                    if let top = groups.first {
                        Text("\(Text(top.title)) \(Text("· \(SkrblaTheme.formatCurrency(top.total))").foregroundStyle(.secondary))")
                            .font(.caption)
                            .lineLimit(1)
                    } else {
                        Text(period.isCurrent ? "Zatím žádné výdaje" : "Žádné výdaje")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
                expensesChart(data: data, period: period, groups: groups)
            }
        }
    }

    @ViewBuilder
    private func expensesChart(data: AnalyticsData, period: AnalyticsPeriod, groups: [AnalyticsData.Group]) -> some View {
        switch expensesStyle {
        case .line:
            AnalyticsLineChart(
                current: data.line(.expenses, in: period),
                previous: period.previous.map { data.line(.expenses, in: $0) } ?? [],
                count: period.bucketCount(unit: period.lineUnit)
            )
            .frame(width: 164)
        case .bars:
            AnalyticsBarChart(points: data.bars(.expenses, in: period), showsPlaceholders: true)
                .frame(width: 164)
        case .donut:
            AnalyticsDonut(groups: groups, lineWidth: 6)
                .frame(width: 118, height: 118)
                .padding(.trailing, 16)
        }
    }

    private func incomeCard(data: AnalyticsData, period: AnalyticsPeriod) -> some View {
        card {
            VStack(alignment: .leading) {
                heading("Příjem", data.total(.income, in: period))
                Spacer()
                AnalyticsBarChart(
                    points: data.bars(.income, in: period), color: SkrblaTheme.mint, showsPlaceholders: true
                )
                .frame(height: 62)
            }
        }
    }

    private func cashflowCard(data: AnalyticsData, period: AnalyticsPeriod) -> some View {
        let income = data.total(.income, in: period)
        let expenses = data.total(.expenses, in: period)
        let maximum = max(income, expenses, 1)

        return card {
            VStack(alignment: .leading) {
                heading("Čistý cashflow", income - expenses)
                Spacer()
                HStack(alignment: .bottom, spacing: 6) {
                    VStack(alignment: .leading, spacing: 2) {
                        Label(SkrblaTheme.formatCurrency(income), systemImage: "plus.circle.fill")
                            .foregroundStyle(SkrblaTheme.mint)
                        Label(SkrblaTheme.formatCurrency(expenses), systemImage: "minus.circle.fill")
                            .foregroundStyle(SkrblaTheme.coral)
                    }
                    .font(.caption)
                    .labelIconToTitleSpacing(4)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)

                    Spacer(minLength: 0)
                    cashflowBar(income / maximum, color: SkrblaTheme.mint)
                    cashflowBar(expenses / maximum, color: SkrblaTheme.coral)
                }
            }
        }
    }

    private func cashflowBar(_ share: Double, color: Color) -> some View {
        ZStack(alignment: .bottom) {
            RoundedRectangle(cornerRadius: 3)
                .fill(
                    LinearGradient(
                        colors: [.primary.opacity(0.1), .primary.opacity(0.03)], startPoint: .bottom, endPoint: .top
                    )
                )
            RoundedRectangle(cornerRadius: 3)
                .fill(color)
                .frame(height: share > 0 ? max(62 * share, 3) : 0)
        }
        .frame(width: 12, height: 62)
        .accessibilityHidden(true)
    }

    private var budgetCard: some View {
        let finance = DashboardFinance(store: financeStore)
        let budget = finance.budget ?? 0
        let remaining = max(finance.remainingBudget, 0)
        let blue = ExpenseCategory.transport.color

        return Button {
            isShowingSettings = true
        } label: {
            card {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        heading("Zbývá z rozpočtu", remaining)
                        Spacer()
                        HStack(spacing: 6) {
                            RoundedRectangle(cornerRadius: 2).fill(blue).frame(width: 8, height: 8)
                            Text(budget > 0 ? "Rozpočet" : finance.awaitsPayday ? "Čeká na výplatu" : "Rozpočet není nastavený")
                            if budget > 0 {
                                Text("· \(SkrblaTheme.formatCurrency(budget))").foregroundStyle(.secondary)
                            }
                        }
                        .font(.caption)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    }
                    Spacer(minLength: 0)
                    ZStack {
                        Circle().stroke(.primary.opacity(0.15), lineWidth: 6)
                        Circle()
                            .trim(from: 0, to: budget > 0 ? remaining / budget : 0)
                            .stroke(blue, lineWidth: 6)
                            .rotationEffect(.degrees(-90))
                    }
                    .padding(3)
                    .frame(width: 118, height: 118)
                    .padding(.trailing, 16)
                }
            }
            .background(
                LinearGradient(colors: [blue.opacity(0.03), blue.opacity(0.18)], startPoint: .top, endPoint: .bottom),
                in: RoundedRectangle(cornerRadius: 28, style: .continuous)
            )
        }
        .buttonStyle(SkrblaPressStyle())
    }

    // MARK: - Nástroje

    private var toolsCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Nástroje")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .padding([.horizontal, .top], 16)
                .accessibilityAddTraits(.isHeader)

            tool("Rozpočet", "Měj přehled o svých výdajích", "target") { isShowingSettings = true }
            tool("Předplatné", "Spravuj všechna předplatná na jednom místě", "calendar") {
                openSubscriptions?()
                onClose()
            }
        }
        .homeCard(translucent: true)
    }

    private func tool(
        _ title: String, _ detail: String, _ systemImage: String, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 16) {
                Image(systemName: systemImage)
                    .font(.system(size: 17, weight: .semibold))
                    .frame(width: 40, height: 40)
                    .background(.primary.opacity(0.1), in: Circle())
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.body.weight(.medium))
                    Text(detail)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(16)
            .contentShape(Rectangle())
        }
        .buttonStyle(ExpenseRowPressStyle())
    }
}

/// Tečky pod kartami; u dlouhé historie jich je vidět jen pár a krajní se ztrácejí.
private struct AnalyticsDots: View {
    let count: Int
    let current: Int

    var body: some View {
        HStack(spacing: 4) {
            ForEach(max(current - 3, 0)...min(current + 3, count - 1), id: \.self) { index in
                let distance = abs(index - current)
                let size: CGFloat = distance == 0 ? 6 : distance == 1 ? 5 : distance == 2 ? 4 : 2
                Circle()
                    .fill(.primary.opacity(distance == 0 ? 0.5 : 0.25))
                    .frame(width: size, height: size)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 8)
        .animation(.smooth(duration: 0.25), value: current)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Období \(current + 1) z \(count)")
    }
}

private extension View {
    func analyticsPill() -> some View {
        font(.subheadline.weight(.medium))
            .foregroundStyle(.primary)
            .lineLimit(1)
            .padding(.horizontal, 16)
            .frame(height: 40)
            .background(.primary.opacity(0.1), in: Capsule())
            .contentShape(Capsule())
    }
}
