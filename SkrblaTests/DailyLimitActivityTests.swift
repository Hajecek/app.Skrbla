//
//  DailyLimitActivityTests.swift
//  SkrblaTests
//

import Foundation
import Testing
@testable import Skrbla

@MainActor
struct DailyLimitActivityTests {
    private typealias State = DailyLimitAttributes.ContentState

    private static func date(_ day: Int, _ hour: Int) -> Date {
        AnalyticsPeriod.calendar.date(from: DateComponents(year: 2025, month: 11, day: day, hour: hour))!
    }

    /// 30. listopadu: do konce měsíce zbývá jediný den, limit je tedy celý zbytek rozpočtu.
    private func state(_ expenses: [Expense], budget: Double = 1_000) -> State? {
        State(
            finance: DashboardFinance(
                expenses: expenses, activeSubscriptions: [], monthlyBudget: budget,
                monthSpent: expenses.filter { $0.kind == .expense }.reduce(0) { $0 + $1.amount },
                now: Self.date(30, 20)
            ),
            hidesAmounts: false
        )
    }

    @Test func sumsTodayByCategory() throws {
        let state = try #require(state([
            Expense(title: "Káva", amount: 80, category: .food, date: Self.date(30, 8)),
            Expense(title: "Vlak", amount: 100, category: .transport, date: Self.date(30, 23)),
            Expense(title: "Oběd", amount: 170, category: .food, date: Self.date(30, 9)),
            Expense(title: "Včera", amount: 200, category: .shopping, date: Self.date(29, 12)),
            Expense(title: "Výplata", amount: 900, kind: .income, date: Self.date(30, 10))
        ]))
        #expect(state.limit == 800)
        #expect(state.spent == 350)
        #expect(state.remaining == 450)
        #expect(state.slices == [.init(category: .food, amount: 250), .init(category: .transport, amount: 100)])
        #expect(state.lastTitle == "Vlak")
    }

    @Test func nothingToShowWithoutBudgetOrExpense() {
        #expect(state([Expense(title: "Káva", amount: 80, date: Self.date(30, 8))], budget: 0) == nil)
        #expect(state([Expense(title: "Včera", amount: 80, date: Self.date(29, 8))]) == nil)
        #expect(state([
            Expense(title: "Převod", amount: 80, date: Self.date(30, 8), isExcludedFromAnalytics: true)
        ]) == nil)
    }

    @Test func alertsOnlyWhenCrossingLimit() throws {
        let under = try #require(state([Expense(title: "Káva", amount: 80, date: Self.date(30, 8))]))
        let over = try #require(state([Expense(title: "Boty", amount: 1_500, date: Self.date(30, 8))]))
        #expect(over.isOver)
        #expect(over.share == 1.5)
        #expect(LiveActivityManager.alert(from: under, to: over) != nil)
        #expect(LiveActivityManager.alert(from: over, to: over) == nil)
        #expect(LiveActivityManager.alert(from: over.emptied, to: under) == nil)
    }

    @Test func exhaustedBudgetIsFullNotInfinite() throws {
        let state = try #require(state([
            Expense(title: "Nájem", amount: 2_000, date: Self.date(5, 8)),
            Expense(title: "Káva", amount: 80, date: Self.date(30, 8))
        ]))
        #expect(state.limit == 0)
        #expect(state.share == 1)
        #expect(state.emptied.share == 0)
        #expect(state.mood(isStale: false) == .over)
        #expect(state.emptied.mood(isStale: false) == .fresh)
    }

    @Test func mascotReactsThenRests() throws {
        let state = try #require(state([Expense(title: "Boty", amount: 1_500, date: Self.date(30, 8))]))
        #expect(state.isBroke)
        #expect(state.mood(isStale: false) == .over)
        #expect(state.mood(isStale: true) == .asleep)
        // Po scénce musí stav odpovídat datům, jinak by se scénka přehrála znovu.
        #expect(State.reaction.last == state.pose)
        #expect(state.posed(3).posed(0) == state)
    }
}
