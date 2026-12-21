//
//  DailyLimitAttributes.swift
//  SkrblaWidget
//
//  Data živé aktivity s denním limitem. Soubor patří do aplikace i do widget extension,
//  ActivityKit potřebuje stejný typ v obou procesech.
//

import ActivityKit
import Foundation

struct DailyLimitAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        struct Slice: Codable, Hashable {
            var category: ExpenseCategory
            var amount: Double
        }

        /// Den je v grafu rozdělený po dvou hodinách.
        static let bucketCount = 12

        var limit: Double
        var spent: Double
        /// Dnešní útrata po kategoriích.
        var slices: [Slice]
        var buckets: [Double]
        var lastTitle: String
        var lastAmount: Double
        var lastCategory: ExpenseCategory
        /// Místo korun jsou vidět jen procenta.
        var hidesAmounts: Bool

        var remaining: Double { limit - spent }
        var isOver: Bool { spent > limit }

        /// Vyčerpaná část limitu, 1 = přesně na limitu. Může být i víc.
        var share: Double {
            limit > 0 ? spent / limit : (spent > 0 ? 1 : 0)
        }

        func amount(of category: ExpenseCategory) -> Double {
            slices.first { $0.category == category }?.amount ?? 0
        }

        /// Začátek dne: z téhle podoby se první výdaj rozjede animací.
        var emptied: ContentState {
            var state = self
            state.spent = 0
            state.slices = []
            state.buckets = Array(repeating: 0, count: Self.bucketCount)
            return state
        }
    }

    /// Začátek dne, ke kterému limit patří.
    var day: Date
    var startedAt: Date
}

enum SkrblaLink {
    static let home = URL(string: "skrbla://home")!
    static let add = URL(string: "skrbla://add")!
}
