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

    @Test func weekStartsOnMondayAndIgnoresLaterExpenses() {
        // 15. 11. 2025 je sobota.
        let week = summary().week(at: Self.date(11, 15, 12))
        #expect(week.first??.start == Self.date(11, 10))
        // 3 400 Kč na 21 dní; sobotní oběd pondělní limit nezmění.
        #expect(week.first??.limit == 161)
        #expect(week.first??.isOver == false)
        #expect(week[5]?.spent == 200)
    }

    @Test func daysBeforeFirstExpenseAreEmpty() {
        let summary = WidgetSummary(
            expenses: [Expense(title: "Oběd", amount: 200, date: Self.date(11, 13, 11))],
            monthlyBudget: 5_000, now: Self.date(11, 15, 12)
        )
        #expect(summary.week(at: Self.date(11, 15)).map { $0 != nil } == [false, false, false, true, true, true, true])
    }

    @Test func framesMoveThenFollowMidnights() {
        let summary = summary()
        let now = Self.date(11, 15, 12)
        let frames = WidgetFrame.plan(from: now, summary: summary)
        #expect(frames.first?.date == now)
        #expect(zip(frames, frames.dropFirst()).allSatisfy { $0.date < $1.date })
        #expect(frames.contains { $0.date == Self.date(11, 15, 22) })
        #expect(frames.contains { $0.date == Self.date(11, 16) })
        #expect(frames.last?.date == summary.end)
        #expect(summary.day(at: summary.end) == nil)
        // Po rozhýbání se maskot nikdy nezastaví uprostřed mrknutí.
        #expect(frames.dropFirst(WidgetFrame.burst - 1).allSatisfy { $0.frame != 2 })
    }

    @Test func pokeMovesMascotAtOnce() {
        let now = Self.date(11, 15, 12)
        let frames = WidgetFrame.plan(from: now, summary: summary(), isPoked: true)
        #expect(frames.first == WidgetFrame(date: now, frame: 1))
        #expect(frames.dropFirst(WidgetFrame.burst - 2).allSatisfy { $0.frame != 2 })
    }

    @Test(arguments: [
        (0.0, 12, MascotMood.fresh), (200, 12, .chill), (300, 12, .careful), (450, 12, .nervous),
        (501, 12, .over), (501, 23, .over), (200, 23, .asleep), (200, 5, .asleep)
    ])
    func moodFollowsLimit(spent: Double, hour: Int, mood: MascotMood) {
        let day = WidgetSummary.Day(start: Self.date(11, 15), spent: spent, limit: 500, monthSpent: 3_000)
        #expect(MascotMood(day: day, monthlyBudget: 10_000, date: Self.date(11, 15, hour)) == mood)
    }

    @Test func moodWithoutBudgetOrNumbers() {
        let date = Self.date(11, 15, 12)
        var day = WidgetSummary.Day(start: date, spent: 10, limit: nil, monthSpent: 10)
        #expect(MascotMood(day: day, monthlyBudget: 0, date: date) == .noBudget)
        // Na rozpočet čeká i v noci.
        #expect(MascotMood(day: day, monthlyBudget: 0, date: Self.date(11, 15, 23)) == .noBudget)
        day.limit = 0
        #expect(MascotMood(day: day, monthlyBudget: 10, date: date) == .over)
        day.spent = 0
        #expect(MascotMood(day: day, monthlyBudget: 10, date: date) == .broke)
        #expect(MascotMood(day: nil, monthlyBudget: 10, date: date) == .away)
    }

    @Test func waitingMascotAsksForBudget() {
        let lines = (0..<24).map { MascotMood.noBudget.line(at: Self.date(11, 15, $0)) }
        #expect(Set(lines).count == 3)
        // Smutný maskot se po ťuknutí nesměje.
        #expect(MascotMood.noBudget.pokedLine.contains("rozpočet"))
        #expect(MascotMood.chill.pokedLine != MascotMood.noBudget.pokedLine)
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
