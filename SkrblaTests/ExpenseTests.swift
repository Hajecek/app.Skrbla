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
}
