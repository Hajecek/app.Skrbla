//
//  DashboardTests.swift
//  SkrblaTests
//

import Foundation
import Testing
@testable import Skrbla

@MainActor
struct DashboardFinanceTests {
    // `AnalyticsData` se ptá na skutečný dnešek, proto se testuje jen to, co řídí `now`.
    private static func date(_ month: Int, _ day: Int, _ hour: Int = 12) -> Date {
        AnalyticsPeriod.calendar.date(from: DateComponents(year: 2025, month: month, day: day, hour: hour))!
    }

    private func finance(
        _ expenses: [Expense], subscriptions: [SubscriptionItem] = [], budget: Double = 0, spent: Double = 0
    ) -> DashboardFinance {
        DashboardFinance(
            expenses: expenses, activeSubscriptions: subscriptions,
            monthlyBudget: budget, monthSpent: spent, now: Self.date(11, 15)
        )
    }

    @Test func comparesWithSamePartOfPreviousMonth() {
        let finance = finance([
            Expense(title: "Letos", amount: 900, date: Self.date(11, 3)),
            Expense(title: "Minule do půlky", amount: 1_000, date: Self.date(10, 5)),
            Expense(title: "Minule po půlce", amount: 5_000, date: Self.date(10, 25))
        ])
        #expect(finance.comparison(.expenses, .month) == .init(difference: -100, ratio: -0.1))
    }

    @Test func noComparisonWithoutHistory() {
        let finance = finance([
            Expense(title: "Letos", amount: 900, date: Self.date(11, 3)),
            Expense(title: "Až po srovnávané části", amount: 5_000, date: Self.date(10, 25))
        ])
        #expect(finance.comparison(.expenses, .month) == nil)
        #expect(finance.forecast == nil)
    }

    @Test func transfersAndFutureStayOutOfBalance() {
        let finance = finance([
            Expense(title: "Výplata", amount: 40_000, kind: .income, date: Self.date(10, 10)),
            Expense(title: "Nájem", amount: 10_000, date: Self.date(11, 1)),
            Expense(title: "Převod", amount: 5_000, date: Self.date(11, 2), isExcludedFromAnalytics: true),
            Expense(title: "Zítra", amount: 700, date: Self.date(11, 16))
        ])
        #expect(finance.balance == 30_000)
        #expect(finance.balanceChange(.month) == .init(difference: -10_000, ratio: -0.25))
    }

    @Test func categoryFilterKeepsHistory() {
        let finance = finance([
            Expense(title: "Kino", amount: 300, category: .entertainment, date: Self.date(11, 3)),
            Expense(title: "Oběd", amount: 200, category: .food, date: Self.date(10, 3))
        ])
        #expect(finance.comparison(.expenses, .month, categories: [.entertainment]) == .init(difference: 300, ratio: nil))
    }

    @Test func forecastAveragesRestOfMonths() {
        let finance = finance([
            Expense(title: "Start", amount: 10_000, kind: .income, date: Self.date(9, 1)),
            Expense(title: "Září", amount: 1_000, date: Self.date(9, 25)),
            Expense(title: "Říjen", amount: 3_000, date: Self.date(10, 25))
        ])
        #expect(finance.forecast?.months == 2)
        #expect(finance.forecast?.change == -2_000)
        #expect(finance.forecast?.balance == 4_000)
    }

    @Test func dailyLimits() {
        // Od 15. do 30. listopadu je 16 dní.
        let finance = finance(
            [Expense(title: "Oběd", amount: 200, date: Self.date(11, 15, 11))], budget: 5_000, spent: 1_800
        )
        #expect(finance.daysLeft == 16)
        #expect(finance.safeDaily == 200)
        #expect(finance.todaySpent == 200)
        #expect(finance.todayLimit == 212)
        #expect(self.finance([]).safeDaily == nil)
    }

    @Test func savingsRateNeedsIncome() {
        #expect(finance([Expense(title: "Oběd", amount: 200, date: Self.date(11, 3))]).savingsRate(.month) == nil)
        let rate = finance([
            Expense(title: "Výplata", amount: 1_000, kind: .income, date: Self.date(11, 2)),
            Expense(title: "Oběd", amount: 250, date: Self.date(11, 3))
        ]).savingsRate(.month)
        #expect(rate == 0.75)
    }

