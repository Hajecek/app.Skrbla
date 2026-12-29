//
//  WebPlanTests.swift
//  SkrblaTests
//
//  Denní limit podle plánu z webu: stejné číslo jako na webu, i když se telefon zrovna nesynchronizoval.
//

import Foundation
import Testing
@testable import Skrbla

@MainActor
struct WebPlanTests {
    private static func date(_ month: Int, _ day: Int, _ hour: Int = 12) -> Date {
        AnalyticsPeriod.calendar.date(from: DateComponents(year: 2025, month: month, day: day, hour: hour))!
    }

    /// Dnes je 15. listopadu, výplata 25. listopadu: 10 dní.
    private let now = date(11, 15)

    private func plan(_ changes: (inout WebPlan) -> Void = { _ in }) -> WebPlan {
        var plan = WebPlan(
            until: "2025-11-25", isDue: false, confirms: true, open: 4_000, capLeft: 6_000, capUntil: "2025-11-25",
            from: "2025-10-25", spent: 3_000, typical: 500, spends: true, skip: [],
            categories: ["Jídlo", "Doprava", "Nákupy", "Zábava", "Zdraví", "Ostatní"], counted: 0
        )
        changes(&plan)
        return plan
    }

    private func finance(_ plan: WebPlan, _ expenses: [Expense] = [], budget: Double = 0, now: Date? = nil) -> DashboardFinance {
        DashboardFinance(
            expenses: expenses, activeSubscriptions: [], monthlyBudget: budget, monthSpent: 0, webPlan: plan, now: now ?? self.now
        )
    }

    private func lunch(_ amount: Double, _ date: Date? = nil) -> Expense {
        Expense(title: "Oběd", amount: amount, category: .food, date: date ?? now)
    }

    @Test func planBeatsBudgetFromApp() {
        let finance = finance(plan(), budget: 60_000)
        #expect(finance.safeDaily == 400 && finance.todayLimit == 400)
        #expect(finance.remainingBudget == 4_000 && finance.budgetSpent == 3_000 && finance.budget == 7_000)
        #expect(finance.daysLeft == 10 && finance.deadline == "do 25. listopadu")
    }

    @Test func smallerOfMoneyAndPeriodBudgetWins() {
        #expect(finance(plan { $0.capLeft = 2_500 }).safeDaily == 250)
        #expect(finance(plan { $0.capLeft = 2_500 }).remainingBudget == 2_500)
        // Plán z původního průvodce rozpočet období nemá.
        #expect(finance(plan { ($0.capLeft, $0.capUntil) = (nil, nil) }).safeDaily == 400)
        // 3 354,48 Kč na 9 dní je na webu 372,72 Kč na den.
        #expect(finance(plan { $0.open = 3_354.48; $0.until = "2025-11-24" }).safeDaily == 372)
        #expect(finance(plan { $0.open = 3_354.48; $0.until = "2025-11-24" }).remainingBudget == 3_354)
    }

    @Test func newExpenseLowersLimitBeforeServerAnswers() {
        let finance = finance(plan(), [lunch(500)])
        #expect(finance.safeDaily == 350 && finance.remainingBudget == 3_500 && finance.budgetSpent == 3_500)
        // Dnešní limit je to, co na dnešek vycházelo před obědem.
        #expect(finance.todayLimit == 400 && finance.todaySpent == 500)
    }

    @Test func expenseKnownToServerIsNotSubtractedTwice() {
        // Server má oběd už odečtený.
        let finance = finance(plan { $0.open = 3_500; $0.capLeft = 5_500; $0.counted = 500 }, [lunch(500)])
        #expect(finance.safeDaily == 350 && finance.budgetSpent == 3_000)
        #expect(finance.todayLimit == 400)
    }

    @Test func withBankOnlyPeriodBudgetDropsAtOnce() {
        let bank = plan { $0.spends = false }
        #expect(finance(bank, [lunch(500)]).safeDaily == 400)
        #expect(finance(bank, [lunch(4_000)]).safeDaily == 200)
        #expect(finance(bank, [lunch(4_000)]).todayLimit == 400)
    }

    @Test func paidBillsAreNotDailySpending() {
        let rent = Expense(title: "Nájem", amount: 15_000, category: .housing, date: now)
        let loan = Expense(title: "Splátka", amount: 5_000, category: .other, date: now)
        let hidden = Expense(title: "Převod", amount: 900, category: .food, date: now, isExcludedFromAnalytics: true)
        let finance = finance(plan { $0.skip = [loan.id] }, [rent, loan, hidden, lunch(100)])
        #expect(finance.todaySpent == 100 && finance.todayLimit == 400)
        #expect(finance.safeDaily == 390)
    }

