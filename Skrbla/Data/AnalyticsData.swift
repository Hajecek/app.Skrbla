//
//  AnalyticsData.swift
//  Skrbla
//
//  Období a součty pro obrazovku Analýzy.
//

import Foundation

enum AnalyticsMetric: Hashable {
    case expenses
    case income
    case cashflow

    var title: String {
        switch self {
        case .expenses: return "Výdaje"
        case .income: return "Příjem"
        case .cashflow: return "Čistý cashflow"
        }
    }

    /// Kolik záznam do ukazatele přidá; nil, když do něj nepatří.
    func value(of expense: Expense) -> Double? {
        switch self {
        case .expenses: return expense.kind == .expense ? expense.amount : nil
        case .income: return expense.kind == .income ? expense.amount : nil
        case .cashflow: return expense.kind == .income ? expense.amount : -expense.amount
        }
    }
}

enum AnalyticsSpan: String, CaseIterable, Identifiable, Hashable {
    case week = "1t"
    case month = "1m"
    case halfYear = "6m"
    case year = "1r"
    case max = "Max"

    var id: String { rawValue }

    var accessibilityName: String {
        switch self {
        case .week: return "Týden"
        case .month: return "Měsíc"
        case .halfYear: return "Půl roku"
        case .year: return "Rok"
        case .max: return "Za celou dobu"
        }
    }
}

struct AnalyticsPeriod: Identifiable, Hashable {
    let start: Date
    /// První okamžik po skončení období.
    let end: Date
    /// nil = vlastní rozsah z kalendáře.
    let span: AnalyticsSpan?

