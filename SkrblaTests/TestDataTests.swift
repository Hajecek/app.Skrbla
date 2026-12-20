//
//  TestDataTests.swift
//  SkrblaTests
//

#if DEBUG
import Foundation
import Testing
@testable import Skrbla

struct TestDataTests {
    private let now = Calendar(identifier: .gregorian)
        .date(from: DateComponents(year: 2026, month: 12, day: 19, hour: 15))!

    @Test func coversWholeApp() {
        let data = TestData.generate(now: now)
        let expenses = data.expenses

        #expect((400...1_000).contains(expenses.count))
        #expect(Set(expenses.map(\.category)) == Set(ExpenseCategory.allCases))
        #expect(Set(expenses.map(\.kind)) == Set(ExpenseKind.allCases))
        #expect(Set(data.subscriptions.map(\.cycle)) == Set(BillingCycle.allCases))
        #expect(Set(data.subscriptions.map(\.isActive)) == [true, false])
        #expect(expenses.contains { $0.isExcludedFromAnalytics })
        #expect(expenses.contains { $0.date > now })
        #expect(expenses.allSatisfy { $0.amount > 0 })
    }

    @Test func everyMonthHasEntries() {
        let calendar = AnalyticsPeriod.calendar
        let expenses = TestData.generate(now: now).expenses
        for offset in 0..<TestData.months {
            let month = calendar.date(byAdding: .month, value: -offset, to: now)!
            #expect(expenses.contains { calendar.isDate($0.date, equalTo: month, toGranularity: .month) })
        }
    }

    @Test func idsAreUniqueAndRecognizable() {
        let data = TestData.generate(now: now)
        let ids = data.expenses.map(\.id) + data.subscriptions.map(\.id)
        #expect(Set(ids).count == ids.count)
        #expect(ids.allSatisfy(TestData.isTest))
        #expect(!TestData.isTest(UUID(uuidString: "12345678-0000-4000-8000-000000000000")!))
    }
}
#endif
