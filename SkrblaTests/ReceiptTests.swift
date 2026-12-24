//
//  ReceiptTests.swift
//  SkrblaTests
//

import Foundation
import Testing
@testable import Skrbla

@MainActor
struct ReceiptTests {
    private let answer = """
    {"merchant":"Albert","date":"2026-12-20","total":44.3,"category":"Jídlo","is_legible":true,"items":[
      {"raw":"MLEKO","name":"Mléko","quantity":2,"unit_price":24.9,"total":49.8,"category":"Jídlo"},
      {"raw":"SLEVA","name":"Sleva","quantity":1,"unit_price":null,"total":-5.5,"category":"Novinka"}
    ]}
    """

    private func read() throws -> ReceiptRead { try ServerSession.decode(ReceiptRead.self, Data(answer.utf8)) }

    @Test func decodesServerAnswer() throws {
        let receipt = try read()
        #expect(receipt.merchant == "Albert" && receipt.isLegible && receipt.expenseCategory == .food)
        #expect(receipt.items.first == ExpenseItem(raw: "MLEKO", name: "Mléko", quantity: 2, unitPrice: 24.9, total: 49.8, category: .food))
        #expect(receipt.items.last?.category == .other)
        #expect(ReceiptAmount.sum(receipt.items) == receipt.total)
    }

    @Test func usesReceiptDayAndCurrentTimeForToday() throws {
        var receipt = try read()
        let now = Date()
        #expect(FinanceDay.string(receipt.purchaseDate(now: now)) == "2026-12-20")
        receipt.date = FinanceDay.string(now)
        #expect(receipt.purchaseDate(now: now) == now)
        receipt.date = nil
        #expect(receipt.purchaseDate(now: now) == now)
    }

    @Test(arguments: [("49,80", 49.8), ("-10", -10), ("−10,5", -10.5), (" 1 234,50 ", 1234.5), ("0.1", 0.1)])
    func parsesAmount(_ text: String, _ value: Double) {
        #expect(ReceiptAmount.parse(text) == value)
    }

    @Test(arguments: ["", "abc", "1,2,3", "nan", "inf", "99999999"])
    func refusesNonsenseAmount(_ text: String) {
        #expect(ReceiptAmount.parse(text) == nil)
    }

    @Test(arguments: [49.8, -10, -0.1, 1234.5, 0])
    func amountTextSurvivesEditing(_ value: Double) {
        #expect(ReceiptAmount.parse(ReceiptAmount.text(value)) == value)
    }

    @Test func editingItemKeepsWhatDidNotChange() throws {
        let milk = try read().items[0]
        var draft = ReceiptDraft(milk)
        #expect(draft.item == milk)
        draft.name = " Mléko plnotučné "
        #expect(draft.item?.name == "Mléko plnotučné" && draft.item?.unitPrice == 24.9 && draft.item?.raw == "MLEKO")
        draft.amount = "60"
        #expect(draft.item?.total == 60 && draft.item?.unitPrice == nil && draft.item?.quantity == 2)
        draft.name = " "
        #expect(draft.item == nil && !draft.isBlank)
        #expect(ReceiptDraft(category: .food).isBlank)
    }

    @Test func describesQuantity() {
        #expect(ExpenseItem(name: "Chléb", total: 46.9).quantityText == nil)
        #expect(ExpenseItem(name: "Mléko", quantity: 2, unitPrice: 25, total: 50).quantityText == "2 × 25\u{00A0}Kč")
        #expect(ExpenseItem(name: "Banány", quantity: 0.842, total: 27.7).quantityText == "0,842\u{00A0}kg")
        #expect([1, 3, 5, 22].map(ExpenseItem.countText) == ["1 položka", "3 položky", "5 položek", "22 položek"])
    }
}
