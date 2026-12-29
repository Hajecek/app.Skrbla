//
//  DashboardFinance.swift
//  Skrbla
//
//  Jeden společný zdroj čísel pro všechny widgety. Součty počítá `AnalyticsData`,
//  rozpočet `FinanceStore`, postřehy `AssistantEngine`.
//

import Combine
import Foundation

@MainActor
final class DashboardFinance {
    struct Comparison: Equatable {
        let difference: Double
        /// Poměr k předchozí hodnotě; nil, když z ní procenta nejdou spočítat.
        let ratio: Double?
    }

    struct Month: Identifiable {
        let start: Date
        let income: Double
        let expenses: Double
        var id: Date { start }
    }

    struct Forecast {
        let balance: Double
        let change: Double
        /// Z kolika minulých měsíců odhad vychází.
        let months: Int
    }

    let expenses: [Expense]
    let subscriptions: [SubscriptionItem]
    /// Rozpočet zadaný v aplikaci. Platí, dokud není plán z webu.
    let monthlyBudget: Double
    let monthSpent: Double
    let webPlan: WebPlan?
    let now: Date

    private let calendar = AnalyticsPeriod.calendar
    private var cache: [Set<ExpenseCategory>: AnalyticsData] = [:]

    init(
        expenses: [Expense], activeSubscriptions: [SubscriptionItem],
        monthlyBudget: Double, monthSpent: Double, webPlan: WebPlan? = nil, now: Date = Date()
    ) {
        self.expenses = expenses
        subscriptions = activeSubscriptions
        self.monthlyBudget = monthlyBudget
        self.monthSpent = monthSpent
        self.webPlan = webPlan
        self.now = now
    }

    convenience init(store: FinanceStore) {
        self.init(
            expenses: store.expenses, activeSubscriptions: store.activeSubscriptions,
            monthlyBudget: store.monthlyBudget, monthSpent: store.thisMonthSpent, webPlan: store.plan
        )
    }

    /// Převody vyřazené z analýz se do příjmů ani výdajů nepočítají.
    func data(_ categories: Set<ExpenseCategory> = []) -> AnalyticsData {
        if let data = cache[categories] { return data }
        let data = AnalyticsData(expenses: expenses, categories: categories)
        cache[categories] = data
        return data
    }

    func period(_ span: AnalyticsSpan) -> AnalyticsPeriod {
        span == .max
            ? AnalyticsPeriod.all(span: .max, dates: data().dates)[0]
            : AnalyticsPeriod.containing(now, span: span)
    }

    // MARK: - Srovnání

    /// Stejně dlouhá část předchozího období. Bez historie není s čím srovnávat.
    private func previousPart(of period: AnalyticsPeriod) -> AnalyticsPeriod? {
        guard let previous = period.previous, let first = data().dates?.lowerBound else { return nil }
        let end = min(previous.start.addingTimeInterval(now.timeIntervalSince(period.start)), previous.end)
        return first < end ? AnalyticsPeriod(start: previous.start, end: end, span: previous.span) : nil
    }

    func comparison(
        _ metric: AnalyticsMetric, _ span: AnalyticsSpan, categories: Set<ExpenseCategory> = []
    ) -> Comparison? {
        let period = period(span)
        guard let previous = previousPart(of: period) else { return nil }
        let data = data(categories)
        return Self.compare(data.total(metric, in: period), with: data.total(metric, in: previous))
    }

    private static func compare(_ value: Double, with previous: Double) -> Comparison {
        let difference = value - previous
        return Comparison(difference: difference, ratio: previous > 0 ? difference / previous : nil)
    }

    // MARK: - Zůstatek

    /// Záznamy do teď; budoucí platby v zůstatku ještě nejsou.
    private lazy var past = AnalyticsData(expenses: expenses.filter { $0.date <= now }, category: nil)

    private(set) lazy var balance = AnalyticsData.total(past.entries, .cashflow)

    /// Změna od začátku období.
    func balanceChange(_ span: AnalyticsSpan) -> Comparison? {
        let period = period(span)
        guard span != .max, let first = past.dates?.lowerBound, first < period.start else { return nil }
        return Self.compare(balance, with: balance - past.total(.cashflow, in: period))
    }

    func balanceLine(_ span: AnalyticsSpan) -> [AnalyticsData.Point] {
        let period = period(span)
        let opening = balance - past.total(.cashflow, in: period)
        return past.line(.cashflow, in: period).map { .init(id: $0.id, value: opening + $0.value) }
    }

    /// Zbytek měsíce podle průměru toho, jak dopadl ve třech posledních měsících.
    private(set) lazy var forecast: Forecast? = {
        guard let first = data().dates?.lowerBound else { return nil }
        let elapsed = now.timeIntervalSince(period(.month).start)
        var rests: [Double] = []
        var month = period(.month)
        for _ in 0..<3 {
            guard let previous = month.previous else { break }
            let cut = min(previous.start.addingTimeInterval(elapsed), previous.end)
            guard first < cut else { break }
            rests.append(past.total(.cashflow, in: AnalyticsPeriod(start: cut, end: previous.end, span: nil)))
            month = previous
        }
        guard !rests.isEmpty else { return nil }
        let change = rests.reduce(0, +) / Double(rests.count)
        return Forecast(balance: balance + change, change: change, months: rests.count)
    }()