    @Test func monthsStartWithFirstEntry() {
        let months = finance([Expense(title: "Oběd", amount: 200, date: Self.date(10, 3))]).months(6)
        #expect(months.map(\.expenses) == [200, 0])
    }

    @Test func masksAmounts() {
        let text = "Výdaje: \(SkrblaTheme.formatCurrency(12_345.5)). Počet: 3."
        #expect(DashboardWidgetView.maskingAmounts(in: text) == "Výdaje: ••••. Počet: 3.")
    }
}

@MainActor
final class DashboardStoreTests {
    // Testy běží souběžně, každý proto potřebuje vlastní úložiště.
    private let suite = "DashboardStoreTests.\(UUID())"
    private lazy var defaults = UserDefaults(suiteName: suite)!

    deinit { UserDefaults.standard.removePersistentDomain(forName: suite) }

    private func store(_ user: String) -> DashboardStore { DashboardStore(user: user, defaults: defaults) }

    @Test func newUserHasOriginalDashboard() {
        #expect(store("a@b.cz").items == DashboardItem.original)
        #expect(defaults.data(forKey: "Skrbla.dashboard.a@b.cz") == nil)
    }

    @Test func keepsLayoutPerUser() {
        var widget = DashboardWidget(kind: .expenses, size: .small)
        widget.span = .year
        widget.categories = [.food, .health]
        widget.showsPercentChange = false
        let first = store("a@b.cz")
        first.add(widget)
        #expect(first.items.last == .widget(widget))
        first.move(widget.id.uuidString, to: 1)

        #expect(store("A@b.cz").items == [.block(.transactions), .widget(widget), .block(.features), .block(.month)])
        #expect(store("jiny@b.cz").items == DashboardItem.original)
    }

    @Test func originalCardsCannotBeRemoved() {
        let store = store("a@b.cz")
        store.remove(DashboardBlock.month.rawValue)
        #expect(store.items == DashboardItem.original)
    }

    @Test func renameMovesLayout() {
        let widget = DashboardWidget(kind: .budget)
        store("a@b.cz").add(widget)
        DashboardStore.rename(from: "a@b.cz", to: "c@d.cz", defaults: defaults)
        #expect(store("c@d.cz").items.last == .widget(widget))
        #expect(store("a@b.cz").items == DashboardItem.original)
    }

    @Test func unknownWidgetDoesNotBreakTheRest() {
        let id = UUID()
        let json = """
        {"order":["month","\(UUID())","\(id)"],
         "widgets":[{"id":"\(UUID())","kind":"budoucnost"},{"id":"\(id)","kind":"balance","size":"obří"}]}
        """
        defaults.set(Data(json.utf8), forKey: "Skrbla.dashboard.a@b.cz")
        let items = store("a@b.cz").items
        #expect(items.map(\.id) == ["month", id.uuidString, "transactions", "features"])
        #expect(items[1].widget?.size == .medium)
    }
}

struct DashboardLayoutTests {
    private typealias Slot = DashboardLayout.Slot
    private let half = Slot(isHalf: true, height: 100)
    private let full = Slot(isHalf: false, height: 300)

    @Test func smallCardsShareRow() {
        let frames = DashboardLayout.frames([half, half, full, half], width: 400)
        #expect(frames[0] == CGRect(x: 16, y: 0, width: 176, height: 100))
        #expect(frames[1] == CGRect(x: 208, y: 0, width: 176, height: 100))
        #expect(frames[2] == CGRect(x: 0, y: 116, width: 400, height: 300))
        #expect(frames[3] == CGRect(x: 16, y: 432, width: 176, height: 100))
    }

    @Test func originalCardsKeepSpacing() {
        let frames = DashboardLayout.frames([full, full, full], width: 400)
        #expect(frames.map(\.minY) == [0, 316, 632])
    }

    @Test func targetDoesNotDependOnCurrentOrder() {
        let origin = CGPoint(x: 16, y: 220)
        let before = DashboardLayout.nearestIndex(of: 0, at: origin, slots: [half, full], width: 400)
        let after = DashboardLayout.nearestIndex(of: 1, at: origin, slots: [full, half], width: 400)
        #expect(before == 1)
        #expect(after == 1)
    }
}
