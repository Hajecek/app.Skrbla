//
//  WidgetSummaryTests.swift
//  SkrblaTests
//

import Foundation
import Testing
@testable import Skrbla

@MainActor
struct WidgetSummaryTests {
    private static func date(_ month: Int, _ day: Int, _ hour: Int = 0) -> Date {
        AnalyticsPeriod.calendar.date(from: DateComponents(year: 2025, month: month, day: day, hour: hour))!
    }

    private let expenses = [
        Expense(title: "Říjen", amount: 9_000, date: date(10, 20)),
        Expense(title: "Nájem", amount: 1_600, date: date(11, 2)),
        Expense(title: "Oběd", amount: 200, date: date(11, 15, 11)),
        Expense(title: "Výplata", amount: 30_000, kind: .income, date: date(11, 15, 9))
    ]

    private func summary(budget: Double = 5_000) -> WidgetSummary {
        WidgetSummary(expenses: expenses, monthlyBudget: budget, now: Self.date(11, 15, 12))
    }

    @Test func todayMatchesDashboard() {
        let finance = DashboardFinance(
            expenses: expenses, activeSubscriptions: [],
            monthlyBudget: 5_000, monthSpent: 1_800, now: Self.date(11, 15, 12)
        )
        let today = summary().day(at: Self.date(11, 15, 12))
        #expect(today?.spent == finance.todaySpent)
        #expect(today?.limit == finance.todayLimit)
        #expect(today?.monthSpent == 1_800)
        #expect(today?.limit == 212)
    }

    @Test func midnightStartsNewDay() {
        let summary = summary()
        #expect(summary.day(at: Self.date(11, 16).addingTimeInterval(-1))?.spent == 200)
        let tomorrow = summary.day(at: Self.date(11, 16))
        #expect(tomorrow?.spent == 0)
        // 3 200 Kč na 15 dní.
        #expect(tomorrow?.limit == 213)
        #expect(tomorrow?.monthSpent == 1_800)
    }

    @Test func newMonthStartsWithFullBudget() {
        let first = summary().day(at: Self.date(12, 1))
        #expect(first?.monthSpent == 0)
        #expect(first?.limit == 161)
    }

    @Test func noLimitWithoutBudget() {
        let today = summary(budget: 0).day(at: Self.date(11, 15, 12))
        #expect(today?.spent == 200)
        #expect(today != nil && today?.limit == nil)
    }

    @Test func redrawsEveryMidnightUntilEnd() {
        let summary = summary()
        let now = Self.date(11, 15, 12)
        let dates = summary.refreshDates(from: now)
        #expect(dates.prefix(2) == [now, Self.date(11, 16)])
        #expect(dates.last == summary.end)
        #expect(dates.count == WidgetSummary.dayCount + 1)
        #expect(summary.day(at: summary.end) == nil)
    }

    @Test func survivesSharedStorage() {
        let suite = "WidgetSummaryTests.\(UUID())"
        let defaults = UserDefaults(suiteName: suite)
        defer { defaults?.removePersistentDomain(forName: suite) }
        let summary = summary()
        WidgetSummary.save(summary, to: defaults)
        #expect(WidgetSummary.load(from: defaults) == summary)
        WidgetSummary.save(nil, to: defaults)
        #expect(WidgetSummary.load(from: defaults) == nil)
    }

    @Test func appGroupIsAvailable() {
        // Bez entitlementu by souhrn k widgetu nedorazil.
        let url = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: WidgetSummary.appGroup)
        #expect(url != nil)
    }
}
