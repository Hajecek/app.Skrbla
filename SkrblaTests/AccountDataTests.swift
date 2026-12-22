//
//  AccountDataTests.swift
//  SkrblaTests
//
//  Data v telefonu patří vždy jen jednomu účtu.
//

import Foundation
import Testing
@testable import Skrbla

@MainActor
final class AccountDataTests {
    private let suite = "AccountDataTests.\(UUID())"
    private let defaults: UserDefaults

    init() { defaults = UserDefaults(suiteName: suite)! }
    deinit { UserDefaults.standard.removePersistentDomain(forName: suite) }

    private func expense(_ title: String) -> Expense {
        Expense(title: title, amount: 100, category: .food, date: Date())
    }

    @Test func accountsDoNotSeeEachOther() {
        let store = FinanceStore(defaults: defaults)
        store.open("jana")
        store.addExpense(expense("Jana"))
        store.monthlyBudget = 5_000

        store.open(nil)
        #expect(store.expenses.isEmpty && store.monthlyBudget == 0)

        store.open("petr")
        #expect(store.expenses.isEmpty && store.monthlyBudget == 0)
        store.addExpense(expense("Petr"))
        store.clearAllData()

        // I po novém spuštění aplikace.
        let restarted = FinanceStore(defaults: defaults)
        restarted.open("jana")
        #expect(restarted.expenses.map(\.title) == ["Jana"])
        #expect(restarted.monthlyBudget == 5_000)
    }

    @Test func nothingIsSavedWithoutAccount() {
        let store = FinanceStore(defaults: defaults)
        store.addExpense(expense("Nikdo"))
        store.open("jana")
        #expect(store.expenses.isEmpty)
    }

    @Test func oldSharedDataGoToFirstAccountOnly() throws {
        defaults.set(1, forKey: "Skrbla.dataVersion")
        defaults.set(try JSONEncoder().encode([expense("Staré")]), forKey: "Skrbla.expenses")
        defaults.set(900.0, forKey: "Skrbla.monthlyBudget")

        let store = FinanceStore(defaults: defaults)
        store.open("jana")
        #expect(store.expenses.map(\.title) == ["Staré"])
        #expect(store.monthlyBudget == 900)
        store.open("petr")
        #expect(store.expenses.isEmpty && store.monthlyBudget == 0)
        store.open("jana")
        #expect(store.expenses.map(\.title) == ["Staré"])
    }

    @Test func guestDataMoveToNewAccount() {
        let store = FinanceStore(defaults: defaults)
        store.open("jana")
        store.addExpense(expense("Dřív"))
        store.open("guest")
        store.addExpense(expense("Host"))
        store.open("jana")
        store.takeOver("guest")
        #expect(Set(store.expenses.map(\.title)) == ["Dřív", "Host"])
        store.open("guest")
        #expect(store.expenses.isEmpty)
    }
}
