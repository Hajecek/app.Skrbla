//
//  ExpenseTests.swift
//  SkrblaTests
//

import Foundation
import Testing
@testable import Skrbla

struct ExpenseTests {
    /// Transakce uložené před přidáním skrytí z Domů se musí načíst dál.
    @Test func decodesWithoutHiddenFromHome() throws {
        let json = """
        {"id":"12345678-0000-4000-8000-000000000000","title":"Lidl","amount":335,"date":0}
        """
        let expense = try JSONDecoder().decode(Expense.self, from: Data(json.utf8))
        #expect(!expense.isHiddenFromHome)
        #expect(expense.title == "Lidl")
    }

    @Test func keepsHiddenFromHome() throws {
        let expense = Expense(title: "Kino", amount: 490, isHiddenFromHome: true)
        let decoded = try JSONDecoder().decode(Expense.self, from: JSONEncoder().encode(expense))
        #expect(decoded.isHiddenFromHome)
        #expect(decoded == expense)
    }

    @Test func emptyTitleFallsBackToCategory() {
        #expect(ExpenseCategory.food.title(from: "  \n") == "Jídlo")
        #expect(ExpenseCategory.food.title(from: " Oběd ") == "Oběd")
    }

    /// Po návratu z detailů musí na klávesnici zůstat stejná částka.
    @Test func amountReturnsToKeypad() throws {
        let whole = ManualAddView.input(for: 1249, separator: ",")
        #expect(whole.text == "1249")
        #expect(whole.cursor == nil)

        let fraction = ManualAddView.input(for: try #require(Decimal(string: "249.5")), separator: ",")
        #expect(fraction.text == "249,50")
        #expect(fraction.cursor == 2)

        let small = ManualAddView.input(for: try #require(Decimal(string: "0.05")), separator: ",")
        #expect(small.text == "0,05")
    }

    @Test func suggestsTitlesFromHistory() {
        func expense(_ title: String, _ category: ExpenseCategory, _ kind: ExpenseKind = .expense, day: Double) -> Expense {
            Expense(title: title, amount: 1, category: category, kind: kind, date: Date(timeIntervalSince1970: day * 86_400))
        }
        let history = [
            expense("Lidl", .food, day: 1), expense("lidl", .food, day: 2), expense("Kavárna", .food, day: 3),
            expense("Benzín", .transport, day: 4), expense("Jídlo", .food, day: 5), expense("Výplata", .other, .income, day: 6)
        ]
        func titles(_ category: ExpenseCategory, _ query: String = "", _ kind: ExpenseKind = .expense) -> [String] {
            ExpenseTitleSuggestion.suggestions(from: history, kind: kind, category: category, query: query).map(\.title)
        }
        #expect(titles(.food) == ["lidl", "Kavárna"])
        #expect(titles(.other) == ["lidl", "Benzín", "Kavárna"])
        #expect(titles(.food, "kava") == ["Kavárna"])
        #expect(titles(.food, "Kavárna").isEmpty)
        #expect(titles(.other, "", .income) == ["Výplata"])
    }

    @Test func dayStripKeepsTimeAndContainsSelection() throws {
        let calendar = ExpenseDays.calendar
        let now = Date()
        let old = try #require(calendar.date(byAdding: .year, value: -2, to: now))
        for date in [now, old] {
            #expect(ExpenseDays.strip(around: date, now: now).contains(calendar.startOfDay(for: date)))
        }
        let noon = try #require(calendar.date(bySettingHour: 12, minute: 40, second: 0, of: now))
        let moved = ExpenseDays.move(noon, to: calendar.startOfDay(for: old))
        #expect(calendar.isDate(moved, inSameDayAs: old))
        #expect(calendar.component(.hour, from: moved) == 12)
        #expect(calendar.component(.minute, from: moved) == 40)
    }

    @Test func carouselOffersEveryCategoryOnce() {
        let order = ExpenseCategoryCarousel.order
        #expect(order.count == ExpenseCategory.allCases.count)
        #expect(Set(order) == Set(ExpenseCategory.allCases))
    }
}
