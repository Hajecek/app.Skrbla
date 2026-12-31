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
    /// Výdaje, jejichž položky z účtenky server zatím neumí uložit. Doposlou se, až to půjde.
    /// `nil` = fronta ze starší verze, která položky neznala.
    var itemsWaiting: Set<UUID>? = []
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
    /// Co se odložilo z poslaných výdajů. Chybí jen u starší verze serveru.
    var deposits: [ServerDeposit]?
    var version: String?
    /// Otisk účtu, podle kterého se pozná další změna. Chybí u starší verze serveru.
    var stamp: String?
    /// Chybí, když se od `version` nic nezměnilo.
    var snapshot: FinanceSnapshot?
}

/// Odpověď `GET sync`.
struct FinanceStamp: Decodable {
    var stamp: String
}

struct FinanceSnapshot: Decodable {
    var expenses: [ServerExpense]
    var subscriptions: [ServerSubscription]
    var budget: Double
    /// Chybí, když je automatické spoření vypnuté nebo není kam odkládat.
    var saving: AutoSaving?
    /// Chybí, když na webu žádný plán není.
    var plan: WebPlan?
}

struct ServerExpense: Decodable {
    var id: UUID
    var title: String
    var amount: Double
    var note: String
    /// U příjmu chybí, web je dělí jinak.
    var category: String?
    var kind: String
    var at: Date
    var excluded: Bool
    /// Chybí, když je server neumí uložit.
    var items: [ExpenseItem]?

    /// `local` je tentýž záznam v telefonu. Server drží čas na sekundy, přesnější z telefonu zůstane.
    /// Skrytí z Domů, split a kategorii příjmu server nezná, platí ty z telefonu.
    func expense(local: Expense?) -> Expense {
        Expense(
            id: id, title: title, amount: amount, note: note,
            category: category.map { ExpenseCategory(rawValue: $0) ?? .other } ?? local?.category ?? .other,
            kind: kind == "income" ? .income : .expense,
            date: local.flatMap { abs($0.date.timeIntervalSince(at)) < 1 ? $0.date : nil } ?? at,
            isExcludedFromAnalytics: excluded, isHiddenFromHome: local?.isHiddenFromHome ?? false,
            split: local?.split, items: items ?? local?.items
        )
    }
}

struct ServerSubscription: Decodable {
    var id: UUID
    var title: String
    var amount: Double
    var category: String
    var cycle: String
    /// Den ve tvaru `2026-12-24`.
    var date: String
    var active: Bool

    /// Poznámku server nezná, platí ta z telefonu.
    func item(local: SubscriptionItem?) -> SubscriptionItem? {
        guard let cycle = BillingCycle(serverValue: cycle), let day = FinanceDay.date(date) else { return nil }
        return SubscriptionItem(
            id: id, name: title, amount: amount, cycle: cycle,
            category: ExpenseCategory(rawValue: category) ?? .other,
            nextBillingDate: local.flatMap { FinanceDay.string($0.nextBillingDate) == date ? $0.nextBillingDate : nil } ?? day,
            isActive: active, note: local?.note ?? ""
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
        case .halfYearly: return "halfyearly"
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
            "excluded": isExcludedFromAnalytics
        ]
        // Neznámé položky se neposílají, prázdný seznam by je na serveru smazal.
        if let items { fields["items"] = kind == .income ? [] : items.map(\.serverFields) }
        return fields
    }
}

extension ExpenseItem {
    var serverFields: [String: Any] {
        var fields: [String: Any] = ["raw": raw, "name": name, "quantity": quantity, "total": total, "category": category.rawValue]
        if let unitPrice { fields["unit_price"] = unitPrice }
        return fields
    }
}

extension SubscriptionItem {
    var serverFields: [String: Any] {
        [
            "title": name, "amount": amount, "category": category.rawValue,
            "cycle": cycle.serverValue, "date": FinanceDay.string(nextBillingDate), "active": isActive
        ]
    }
}
