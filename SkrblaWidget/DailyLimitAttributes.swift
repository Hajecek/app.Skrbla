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

        var limit: Double
        var spent: Double
        /// Dnešní útrata po kategoriích.
        var slices: [Slice]
        var lastTitle: String
        var lastAmount: Double
        var lastCategory: ExpenseCategory
        /// Místo korun jsou vidět jen procenta.
        var hidesAmounts: Bool
        /// Došel celý měsíční rozpočet.
        var isBroke = false
        /// Snímek pohybu maskota, 0 je klid.
        var pose = 0

        /// Krátká scénka po výdaji. Systém sám nic nepřehrává, každou pózu musí poslat aplikace.
        static let reaction = [1, 3, 1, 0]

        var remaining: Double { limit - spent }
        var isOver: Bool { spent > limit }

        /// Vyčerpaná část limitu, 1 = přesně na limitu. Může být i víc.
        var share: Double {
            limit > 0 ? spent / limit : (spent > 0 ? 1 : 0)
        }

        func amount(of category: ExpenseCategory) -> Double {
            slices.first { $0.category == category }?.amount ?? 0
        }

        /// Prošlá aktivita patří včerejšku, maskot u ní spí.
        func mood(isStale: Bool) -> MascotMood {
            isStale ? .asleep : .awake(spent: spent, limit: limit, isBroke: isBroke)
        }

        func posed(_ pose: Int) -> ContentState {
            var state = self
            state.pose = pose
            return state
        }

        /// Začátek dne: z téhle podoby se první výdaj rozjede animací.
        var emptied: ContentState {
            var state = self
            state.spent = 0
            state.slices = []
            state.isBroke = false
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
    static let budget = URL(string: "skrbla://budget")!
}
