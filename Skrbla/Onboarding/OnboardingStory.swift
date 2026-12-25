//
//  OnboardingStory.swift
//  Skrbla
//
//  Příběh úvodu: výplata uletí, jedna pizza projde celou aplikací a za uprchlé peníze se nakonec
//  najde viník. Čísla, ukázková data a výpočty, nic se tu nekreslí a nic se nikam neukládá.
//

import Foundation

enum OnboardingStory {
    static let friend = "Eva"
    static let shop = "Pizzerie U Lakomce"

    struct Line: Equatable {
        let name: String
        let price: Int
    }

    /// Řádky účtenky dají dohromady přesně to, co se zapisuje o scénu dřív.
    static let receipt = [
        Line(name: "Pizza šunková", price: 189),
        Line(name: "Pizza čtyři sýry", price: 219),
        Line(name: "Domácí limonáda", price: 72)
    ]
    static let price = 480
    /// Co zbyde, když Eva zaplatí svou půlku.
    static let share = price / 2

    static func money(_ amount: Int) -> String { SkrblaTheme.formatCurrency(Double(amount)) }

    /// Řádek, který v ukázce spadne do historie.
    static func expense(now: Date = Date()) -> Expense {
        Expense(title: "Pizza", amount: Double(price), category: .food, date: now)
    }

    // MARK: - Uprchlíci z výplaty

    /// Jedna bankovka, která uletí. Ta samá útrata pak stojí v řadě podezřelých a počítá z ní i Skrbla AI.
    struct Runaway: Equatable {
        /// Co stojí na cedulce.
        let tag: String
        let title: String
        let price: Int
        let category: ExpenseCategory
    }

    static let runaways = [
        Runaway(tag: "14× kafe s sebou", title: "Kafe s sebou", price: 1_330, category: .food),
        Runaway(tag: "appka zdarma", title: "Appka zdarma", price: 99, category: .subscriptions),
        Runaway(tag: "tenisky ve slevě", title: "Tenisky", price: 790, category: .shopping),
        Runaway(tag: "taxi, pršelo", title: "Taxi", price: 420, category: .transport),
        Runaway(tag: "jen pro žárovku", title: "Žárovka a spol.", price: 490, category: .shopping),
        Runaway(tag: "popcorn v kině", title: "Popcorn", price: 230, category: .entertainment),
        Runaway(tag: "posilovna, 0 návštěv", title: "Posilovna", price: 590, category: .subscriptions),
        Runaway(tag: "kebab o půlnoci", title: "Kebab", price: 180, category: .food)
    ]

    /// Celý měsíc: co uletělo z výplaty a k tomu půlka pizzy.
    static func month(now: Date = Date()) -> [Expense] {
        runaways.map { Expense(title: $0.title, amount: Double($0.price), category: $0.category, date: now) }
            + [Expense(title: "Pizza", amount: Double(share), category: .food, date: now)]
    }

    // MARK: - Podezřelí

    struct Suspect: Identifiable, Equatable {
        let category: ExpenseCategory
        let amount: Int
        var id: ExpenseCategory { category }
    }

    /// Kategorie, jak stojí v řadě zleva doprava.
    static let suspects = [ExpenseCategory.transport, .shopping, .food, .subscriptions, .entertainment].map { category in
        Suspect(category: category, amount: Int(month().filter { $0.category == category }.reduce(0) { $0 + $1.amount }))
    }
    /// Kdo utratil nejvíc.
    static let culprit = suspects.max { $0.amount < $1.amount }?.category ?? .food
    /// Kolik procent všech výdajů má viník na svědomí.
    static var guilt: Int {
        let all = suspects.reduce(0) { $0 + $1.amount }, worst = suspects.map(\.amount).max() ?? 0
        return Int((Double(worst) / Double(max(1, all)) * 100).rounded())
    }

    // MARK: - Skrbla AI

    static let questions = ["Kolik mě stálo jídlo?", "Kolik můžu ještě utratit?", "Kde se dá ušetřit?"]

    /// Skutečná odpověď Skrbla AI nad měsícem z příběhu, ať ukázka neslibuje víc, než umí.
    static func answer(to question: String, now: Date = Date()) -> String {
        let subscriptions = runaways.filter { $0.category == .subscriptions }
            .map { SubscriptionItem(name: $0.title, amount: Double($0.price), nextBillingDate: now) }
        return AssistantEngine(
            expenses: month(now: now), subscriptions: subscriptions, monthlyBudget: Double(Budget.usual), now: now
        ).answer(to: question)
    }

    // MARK: - Rozpočet

    enum Budget {
        static let range = 1_000...100_000
        static let usual = 20_000

        /// Uložený rozpočet v celých korunách, `nil` = žádný není. Nastavení vezme jakkoli dlouhé číslo.
        static func whole(_ amount: Double) -> Int? { amount >= 1 ? Int(min(amount, 1_000_000_000)) : nil }

        /// Jak pohodlně se s měsíčním rozpočtem žije: 0 na suchém rohlíku, 1 bez starostí. To je zhruba 100 a 1 500 Kč na den.
        /// Počítá se v násobcích: mezi 5 a 10 tisíci je stejný rozdíl jako mezi 10 a 20.
        static func comfort(_ budget: Int) -> Double {
            let low = 3_000.0, high = 45_000.0
            return min(1, log(max(low, Double(budget)) / low) / log(high / low))
        }

        /// Kolik mincí je ve sloupečku pod maskotem.
        static func coins(_ budget: Int) -> Int { 2 + Int((comfort(budget) * 11).rounded()) }
    }
}