    @Test func nextDayKeepsWhatWasSaved() {
        // Druhý den bez připojení: 4 000 Kč na 9 dní.
        #expect(finance(plan(), now: Self.date(11, 16)).safeDaily == 444)
    }

    @Test func paydayNeedsConfirmation() {
        for waiting in [finance(plan { $0.isDue = true; $0.open = nil }), finance(plan(), now: Self.date(11, 25))] {
            #expect(waiting.awaitsPayday)
            #expect(waiting.safeDaily == nil && waiting.todayLimit == nil && waiting.budget == nil)
        }
        #expect(!finance(plan()).awaitsPayday)
    }

    @Test func periodWithoutIncomeContinuesByItself() {
        let finance = finance(plan { $0.confirms = false }, [lunch(200, Self.date(11, 25))], now: Self.date(11, 25))
        #expect(!finance.awaitsPayday)
        #expect(finance.todayLimit == 500 && finance.safeDaily == 300 && finance.remainingBudget == 300 && finance.budget == 500)
    }

    @Test func missingMoneyIsNegative() {
        let finance = finance(plan { $0.open = -700 })
        #expect(finance.safeDaily == 0 && finance.todayLimit == 0 && finance.remainingBudget == -700)
        #expect(finance.budget == 3_000)
    }

    @Test func widgetKnowsNextDaysAndPayday() {
        let summary = WidgetSummary(expenses: [lunch(500)], monthlyBudget: 0, webPlan: plan(), now: now)
        let today = summary.day(at: now)
        #expect(today?.spent == 500 && today?.limit == 400 && today?.isOver == true)
        #expect(summary.monthlyBudget == 7_000 && today?.monthSpent == 3_500)
        // 3 500 Kč na 9 dní.
        #expect(summary.day(at: Self.date(11, 16))?.limit == 388)
        // Sobotní oběd čtvrteční limit nezmění: 4 000 Kč na 12 dní, před prvním výdajem ale není co hodnotit.
        #expect(summary.week(at: now)[3] == nil)
        let payday = summary.day(at: Self.date(11, 25))
        #expect(payday?.limit == nil && payday?.awaitsPayday == true)
        #expect(MascotMood.noBudget.line(at: now, awaitsPayday: true) != MascotMood.noBudget.line(at: now))
    }

    @Test func widgetStartsMonthWithNewPeriodBudget() {
        // Rozpočet po kalendářních měsících: v prosinci už listopadový strop neplatí.
        let monthly = plan { $0.until = "2025-12-10"; $0.capLeft = 800; $0.capUntil = "2025-12-01"; $0.open = 20_000 }
        let summary = WidgetSummary(expenses: [], monthlyBudget: 0, webPlan: monthly, now: now)
        #expect(summary.day(at: now)?.limit == 50)
        #expect(summary.day(at: Self.date(12, 1))?.limit == 500)
    }

    @Test func liveActivitySkipsPaidBill() {
        let rent = Expense(title: "Nájem", amount: 15_000, category: .housing, date: now)
        #expect(DailyLimitAttributes.ContentState(finance: finance(plan(), [rent]), hidesAmounts: false) == nil)
        let state = DailyLimitAttributes.ContentState(finance: finance(plan(), [rent, lunch(100)]), hidesAmounts: false)
        #expect(state?.spent == 100 && state?.limit == 400 && state?.isBroke == false)
    }

    @Test func webPageHasWholeAddress() {
        // Relativní adresu by `openURL` tiše zahodil.
        let url = ServerConfig.page("user/onboarding?znovu=1")
        #expect(url?.baseURL == nil && url?.relativeString.hasSuffix("/user/onboarding?znovu=1") == true)
        #expect(url?.relativeString.hasPrefix("http") == true)
    }

    @Test func assistantAnswersByPlan() {
        func answer(_ plan: WebPlan) -> String {
            AssistantEngine(expenses: [], subscriptions: [], monthlyBudget: 60_000, webPlan: plan, now: now)
                .answer(to: "Kolik můžu ještě utratit?").replacingOccurrences(of: "\u{00A0}", with: " ")
        }
        #expect(answer(plan()).hasPrefix("Do 25. listopadu můžeš utratit 4 000 Kč, na den to vychází na 400 Kč."))
        #expect(answer(plan { $0.open = -700 }) == "Do 25. listopadu chybí 700 Kč na platby a spoření.")
        #expect(answer(plan { $0.isDue = true; $0.open = nil }).hasPrefix("Přišla výplata?"))
    }
}
