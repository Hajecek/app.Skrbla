//
//  DashboardWidgetView.swift
//  Skrbla
//
//  Vzhled jednotlivých widgetů. Karty, grafy i řádky jsou stejné jako v Analýzách
//  a na domovské obrazovce.
//

import SwiftUI

/// Widget na domovské obrazovce: po klepnutí otevře místo, kterého se týká.
struct DashboardWidgetCard: View {
    let widget: DashboardWidget
    let finance: DashboardFinance
    let isHidden: Bool
    let openSettings: () -> Void

    @Environment(\.openHomeOverlay) private var openHomeOverlay
    @Environment(\.selectAppTab) private var selectAppTab
    @Environment(\.openSubscriptions) private var openSubscriptions

    var body: some View {
        let content = DashboardWidgetView(widget: widget, finance: finance, isHidden: isHidden)
        if let action {
            Button(action: action) {
                content.contentShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
            }
            .buttonStyle(SkrblaPressStyle())
        } else {
            content
        }
    }

    /// nil = widget má vlastní tlačítka uvnitř.
    private var action: (() -> Void)? {
        switch widget.kind {
        case .recent, .largest, .quickActions: return nil
        case .safeDaily, .today, .budget: return openSettings
        case .upcoming, .subscriptions: return { openSubscriptions?() }
        case .assistant, .savingsRadar: return { openHomeOverlay?(.assistant) }
        default: return { openHomeOverlay?(.analytics) }
        }
    }
}

struct DashboardWidgetView: View {
    static let cardHeight: CGFloat = 177
    private static let chartWidth: CGFloat = 150

    let widget: DashboardWidget
    let finance: DashboardFinance
    let isHidden: Bool

    private var size: DashboardWidgetSize { widget.size }

    var body: some View {
        content
            .frame(maxWidth: .infinity, minHeight: Self.cardHeight, maxHeight: .infinity, alignment: .topLeading)
            .homeCard()
    }

    @ViewBuilder
    private var content: some View {
        switch widget.kind {
        case .balance: balance
        case .income: total(.income)
        case .expenses: total(.expenses)
        case .cashflow: cashflow
        case .trend: trend
        case .savingsRate: savingsRate
        case .safeDaily: safeDaily
        case .today: today
        case .categories: categories
        case .largest: largest
        case .budget: budget
        case .forecast: forecast
        case .upcoming: upcoming
        case .subscriptions: subscriptions
        case .recent: recent
        case .assistant: assistant
        case .savingsRadar: savingsRadar
        case .quickActions: quickActions
        }
    }

    // MARK: - Finance

    private var balance: some View {
        let period = finance.period(widget.span)
        return chartCard(
            widget.kind.title, money(finance.balance),
            change: finance.balanceChange(widget.span), metric: .cashflow,
            caption: Self.sinceCaption(widget.span), period: period
        ) {
            AnalyticsLineChart(
                current: finance.balanceLine(widget.span), previous: [],
                count: period.bucketCount(unit: period.lineUnit)
            )
        }
    }

    private func total(_ metric: AnalyticsMetric) -> some View {
        let period = finance.period(widget.span)
        let data = finance.data(widget.categories)
        return chartCard(
            widget.kind.title, money(data.total(metric, in: period)),
            change: finance.comparison(metric, widget.span, categories: widget.categories), metric: metric,
            caption: Self.comparisonCaption(widget.span), period: period
        ) {
            if metric == .income {
                AnalyticsBarChart(points: data.bars(metric, in: period), color: SkrblaTheme.mint, showsPlaceholders: true)
            } else {
                AnalyticsLineChart(
                    current: data.line(metric, in: period),
                    previous: period.previous.map { data.line(metric, in: $0) } ?? [],
                    count: period.bucketCount(unit: period.lineUnit)
                )
            }
        }
    }

    private var cashflow: some View {
        let period = finance.period(widget.span)
        let income = finance.data().total(.income, in: period)
        let expenses = finance.data().total(.expenses, in: period)
        let value = income - expenses
        return chartCard(
            widget.kind.title, isHidden ? money(value) : Self.signed(value),
            change: finance.comparison(.cashflow, widget.span), metric: .cashflow,
            caption: value == 0 ? nil : value > 0 ? "Přebytek" : "Schodek", period: period
        ) {
            DashboardPairedBars(months: [.init(start: period.start, income: income, expenses: expenses)], showsLabels: false)
        }
    }