    var id: Date { start }

    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "cs_CZ")
        calendar.firstWeekday = 2
        calendar.minimumDaysInFirstWeek = 4
        return calendar
    }()

    func contains(_ date: Date) -> Bool {
        date >= start && date < end
    }

    var isCurrent: Bool { contains(Date()) }

    /// Období daného rozsahu, do kterého spadá `date`.
    static func containing(_ date: Date, span: AnalyticsSpan) -> AnalyticsPeriod {
        let component: Calendar.Component = switch span {
        case .week: .weekOfYear
        case .month, .halfYear: .month
        case .year, .max: .year
        }
        let interval = calendar.dateInterval(of: component, for: date)
            ?? DateInterval(start: calendar.startOfDay(for: date), duration: 86_400)
        guard span == .halfYear else {
            return AnalyticsPeriod(start: interval.start, end: interval.end, span: span)
        }
        let month = calendar.component(.month, from: date)
        let start = calendar.date(byAdding: .month, value: -((month - 1) % 6), to: interval.start) ?? interval.start
        return AnalyticsPeriod(start: start, end: adding(1, of: .halfYear, to: start), span: span)
    }

    private static func adding(_ count: Int, of span: AnalyticsSpan, to date: Date) -> Date {
        let result: Date? = switch span {
        case .week: calendar.date(byAdding: .day, value: 7 * count, to: date)
        case .month: calendar.date(byAdding: .month, value: count, to: date)
        case .halfYear: calendar.date(byAdding: .month, value: 6 * count, to: date)
        case .year, .max: calendar.date(byAdding: .year, value: count, to: date)
        }
        return result ?? date
    }

    /// Všechna období od prvního záznamu do dneška, nejstarší první.
    static func all(span: AnalyticsSpan, dates: ClosedRange<Date>?) -> [AnalyticsPeriod] {
        let now = Date()
        let first = min(dates?.lowerBound ?? now, now)
        let last = max(dates?.upperBound ?? now, now)

        if span == .max {
            let start = calendar.dateInterval(of: .month, for: first)?.start ?? first
            let today = calendar.startOfDay(for: last)
            return [AnalyticsPeriod(start: start, end: adding(1, to: today), span: .max)]
        }

        var period = containing(now, span: span)
        var periods = [period]
        // Aspoň pár starších období, ať je kam listovat i s prázdnou historií.
        while period.start > first || periods.count < 4 {
            period = AnalyticsPeriod(start: adding(-1, of: span, to: period.start), end: period.start, span: span)
            periods.append(period)
        }
        return periods.reversed()
    }

    static func custom(from: Date, to: Date) -> AnalyticsPeriod {
        let start = calendar.startOfDay(for: min(from, to))
        let lastDay = calendar.startOfDay(for: max(from, to))
        return AnalyticsPeriod(start: start, end: adding(1, to: lastDay), span: nil)
    }

    private static func adding(_ days: Int, to date: Date) -> Date {
        calendar.date(byAdding: .day, value: days, to: date) ?? date
    }

    /// Předchozí stejně dlouhé období; „Max“ žádné nemá.
    var previous: AnalyticsPeriod? {
        switch span {
        case .max:
            return nil
        case nil:
            let days = Self.calendar.dateComponents([.day], from: start, to: end).day ?? 1
            return AnalyticsPeriod(start: Self.adding(-days, to: start), end: start, span: nil)
        case let span?:
            return AnalyticsPeriod(start: Self.adding(-1, of: span, to: start), end: start, span: span)
        }
    }

    // MARK: - Popisky

    private static func format(_ date: Date, _ pattern: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "cs_CZ")
        formatter.calendar = calendar
        formatter.dateFormat = pattern
        return formatter.string(from: date)
    }

    private var lastDay: Date { Self.adding(-1, to: end) }

    private var isThisYear: Bool {
        Self.calendar.isDate(start, equalTo: Date(), toGranularity: .year)
    }

    var title: String {
        switch span {
        case .week:
            if isCurrent { return "Tento týden" }
            return rangeTitle
        case .month:
            if isCurrent { return "Tento měsíc" }
            return Self.format(start, isThisYear ? "LLLL" : "LLLL yyyy")
        case .halfYear:
            return "\(Self.format(start, "LLL"))–\(Self.format(lastDay, "LLL yyyy"))"
        case .year:
            return isCurrent ? "Tento rok" : Self.format(start, "yyyy")
        case .max:
            return "Za celou dobu"
        case nil:
            return rangeTitle
        }
    }

    private var rangeTitle: String {
        let year = isThisYear ? "" : " yyyy"
        if Self.calendar.isDate(start, inSameDayAs: lastDay) {
            return Self.format(start, "d. LLL\(year)")
        }
        let sameMonth = Self.calendar.isDate(start, equalTo: lastDay, toGranularity: .month)
        let sameYear = Self.calendar.isDate(start, equalTo: lastDay, toGranularity: .year)
        let from = Self.format(start, sameMonth ? "d." : sameYear ? "d. LLL" : "d. LLL yyyy")
        return "\(from) – \(Self.format(lastDay, "d. LLL\(year)"))"
    }

    private var edgePattern: String {
        (Self.calendar.dateComponents([.day], from: start, to: end).day ?? 0) > 366 ? "LLL yyyy" : "d LLL"
    }

    var startLabel: String { Self.format(start, edgePattern) }
    var endLabel: String { Self.format(lastDay, edgePattern) }

    // MARK: - Dělení na sloupce

    private var dayCount: Int {
        Self.calendar.dateComponents([.day], from: start, to: end).day ?? 1
    }

    /// Čára roste po dnech, jen u opravdu dlouhých období po měsících.
    var lineUnit: Calendar.Component { dayCount > 800 ? .month : .day }

    var barUnit: Calendar.Component {
        if dayCount <= 31 { return .day }
        if dayCount <= 92 { return .weekOfYear }
        return dayCount <= 1_100 ? .month : .year
    }

    /// Pořadí dílku, do kterého datum patří; dílky začínají od `start`.
    func index(of date: Date, unit: Calendar.Component) -> Int {
        let calendar = Self.calendar
        let from = calendar.dateInterval(of: unit, for: start)?.start ?? start
        let to = calendar.dateInterval(of: unit, for: date)?.start ?? date
        return calendar.dateComponents([unit], from: from, to: to).value(for: unit) ?? 0
    }

    func bucketCount(unit: Calendar.Component) -> Int {
        index(of: lastDay, unit: unit) + 1
    }
}

/// Záznamy, které se do analýz počítají, a součty nad nimi.
struct AnalyticsData {
    struct Point: Identifiable {
        let id: Int
        let value: Double
    }

    struct Group: Identifiable {
        let id: String
        let title: String
        let category: ExpenseCategory
        let entries: [Expense]
        let total: Double
    }

    let entries: [Expense]
    /// Rozpětí všech záznamů bez ohledu na filtr, aby se při filtrování neměnila nabídka období.
    let dates: ClosedRange<Date>?

