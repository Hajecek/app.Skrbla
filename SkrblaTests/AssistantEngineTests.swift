//
//  AssistantEngineTests.swift
//  SkrblaTests
//

import Foundation
import Testing
@testable import Skrbla

struct AssistantEngineTests {
    private static func date(_ month: Int, _ day: Int) -> Date {
        Calendar(identifier: .gregorian).date(from: DateComponents(year: 2026, month: month, day: day, hour: 12))!
    }

    private let engine = AssistantEngine(
        expenses: [
            Expense(title: "Oběd", amount: 200, category: .food, date: date(12, 5)),
            Expense(title: "Nájem", amount: 700, category: .housing, date: date(12, 2)),
            Expense(title: "Tajné", amount: 5000, category: .other, date: date(12, 3), isExcludedFromAnalytics: true),
            Expense(title: "Výplata", amount: 30000, kind: .income, date: date(12, 10)),
            Expense(title: "Večeře", amount: 400, category: .food, date: date(11, 10)),
            Expense(title: "Boty", amount: 999, category: .shopping, date: date(11, 28))
        ],
        subscriptions: [
            SubscriptionItem(name: "Hudba", amount: 169, nextBillingDate: date(12, 24)),
            SubscriptionItem(name: "Web", amount: 1200, cycle: .yearly, nextBillingDate: date(12, 22)),
            SubscriptionItem(name: "Staré", amount: 99, nextBillingDate: date(12, 20), isActive: false)
        ],
        monthlyBudget: 7200,
        now: date(12, 19)
    )

    private func answer(_ question: String) -> String {
        engine.answer(to: question).replacingOccurrences(of: "\u{00A0}", with: " ")
    }

    @Test func topCategorySkipsExcluded() {
        let text = answer("Za co utrácím nejvíc peněz?")
        #expect(text.contains("1. Bydlení: 700 Kč (78 %)"))
        #expect(!text.contains("Ostatní"))
    }

    @Test func topCategoriesCarryBreakdown() throws {
        let breakdown = try #require(engine.reply(to: "Za co utrácím nejvíc peněz?").breakdown)
        #expect(breakdown.total == 900)
        #expect(breakdown.slices.map(\.category) == [.housing, .food])
        #expect(breakdown.slices[1].entries.map(\.title) == ["Oběd"])
        #expect(breakdown.category(at: 0.1) == .housing)
        #expect(breakdown.category(at: 0.9) == .food)
        #expect(breakdown.category(at: 1) == .food)
        #expect(engine.reply(to: "Kde se dá ušetřit?").breakdown == nil)
    }

    @Test func categoryAndPeriod() {
        #expect(answer("Kolik jsem utratil za jídlo minulý měsíc?").hasPrefix("Jídlo minulý měsíc: 400 Kč"))
    }

    @Test func comparesSamePartOfMonth() {
        #expect(answer("Jak si stojím oproti minulému měsíci?").contains("400 Kč. To je o 500 Kč více."))
    }

    @Test func budgetCountsExcludedLikeHome() {
        #expect(answer("Kolik můžu do konce měsíce ještě utratit?").contains("zbývá 1 300 Kč z 7 200 Kč"))
    }

    @Test func subscriptions() {
        #expect(answer("Kolik mě měsíčně stojí předplatná?").contains("269 Kč"))
        #expect(answer("Kdy mi odejde nejbližší platba za předplatné?").contains("Web"))
    }

    @Test func everySuggestionIsUnderstood() {
        for suggestion in AssistantGreeting.all.flatMap(\.suggestions) {
            #expect(engine.answer(to: suggestion.text) != AssistantEngine.fallback)
        }
        #expect(answer("Jaké bude počasí?") == AssistantEngine.fallback)
    }

    @Test func everyHelpTopicHasAnswer() {
        for topic in AssistantTopic.all {
            #expect(engine.answer(to: topic.question) != AssistantEngine.fallback, "\(topic.title)")
        }
    }
}
