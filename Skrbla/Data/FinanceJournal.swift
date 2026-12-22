//
//  FinanceJournal.swift
//  Skrbla
//
//  Co z financí v telefonu ještě neví server, a převod záznamů mezi telefonem a API.
//

import Foundation

/// Neodeslané změny jednoho účtu. Přežijí restart i odhlášení.
struct FinanceJournal: Codable, Equatable {
    /// Čas změny podle ID záznamu. Smazaný záznam se pozná tak, že v telefonu chybí.
    /// 0 = neznámý čas z prvního nahrání, takový záznam nic na serveru nepřepíše.
    var expenses: [UUID: Double] = [:]
    var subscriptions: [UUID: Double] = [:]
    var budget: Double?
    /// Záznamy, které server měl při poslední synchronizaci.
    var known: Set<UUID> = []
    /// Záznamy, které server nepřijal. Zůstávají v telefonu, dokud je někdo neupraví.
    var refused: Set<UUID> = []
    /// Otisk posledního stavu ze serveru.
    var version: String?
    var syncedAt: Date?

    var count: Int { expenses.count + subscriptions.count + (budget == nil ? 0 : 1) }

    /// Nejvýš `limit` změn pro jeden požadavek.
    func batch(_ limit: Int) -> FinanceJournal {
        var batch = FinanceJournal()
        batch.expenses = Dictionary(uniqueKeysWithValues: expenses.prefix(limit).map { ($0.key, $0.value) })
        batch.subscriptions = Dictionary(
            uniqueKeysWithValues: subscriptions.prefix(limit - batch.expenses.count).map { ($0.key, $0.value) }
        )
        if batch.count < limit { batch.budget = budget }
        return batch
    }

    /// Odeslané změny jsou vyřízené, pokud se záznam během odesílání nezměnil znovu.
    mutating func confirm(_ sent: FinanceJournal) {
        for (id, time) in sent.expenses where expenses[id] == time { expenses[id] = nil }
        for (id, time) in sent.subscriptions where subscriptions[id] == time { subscriptions[id] = nil }
        if budget == sent.budget { budget = nil }
    }
}

/// Odpověď `POST sync`.
struct FinanceSyncResponse: Decodable {
    struct Rejected: Decodable {
        var id: String
        /// `taken` = ID už patří jinému účtu, jinak neplatný záznam.
        var reason: String
    }

    var rejected: [Rejected]
    var version: String?
    /// Chybí, když se od `version` nic nezměnilo.
    var snapshot: FinanceSnapshot?
}

struct FinanceSnapshot: Decodable {
    var expenses: [ServerExpense]
    var subscriptions: [ServerSubscription]
    var budget: Double
}

struct ServerExpense: Decodable {
    var id: UUID
    var title: String
    var amount: Double
    var note: String
    var category: String
    var kind: String
    var at: Date
    var excluded: Bool
    var hidden: Bool
    var split: String?

    /// `local` je tentýž záznam v telefonu. Server drží čas na sekundy, přesnější z telefonu zůstane.
    func expense(local: Expense?) -> Expense {
        Expense(
            id: id, title: title, amount: amount, note: note,
            category: ExpenseCategory(rawValue: category) ?? .other,
            kind: kind == "income" ? .income : .expense,
            date: local.flatMap { abs($0.date.timeIntervalSince(at)) < 1 ? $0.date : nil } ?? at,
            isExcludedFromAnalytics: excluded, isHiddenFromHome: hidden,
            split: split.flatMap { try? JSONDecoder().decode(ExpenseSplit.self, from: Data($0.utf8)) }
        )
    }
}

struct ServerSubscription: Decodable {
    var id: UUID
    var title: String
    var amount: Double
    var note: String
    var category: String
    var cycle: String
    /// Den ve tvaru `2026-12-24`.
    var date: String
    var active: Bool

    func item(local: SubscriptionItem?) -> SubscriptionItem? {
        guard let cycle = BillingCycle(serverValue: cycle), let day = FinanceDay.date(date) else { return nil }
        return SubscriptionItem(
            id: id, name: title, amount: amount, cycle: cycle,
            category: ExpenseCategory(rawValue: category) ?? .other,
            nextBillingDate: local.flatMap { FinanceDay.string($0.nextBillingDate) == date ? $0.nextBillingDate : nil } ?? day,
            isActive: active, note: note
        )
    }
}

/// Den v kalendáři telefonu, bez času.
enum FinanceDay {
    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar
    }

    static func string(_ date: Date) -> String {
        let day = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", day.year ?? 0, day.month ?? 0, day.day ?? 0)
    }

    /// Poledne, ať den nepřeskočí se změnou časového pásma.
    static func date(_ string: String) -> Date? {
        let parts = string.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12))
    }
}

extension BillingCycle {
    var serverValue: String {
        switch self {
        case .weekly: return "weekly"
        case .monthly: return "monthly"
        case .quarterly: return "quarterly"
        case .yearly: return "yearly"
        }
    }

    init?(serverValue: String) {
        guard let cycle = Self.allCases.first(where: { $0.serverValue == serverValue }) else { return nil }
        self = cycle
    }
}

extension Expense {
    var serverFields: [String: Any] {
        var fields: [String: Any] = [
            "title": title, "amount": amount, "note": note, "category": category.rawValue,
            "kind": kind == .income ? "income" : "expense",
            "date": FinanceDay.string(date), "at": date.formatted(.iso8601),
            "excluded": isExcludedFromAnalytics, "hidden": isHiddenFromHome
        ]
        if let split, let data = try? JSONEncoder().encode(split) {
            fields["split"] = String(decoding: data, as: UTF8.self)
        }
        return fields
    }
}

extension SubscriptionItem {
    var serverFields: [String: Any] {
        [
            "title": name, "amount": amount, "note": note, "category": category.rawValue,
            "cycle": cycle.serverValue, "date": FinanceDay.string(nextBillingDate), "active": isActive
        ]
    }
}