    private var trend: some View {
        let months = finance.months(widget.span == .year ? 12 : 6)
        let hasData = months.contains { $0.income != 0 || $0.expenses != 0 }
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                label(widget.kind.title)
                Spacer()
                legend("Příjmy", SkrblaTheme.mint)
                legend("Výdaje", SkrblaTheme.coral)
            }
            if hasData {
                DashboardPairedBars(months: months, showsLabels: true)
                    .frame(height: size == .large ? 170 : 100)
                if size == .large {
                    HStack(alignment: .top) {
                        figure("Průměrný příjem", money(average(months.map(\.income))))
                        figure("Průměrný výdaj", money(average(months.map(\.expenses))))
                    }
                }
            } else {
                empty("Až zapíšeš příjmy a výdaje, uvidíš tady jejich vývoj.")
            }
        }
        .padding(16)
    }

    private var savingsRate: some View {
        let rate = finance.savingsRate(widget.span)
        let change = finance.savingsRateChange(widget.span)
        return ringCard(
            rate.map(Self.percent) ?? "–",
            share: rate ?? 0, color: SkrblaTheme.mint
        ) {
            if rate == nil {
                caption("V období není žádný příjem")
            } else {
                if let change, abs(change) >= 0.0005 {
                    Text("\(change > 0 ? "+" : "−")\(Self.number(abs(change) * 100)) p. b.")
                        .font(.footnote)
                        .foregroundStyle(change > 0 ? SkrblaTheme.mint : SkrblaTheme.coral)
                    if size != .small, let text = Self.comparisonCaption(widget.span) { caption(text) }
                }
                Spacer(minLength: 0)
                caption(finance.period(widget.span).title)
            }
        }
    }

    @ViewBuilder
    private var safeDaily: some View {
        if let daily = finance.safeDaily {
            VStack(alignment: .leading, spacing: 2) {
                heading(widget.kind.title, money(daily))
                Spacer(minLength: 8)
                if finance.remainingBudget > 0 {
                    caption("Zbývá \(money(finance.remainingBudget))")
                    caption("\(finance.deadline.sentenceStart): \(Self.days(finance.daysLeft))")
                } else if finance.remainingBudget < 0, finance.webPlan != nil {
                    caption("Na platby a spoření chybí \(money(-finance.remainingBudget))")
                } else {
                    caption(finance.webPlan == nil ? "Měsíční rozpočet je vyčerpaný" : "Víc už \(finance.deadline) nezbývá")
                }
            }
            .padding(16)
        } else {
            noBudget
        }
    }

    private var today: some View {
        let spent = finance.todaySpent
        let limit = finance.todayLimit
        let isOver = limit.map { spent > $0 } ?? false
        return ringCard(
            money(spent),
            share: limit.map { $0 > 0 ? spent / $0 : spent > 0 ? 1 : 0 } ?? 0,
            color: isOver ? SkrblaTheme.coral : SkrblaTheme.mint
        ) {
            if let limit {
                Text(isOver ? "O \(money(spent - limit)) přes limit" : "Zbývá \(money(limit - spent))")
                    .font(.footnote)
                    .foregroundStyle(isOver ? SkrblaTheme.coral : SkrblaTheme.mint)
                Spacer(minLength: 0)
                caption("Denní limit \(money(limit))")
            } else {
                Spacer(minLength: 0)
                caption(finance.awaitsPayday ? "Limit bude, až potvrdíš výplatu" : "Pro limit si nastav rozpočet")
            }
        }
    }

    @ViewBuilder
    private var budget: some View {
        if let budget = finance.budget {
            let remaining = finance.remainingBudget
            let share = budget > 0 ? finance.budgetSpent / budget : 1
            ringCard(
                money(finance.budgetSpent), share: share,
                color: share > 1 ? SkrblaTheme.coral : ExpenseCategory.transport.color
            ) {
                Text(remaining >= 0 ? "Zbývá \(money(remaining))" : "\(finance.webPlan == nil ? "Přečerpáno o" : "Chybí") \(money(-remaining))")
                    .font(.footnote)
                    .foregroundStyle(remaining >= 0 ? Color.secondary : SkrblaTheme.coral)
                Spacer(minLength: 0)
                caption("\(Self.percent(share)) z \(money(budget))")
            }
        } else {
            noBudget
        }
    }

    private var noBudget: some View {
        VStack(alignment: .leading, spacing: 8) {
            label(widget.kind.title)
            empty(finance.awaitsPayday ? "Přišla výplata? Potvrď ji na webu." : "Nejdřív si nastav měsíční rozpočet.")
        }
        .padding(16)
    }

    @ViewBuilder
    private var forecast: some View {
        let period = finance.period(.month)
        let count = period.bucketCount(unit: period.lineUnit)
        if let forecast = finance.forecast {
            let line = finance.balanceLine(.month)
            chartCard(
                widget.kind.title, money(forecast.balance),
                change: .init(difference: forecast.change, ratio: nil), metric: .cashflow,
                caption: size == .small
                    ? "na konci měsíce"
                    : "do konce měsíce, podle \(forecast.months == 1 ? "minulého měsíce" : "posledních \(forecast.months) měsíců")",
                period: period
            ) {
                // Šedá čára od dneška ke konci měsíce je odhad.
                AnalyticsLineChart(
                    current: line,
                    previous: (line.last.map { [$0] } ?? []) + [.init(id: count - 1, value: forecast.balance)],
                    count: count
                )
            }
        } else {
            VStack(alignment: .leading, spacing: 8) {
                label(widget.kind.title)
                empty("Na odhad je potřeba aspoň jeden minulý měsíc záznamů.")
            }
            .padding(16)
        }
    }

    // MARK: - Výdaje

    private var categories: some View {
        let period = finance.period(widget.span)
        let data = finance.data(widget.categories)
        let entries = data.entries(.expenses, in: period)
        let groups = AnalyticsData.byCategory(entries, .expenses)
        let sum = AnalyticsData.total(entries, .expenses)

        return VStack(alignment: .leading, spacing: size == .small ? 2 : 12) {
            if groups.isEmpty {
                label(widget.kind.title)
                empty(Self.noExpenses)
            } else if size == .small {
                heading(widget.kind.title, money(groups[0].total))
                caption("\(groups[0].title) · \(Self.percent(groups[0].total / sum))")
                Spacer(minLength: 0)
                if widget.showsChart {
                    AnalyticsDonut(groups: groups, lineWidth: 6).frame(width: 56, height: 56)
                }
            } else {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        heading(widget.kind.title, money(sum))
                        caption(period.title)
                    }
                    Spacer(minLength: 8)
                    if widget.showsChart {
                        AnalyticsDonut(groups: groups, lineWidth: 6).frame(width: 64, height: 64)
                    }
                }
                ForEach(groups.prefix(size == .large ? groups.count : 3)) { group in
                    categoryRow(group)
                }
            }
        }
        .padding(16)
    }

    private func categoryRow(_ group: AnalyticsData.Group) -> some View {
        HStack(spacing: 8) {
            Circle().fill(group.category.color).frame(width: 8, height: 8)
            Text(group.title).font(.subheadline.weight(.medium))
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 1) {
                Text(money(group.total)).font(.subheadline)
                changeText(
                    finance.comparison(.expenses, widget.span, categories: [group.category]), metric: .expenses, font: .caption
                )
            }
        }
        .lineLimit(1)
    }

    private var largest: some View {
        let entries = finance.data(widget.categories).entries(.expenses, in: finance.period(widget.span))
            .sorted { $0.amount > $1.amount }
        return expenseList(
            "\(widget.kind.title) · \(finance.period(widget.span).title)",
            Array(entries.prefix(size == .large ? 6 : 3)), emptyText: Self.noExpenses
        )
    }

    private var recent: some View {
        let entries = finance.expenses.filter { !$0.isHiddenFromHome }.sorted { $0.date > $1.date }
        return expenseList(
            widget.kind.title, Array(entries.prefix(size == .large ? 6 : 3)), emptyText: "Zatím žádné transakce"
        )
    }

    private func expenseList(_ title: String, _ entries: [Expense], emptyText: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            label(title)
                .padding([.horizontal, .top], 16)
            if entries.isEmpty {
                empty(emptyText).padding(16)
            }
            ForEach(entries) { DashboardExpenseButton(expense: $0, isHidden: isHidden) }
        }
    }

    // MARK: - Předplatná

    private var upcoming: some View {
        let items = finance.upcoming
        return VStack(alignment: .leading, spacing: size == .small ? 2 : 12) {
            if items.isEmpty {
                label(widget.kind.title)
                empty("Žádná platba se neblíží.")
            } else if size == .small {
                heading(widget.kind.title, money(items[0].amount))
                Spacer(minLength: 0)
                Text(items[0].name).font(.subheadline.weight(.medium)).lineLimit(2)
                caption(dueText(items[0].nextBillingDate))
            } else {
                label(widget.kind.title)
                ForEach(items.prefix(size == .large ? 6 : 3)) { item in
                    HStack(spacing: 16) {
                        IconCircle(systemImage: item.category.systemImage, color: item.category.color)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(item.name).font(.body.weight(.medium))
                            Text(dueText(item.nextBillingDate))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 8)
                        Text(money(item.amount))
                    }
                    .lineLimit(1)
                }
            }
        }
        .padding(16)
    }

    private func dueText(_ date: Date) -> String {
        let calendar = AnalyticsPeriod.calendar
        let days = calendar.dateComponents(
            [.day], from: calendar.startOfDay(for: finance.now), to: calendar.startOfDay(for: date)
        ).day ?? 0
        switch days {
        case 0: return "Dnes"
        case 1: return "Zítra"
        case 2...14: return "Za \(Self.days(days))"
        default: return SkrblaTheme.formatDate(date)
        }
    }

    private var subscriptions: some View {
        VStack(alignment: .leading, spacing: 2) {
            heading(widget.kind.title, money(finance.monthlySubscriptions))
            caption("měsíčně")
            Spacer(minLength: 8)
            if size == .small {
                caption("\(money(finance.monthlySubscriptions * 12)) ročně")
                caption("\(finance.subscriptions.count) aktivních")
            } else {
                HStack(alignment: .top) {
                    figure("Ročně", money(finance.monthlySubscriptions * 12))
                    figure("Aktivních", "\(finance.subscriptions.count)")
                }
            }
        }
        .padding(16)
    }

    // MARK: - Postřehy a zkratky

    private var assistant: some View {
        insight(
            finance.expenses.isEmpty
                ? ["Zatím nemám z čeho vycházet. Zapiš pár výdajů a podívám se na to."]
                : Array(finance.insights.prefix(size == .large ? 3 : 1)),
            systemImage: "sparkles", color: SkrblaTheme.violet
        )
    }

    private var savingsRadar: some View {
        insight([finance.savingTip], systemImage: "dot.radiowaves.left.and.right", color: SkrblaTheme.mustard)
    }

    private func insight(_ texts: [String], systemImage: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                IconCircle(systemImage: systemImage, color: color)
                Text(widget.kind.title).font(.body.weight(.medium))
            }
            ForEach(texts, id: \.self) { text in
                Text(isHidden ? Self.maskingAmounts(in: text) : text)
                    .font(.subheadline)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
    }

    private var quickActions: some View {
        VStack(alignment: .leading, spacing: 0) {
            label(widget.kind.title)
            Spacer(minLength: 12)
            DashboardQuickActions(isCompact: size == .small)
            Spacer(minLength: 0)
        }
        .padding(16)
    }

    // MARK: - Stavební díly

    private func chartCard(
        _ title: String, _ value: String, change: DashboardFinance.Comparison?, metric: AnalyticsMetric,
        caption text: String?, period: AnalyticsPeriod, @ViewBuilder chart: () -> some View
    ) -> some View {
        let texts = VStack(alignment: .leading, spacing: 2) {
            heading(title, value)
            changeText(change, metric: metric, font: .footnote)
            // Popisek srovnání nemá bez srovnání smysl, schodek a přebytek ano.
            if let text, size != .small || metric == .cashflow, change != nil || widget.kind == .cashflow { caption(text) }
        }

        return Group {
            switch size {
            case .small:
                VStack(alignment: .leading, spacing: 8) {
                    texts
                    Spacer(minLength: 0)
                    if widget.showsChart { chart().frame(height: 48) }
                }
            case .medium:
                HStack(alignment: .top, spacing: 8) {
                    VStack(alignment: .leading) {
                        texts
                        Spacer(minLength: 0)
                        if !widget.kind.spans.isEmpty { caption(period.title) }
                    }
                    Spacer(minLength: 0)
                    if widget.showsChart {
                        chart().frame(width: Self.chartWidth, height: Self.cardHeight - 32)
                    }
                }
            case .large:
                VStack(alignment: .leading, spacing: 12) {
                    texts
                    if widget.showsChart {
                        chart().frame(height: 170)
                        HStack {
                            caption(period.startLabel)
                            Spacer()
                            caption(period.endLabel)
                        }
                    }
                }
            }
        }
        .padding(16)
    }

    private func ringCard(
        _ value: String, share: Double, color: Color, @ViewBuilder details: () -> some View
    ) -> some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                heading(widget.kind.title, value)
                details()
            }
            if size != .small, widget.showsChart {
                Spacer(minLength: 0)
                ZStack {
                    Circle().stroke(.primary.opacity(0.15), lineWidth: 6)
                    Circle()
                        .trim(from: 0, to: min(max(share, 0), 1))
                        .stroke(color, lineWidth: 6)
                        .rotationEffect(.degrees(-90))
                }
                .padding(3)
                .frame(width: 118, height: 118)
                .padding([.top, .trailing], 12)
                .accessibilityHidden(true)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .overlay(alignment: .bottom) {
            // Do malé karty se prstenec nevejde, stejný podíl ukáže proužek.
            if size == .small, widget.showsChart {
                Capsule()
                    .fill(.primary.opacity(0.15))
                    .overlay(alignment: .leading) {
                        GeometryReader { geometry in
                            Capsule().fill(color).frame(width: geometry.size.width * min(max(share, 0), 1))
                        }
                    }
                    .frame(height: 4)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 10)
                    .accessibilityHidden(true)
            }
        }
    }

    private func heading(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            label(title)
            Text(value)
                .font(.system(size: 24, weight: .bold))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        // Zmenšovat se smí jen kvůli šířce, ne když karta šetří výškou.
        .fixedSize(horizontal: false, vertical: true)
    }

    private func label(_ title: String) -> some View {
        Text(title)
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
    }

    private func caption(_ text: String) -> some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.leading)
    }

    private func empty(_ text: String) -> some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.leading)
    }

    private func figure(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            caption(title)
            Text(value)
                .font(.body.weight(.medium))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func legend(_ title: String, _ color: Color) -> some View {
        HStack(spacing: 4) {
            RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 8, height: 8)
            caption(title)
        }
    }

    /// „+6 420 Kč (+15,2 %)“ podle toho, co má widget zapnuté.
    @ViewBuilder
    private func changeText(
        _ change: DashboardFinance.Comparison?, metric: AnalyticsMetric, font: Font
    ) -> some View {
        if let change, abs(change.difference) >= 0.005 {
            let sign = change.difference > 0 ? "+" : "−"
            let amount = widget.showsAmountChange && !isHidden ? Self.signed(change.difference) : nil
            let percent = widget.showsPercentChange ? change.ratio.map { sign + Self.percent(abs($0)) } : nil
            let text = amount.map { amount in percent.map { "\(amount) (\($0))" } ?? amount } ?? percent
            if let text {
                Text(text)
                    .font(font)
                    .foregroundStyle(AnalyticsChange.isGood(change.difference, metric) ? SkrblaTheme.mint : SkrblaTheme.coral)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
    }

    // MARK: - Texty

    private static let noExpenses = "V tomhle období nejsou žádné výdaje."

    private func money(_ value: Double) -> String { isHidden ? "••••" : Self.money(value) }

    private static func money(_ value: Double) -> String {
        // Sčítání haléřů nechává drobné zbytky, které by se jinak vypsaly.
        let rounded = (value * 100).rounded() / 100
        return SkrblaTheme.formatCurrency(rounded == 0 ? 0 : rounded)
    }

    static func signed(_ value: Double) -> String {
        abs(value) < 0.005 ? money(0) : (value > 0 ? "+" : "−") + money(abs(value))
    }

    static func number(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...1)).locale(Locale(identifier: "cs_CZ")))
    }

    static func percent(_ value: Double) -> String { "\(number(value * 100))\u{00A0}%" }

    private static func days(_ count: Int) -> String {
        switch count {
        case 1: return "1 den"
        case 2...4: return "\(count) dny"
        default: return "\(count) dní"
        }
    }

    private func average(_ values: [Double]) -> Double {
        values.isEmpty ? 0 : (values.reduce(0, +) / Double(values.count)).rounded()
    }

    static func maskingAmounts(in text: String) -> String {
        text.replacingOccurrences(
            of: "-?[0-9][0-9\u{00A0}.,]*\u{00A0}Kč", with: "••••", options: .regularExpression
        )
    }

    private static func sinceCaption(_ span: AnalyticsSpan) -> String? {
        switch span {
        case .week: return "od začátku týdne"
        case .month: return "od začátku měsíce"
        case .halfYear: return "od začátku pololetí"
        case .year: return "od začátku roku"
        case .max: return nil
        }
    }

    private static func comparisonCaption(_ span: AnalyticsSpan) -> String? {
        switch span {
        case .week: return "oproti stejné části minulého týdne"
        case .month: return "oproti stejnému období minulého měsíce"
        case .halfYear: return "oproti stejné části minulého pololetí"
        case .year: return "oproti stejnému období loni"
        case .max: return nil
        }
    }
}