    // MARK: - Příjmy a výdaje

    /// Nejvýš `count` posledních měsíců, ale nikdy před první záznam.
    func months(_ count: Int) -> [Month] {
        guard let first = data().dates?.lowerBound else { return [] }
        var month = period(.month)
        var result: [Month] = []
        while result.count < count, month.end > first {
            result.append(Month(
                start: month.start,
                income: data().total(.income, in: month),
                expenses: data().total(.expenses, in: month)
            ))
            guard let previous = month.previous else { break }
            month = previous
        }
        return result.reversed()
    }

    private func savingsRate(in period: AnalyticsPeriod) -> Double? {
        let income = data().total(.income, in: period)
        guard income > 0 else { return nil }
        return (income - data().total(.expenses, in: period)) / income
    }

    func savingsRate(_ span: AnalyticsSpan) -> Double? { savingsRate(in: period(span)) }

    /// Rozdíl v procentních bodech, 0,05 = 5 bodů.
    func savingsRateChange(_ span: AnalyticsSpan) -> Double? {
        guard let rate = savingsRate(span), let part = previousPart(of: period(span)),
              let previous = savingsRate(in: part) else { return nil }
        return rate - previous
    }

    // MARK: - Rozpočet

    /// Plán z webu přepočítaný na teď, `nil` = platí rozpočet z aplikace.
    private(set) lazy var plan = webPlan.map { PlanOutlook($0, expenses: expenses, now: now) }

    /// Výplata měla přijít a na webu ji nikdo nepotvrdil. Do té doby limit není.
    var awaitsPayday: Bool { plan?.awaitsPayday ?? false }

    /// Celá částka na období, `nil` = není rozpočet, nebo se čeká na výplatu.
    var budget: Double? {
        if let plan { return plan.awaitsPayday ? nil : plan.total }
        return monthlyBudget > 0 ? monthlyBudget : nil
    }

    var budgetSpent: Double { plan?.spent ?? monthSpent }

    var remainingBudget: Double { plan?.remaining ?? monthlyBudget - monthSpent }

    /// Do kdy musí rozpočet vydržet: „do 7. ledna“ podle plánu, jinak „do konce měsíce“.
    var deadline: String { plan?.deadline ?? "do konce měsíce" }

    /// Dnů do konce období včetně dneška.
    var daysLeft: Int {
        plan?.daysLeft ?? max(calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: period(.month).end).day ?? 1, 1)
    }

    /// Stejný výpočet jako v odpovědi asistenta na rozpočet.
    var safeDaily: Double? {
        if let plan { return plan.daily }
        guard monthlyBudget > 0 else { return nil }
        return (max(remainingBudget, 0) / Double(daysLeft)).rounded(.down)
    }

    private var todayEntries: [Expense] {
        expenses.filter { $0.kind == .expense && calendar.isDate($0.date, inSameDayAs: now) }
    }

    /// Dnešní výdaje, které se počítají do limitu. Pravidelné platby plán odečetl už předem.
    var todayCounted: [Expense] { todayEntries.filter { webPlan?.counts($0) ?? !$0.isExcludedFromAnalytics } }

    var todaySpent: Double { todayCounted.reduce(0) { $0 + $1.amount } }

    /// Kolik na dnešek vycházelo, než se dnes začalo utrácet.
    var todayLimit: Double? {
        if let plan { return plan.limit(on: calendar.startOfDay(for: now)) }
        guard monthlyBudget > 0 else { return nil }
        let beforeToday = remainingBudget + todayEntries.reduce(0) { $0 + $1.amount }
        return (max(beforeToday, 0) / Double(daysLeft)).rounded(.down)
    }

    // MARK: - Předplatná

    var upcoming: [SubscriptionItem] {
        let today = calendar.startOfDay(for: now)
        return subscriptions.filter { $0.nextBillingDate >= today }
    }

    var monthlySubscriptions: Double { subscriptions.reduce(0) { $0 + $1.monthlyCost } }

    // MARK: - Postřehy

    private var engine: AssistantEngine {
        AssistantEngine(
            expenses: expenses, subscriptions: subscriptions, monthlyBudget: monthlyBudget, webPlan: webPlan, now: now
        )
    }

    private(set) lazy var savingTip = engine.answer(to: "Kde se dá ušetřit?")

    private(set) lazy var insights: [String] = [
        engine.answer(to: "Jak si stojím oproti minulému měsíci?"),
        engine.answer(to: "Jaký byl největší výdaj?"),
        engine.answer(to: "Kolik zbývá z rozpočtu?")
    ]
}

/// Přepočítá čísla jen při změně dat nebo dne, ne při každém překreslení obrazovky.
@MainActor
final class DashboardFinanceSource: ObservableObject {
    @Published private(set) var finance: DashboardFinance
    private var subscription: AnyCancellable?

    init(store: FinanceStore) {
        finance = DashboardFinance(store: store)
        let newDay = NotificationCenter.default.publisher(for: .NSCalendarDayChanged).map { _ in }
        subscription = store.objectWillChange.map { _ in }
            .merge(with: newDay)
            // `objectWillChange` přijde ještě před změnou.
            .receive(on: DispatchQueue.main)
            .sink { [weak self, weak store] _ in
                guard let self, let store else { return }
                finance = DashboardFinance(store: store)
            }
    }
}
