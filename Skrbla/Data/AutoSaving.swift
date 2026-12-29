//
//  AutoSaving.swift
//  Skrbla
//
//  Automatické spoření nastavené na webu: každý nový výdaj se zaokrouhlí a rozdíl jde do kapsičky.
//  O každém výdaji rozhoduje server, nastavení se mohlo na webu mezitím změnit (`FinanceSync.deposit`).
//  Stejný výpočet tady (`App\Plan\Autosave`) platí, jen dokud server neodpoví nebo není připojení.
//

import Foundation

struct AutoSaving: Codable, Equatable {
    struct Pocket: Codable, Equatable {
        var id: String
        var name: String
        /// Název ikony z webu.
        var icon: String
        var saved: Double
        var target: Double
    }

    /// Na kolik korun se výdaj zaokrouhluje.
    var step: Int
    /// Peníze, které ještě nemají v žádné kapsičce svůj účel.
    var free: Double
    /// Účty vedené ručně: výdaj ubere z volných peněz hned. S bankou až s její další zprávou.
    var spends: Bool
    var pocket: Pocket

    /// Započítá nový záznam a vrátí, co se z něj odložilo. `nil` = nic.
    mutating func add(_ expense: Expense) -> PocketDeposit? {
        let amount = Self.cents(expense.amount)
        if spends { free = Self.crowns(Self.cents(free) + (expense.kind == .income ? amount : -amount)) }
        guard expense.kind == .expense, amount > 0, !expense.isExcludedFromAnalytics, step > 0 else { return nil }

        let over = amount % (step * 100)
        let room = Self.cents(pocket.target) - Self.cents(pocket.saved)
        let rest = min(over == 0 ? 0 : step * 100 - over, room)
        guard rest > 0, rest <= Self.cents(free) else { return nil }

        let before = pocket
        pocket.saved = Self.crowns(Self.cents(pocket.saved) + rest)
        free = Self.crowns(Self.cents(free) - rest)
        return PocketDeposit(expenseID: expense.id, amount: Self.crowns(rest), from: before, to: pocket)
    }

    /// V haléřích, v desetinných číslech by zbytek po dělení nevyšel přesně.
    private static func cents(_ amount: Double) -> Int { Int((amount * 100).rounded()) }
    private static func crowns(_ cents: Int) -> Double { Double(cents) / 100 }
}

/// Drobné, které se odložily z jednoho výdaje.
struct PocketDeposit: Equatable {
    let expenseID: UUID
    let amount: Double
    /// Kapsička před odložením a po něm.
    let from: AutoSaving.Pocket
    let to: AutoSaving.Pocket
}

/// Co z poslaného výdaje opravdu odložil server.
struct ServerDeposit: Decodable {
    var expense: UUID
    var amount: Double
    /// Kapsička po odložení.
    var pocket: AutoSaving.Pocket

    var deposit: PocketDeposit {
        var before = pocket
        before.saved = ((pocket.saved - amount) * 100).rounded() / 100
        return PocketDeposit(expenseID: expense, amount: amount, from: before, to: pocket)
    }
}