// MARK: - Části s vlastním klepnutím

private struct DashboardExpenseButton: View {
    let expense: Expense
    let isHidden: Bool

    @Environment(\.openExpense) private var openExpense

    var body: some View {
        Button {
            openExpense?(expense)
        } label: {
            ExpenseRowView(expense: expense, isAmountHidden: isHidden)
                .padding(16)
        }
        .buttonStyle(ExpenseRowPressStyle())
        .expenseRowActions(expense, isAmountHidden: isHidden) { openExpense?(expense) }
    }
}

private struct DashboardQuickActions: View {
    let isCompact: Bool

    @Environment(\.openAddSheet) private var openAddSheet
    @Environment(\.openHomeOverlay) private var openHomeOverlay

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            action("Výdaj", ExpenseKind.expense.systemImage) { openAddSheet?(.expense) }
            action("Příjem", ExpenseKind.income.systemImage) { openAddSheet?(.income) }
            if !isCompact {
                action("Analýzy", "chart.bar.fill") { openHomeOverlay?(.analytics) }
                action("Zeptat se", "sparkles") { openHomeOverlay?(.assistant) }
            }
        }
    }

    private func action(_ title: String, _ systemImage: String, perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            VStack(spacing: 8) {
                Image(systemName: systemImage)
                    .font(.system(size: 19, weight: .semibold))
                    .frame(width: 52, height: 52)
                    .background(.primary.opacity(0.1), in: Circle())
                Text(title)
                    .font(.system(.footnote, design: .rounded, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(SkrblaPressStyle())
    }
}

/// Dvojice sloupců příjmy a výdaje.
private struct DashboardPairedBars: View {
    let months: [DashboardFinance.Month]
    let showsLabels: Bool

    private static let formatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "cs_CZ")
        formatter.dateFormat = "LLL"
        return formatter
    }()

    var body: some View {
        let maximum = max(months.map { max($0.income, $0.expenses) }.max() ?? 0, 1)
        HStack(spacing: 4) {
            ForEach(months) { month in
                VStack(spacing: 6) {
                    HStack(alignment: .bottom, spacing: 3) {
                        bar(month.income / maximum, SkrblaTheme.mint)
                        bar(month.expenses / maximum, SkrblaTheme.coral)
                    }
                    if showsLabels {
                        Text(Self.formatter.string(from: month.start))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
        .accessibilityHidden(true)
    }

    private func bar(_ share: Double, _ color: Color) -> some View {
        GeometryReader { geometry in
            ZStack(alignment: .bottom) {
                RoundedRectangle(cornerRadius: 3)
                    .fill(LinearGradient(
                        colors: [.primary.opacity(0.1), .primary.opacity(0.03)], startPoint: .bottom, endPoint: .top
                    ))
                RoundedRectangle(cornerRadius: 3)
                    .fill(color)
                    .frame(height: share > 0 ? max(geometry.size.height * share, 3) : 0)
            }
        }
        .frame(maxWidth: 12)
    }
}