    init(expenses: [Expense], category: ExpenseCategory?) {
        self.init(expenses: expenses, categories: category.map { [$0] } ?? [])
    }

    /// Prázdný výběr kategorií znamená všechny.
    init(expenses: [Expense], categories: Set<ExpenseCategory>) {
        let included = expenses.filter { !$0.isExcludedFromAnalytics }
        entries = categories.isEmpty ? included : included.filter { categories.contains($0.category) }
        let dates = included.map(\.date)
        if let first = dates.min(), let last = dates.max() {
            self.dates = first...last
        } else {
            self.dates = nil
        }
    }

    func entries(_ metric: AnalyticsMetric, in period: AnalyticsPeriod) -> [Expense] {
        entries
            .filter { period.contains($0.date) && metric.value(of: $0) != nil }
            .sorted { $0.date > $1.date }
    }

    static func total(_ entries: [Expense], _ metric: AnalyticsMetric) -> Double {
        entries.reduce(0) { $0 + (metric.value(of: $1) ?? 0) }
    }

    func total(_ metric: AnalyticsMetric, in period: AnalyticsPeriod) -> Double {
        Self.total(entries(metric, in: period), metric)
    }

    /// O kolik se období liší od předchozího; rozběhnuté období se porovnává se stejně dlouhým úsekem.
    func change(_ metric: AnalyticsMetric, in period: AnalyticsPeriod) -> Double? {
        guard var previous = period.previous, let first = dates?.lowerBound, first < previous.end else { return nil }
        if period.isCurrent {
            let elapsed = Date().timeIntervalSince(period.start)
            previous = AnalyticsPeriod(
                start: previous.start,
                end: min(previous.start.addingTimeInterval(elapsed), previous.end),
                span: previous.span
            )
        }
        let difference = total(metric, in: period) - total(metric, in: previous)
        return abs(difference) < 0.005 ? nil : difference
    }

    func bars(_ metric: AnalyticsMetric, in period: AnalyticsPeriod) -> [Point] {
        points(metric, in: period, unit: period.barUnit)
    }

    /// Průběžný součet; rozběhnuté období končí dneškem.
    func line(_ metric: AnalyticsMetric, in period: AnalyticsPeriod) -> [Point] {
        let unit = period.lineUnit
        // Záznam s budoucím datem čáru prodlouží, ať konec sedí s částkou nahoře.
        let latest = max(entries(metric, in: period).first?.date ?? period.start, Date())
        let lastIndex = period.isCurrent ? period.index(of: latest, unit: unit) : .max
        var sum = 0.0
        return points(metric, in: period, unit: unit)
            .prefix { $0.id <= lastIndex }
            .map { point in
                sum += point.value
                return Point(id: point.id, value: sum)
            }
    }

    private func points(_ metric: AnalyticsMetric, in period: AnalyticsPeriod, unit: Calendar.Component) -> [Point] {
        var values = [Double](repeating: 0, count: max(period.bucketCount(unit: unit), 1))
        for entry in entries(metric, in: period) {
            let index = period.index(of: entry.date, unit: unit)
            if values.indices.contains(index) { values[index] += metric.value(of: entry) ?? 0 }
        }
        return values.enumerated().map { Point(id: $0.offset, value: $0.element) }
    }

    static func byCategory(_ entries: [Expense], _ metric: AnalyticsMetric) -> [Group] {
        Dictionary(grouping: entries, by: \.category).map { category, items in
            Group(
                id: category.rawValue, title: category.rawValue, category: category,
                entries: items, total: total(items, metric)
            )
        }
        .sorted { (abs($0.total), $1.title) > (abs($1.total), $0.title) }
    }

    static func byMerchant(_ entries: [Expense], _ metric: AnalyticsMetric) -> [Group] {
        Dictionary(grouping: entries) {
            $0.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        }
        .compactMap { key, items in
            guard let latest = items.first else { return nil }
            return Group(
                id: key, title: latest.title, category: latest.category,
                entries: items, total: total(items, metric)
            )
        }
        .sorted { (abs($0.total), $1.title) > (abs($1.total), $0.title) }
    }

    static func countText(_ count: Int) -> String {
        switch count {
        case 1...4: return "\(count) transakce"
        default: return "\(count) transakcí"
        }
    }
}
