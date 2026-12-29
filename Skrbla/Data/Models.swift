//
//  Models.swift
//  Skrbla
//
//  Lokální datové modely (zatím bez SQL / API).
//

import Foundation

enum ExpenseCategory: String, Codable, CaseIterable, Identifiable {
    case food = "Jídlo"
    case transport = "Doprava"
    case housing = "Bydlení"
    case shopping = "Nákupy"
    case entertainment = "Zábava"
    case health = "Zdraví"
    case subscriptions = "Předplatné"
    case other = "Ostatní"

    var id: String { rawValue }

    /// Název transakce z formuláře; prázdný nahradí název kategorie.
    func title(from input: String) -> String {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? rawValue : trimmed
    }

    var systemImage: String {
        switch self {
        case .food: return "fork.knife"
        case .transport: return "car.fill"
        case .housing: return "house.fill"
        case .shopping: return "bag.fill"
        case .entertainment: return "ticket.fill"
        case .health: return "heart.fill"
        case .subscriptions: return "calendar"
        case .other: return "ellipsis.circle.fill"
        }
    }
}

enum ExpenseKind: String, Codable, CaseIterable, Identifiable {
    case expense = "Výdaj"
    case income = "Příjem"

    var id: String { rawValue }

    var signedPrefix: String {
        switch self {
        case .expense: return "− "
        case .income: return "+ "
        }
    }

    var newEntryTitle: String {
        switch self {
        case .expense: return "Nový výdaj"
        case .income: return "Nový příjem"
        }
    }

    var systemImage: String {
        switch self {
        case .expense: return "arrow.up.right"
        case .income: return "arrow.down.left"
        }
    }
}

/// Jeden řádek účtenky.
struct ExpenseItem: Codable, Equatable {
    /// Text přesně z účtenky, u ručně přidané položky prázdný.
    var raw: String
    var name: String
    /// Kusy nebo kilogramy.
    var quantity: Double
    var unitPrice: Double?
    /// Cena celého řádku, sleva je záporná.
    var total: Double
    var category: ExpenseCategory

    init(raw: String = "", name: String, quantity: Double = 1, unitPrice: Double? = nil, total: Double, category: ExpenseCategory = .other) {
        self.raw = raw
        self.name = name
        self.quantity = quantity
        self.unitPrice = unitPrice
        self.total = total
        self.category = category
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        raw = try container.decodeIfPresent(String.self, forKey: .raw) ?? ""
        name = try container.decode(String.self, forKey: .name)
        quantity = try container.decodeIfPresent(Double.self, forKey: .quantity) ?? 1
        unitPrice = try container.decodeIfPresent(Double.self, forKey: .unitPrice)
        total = try container.decode(Double.self, forKey: .total)
        // Neznámá kategorie z novějšího serveru nesmí shodit celou synchronizaci.
        category = try container.decodeIfPresent(String.self, forKey: .category).flatMap(ExpenseCategory.init) ?? .other
    }
}

struct Expense: Identifiable, Codable, Equatable {
    var id: UUID
    var title: String
    var amount: Double
    var note: String
    var category: ExpenseCategory
    var kind: ExpenseKind
    var date: Date
    var isExcludedFromAnalytics: Bool
    /// Nezobrazuje se v posledních transakcích na Domů. V Historii i v součtech zůstává.
    var isHiddenFromHome: Bool
    /// Rozdělení mezi víc lidí.
    var split: ExpenseSplit?
    /// Položky z účtenky. `nil` = telefon neví, jestli nějaké jsou, prázdné = nejsou.
    var items: [ExpenseItem]?

    init(
        id: UUID = UUID(),
        title: String,
        amount: Double,
        note: String = "",
        category: ExpenseCategory = .other,
        kind: ExpenseKind = .expense,
        date: Date = Date(),
        isExcludedFromAnalytics: Bool = false,
        isHiddenFromHome: Bool = false,
        split: ExpenseSplit? = nil,
        items: [ExpenseItem]? = nil
    ) {
        self.id = id
        self.title = title
        self.amount = amount
        self.note = note
        self.category = category
        self.kind = kind
        self.date = date
        self.isExcludedFromAnalytics = isExcludedFromAnalytics
        self.isHiddenFromHome = isHiddenFromHome
        self.split = split
        self.items = items
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        title = try container.decode(String.self, forKey: .title)
        amount = try container.decode(Double.self, forKey: .amount)
        note = try container.decodeIfPresent(String.self, forKey: .note) ?? ""
        category = try container.decodeIfPresent(ExpenseCategory.self, forKey: .category) ?? .other
        kind = try container.decodeIfPresent(ExpenseKind.self, forKey: .kind) ?? .expense
        date = try container.decode(Date.self, forKey: .date)
        isExcludedFromAnalytics = try container.decodeIfPresent(Bool.self, forKey: .isExcludedFromAnalytics) ?? false
        isHiddenFromHome = try container.decodeIfPresent(Bool.self, forKey: .isHiddenFromHome) ?? false
        // Nečitelné rozdělení nesmí shodit načtení všech transakcí.
        split = try? container.decodeIfPresent(ExpenseSplit.self, forKey: .split)
        items = try? container.decodeIfPresent([ExpenseItem].self, forKey: .items)
    }
}

enum BillingCycle: String, Codable, CaseIterable, Identifiable {
    case weekly = "Týdně"
    case monthly = "Měsíčně"
    case quarterly = "Čtvrtletně"
    case halfYearly = "Pololetně"
    case yearly = "Ročně"

    var id: String { rawValue }

    var monthlyFactor: Double {
        switch self {
        case .weekly: return 52.0 / 12.0
        case .monthly: return 1
        case .quarterly: return 1.0 / 3.0
        case .halfYearly: return 1.0 / 6.0
        case .yearly: return 1.0 / 12.0
        }
    }
}

struct SubscriptionItem: Identifiable, Codable, Equatable {
    var id: UUID
    var name: String
    var amount: Double
    var cycle: BillingCycle
    var category: ExpenseCategory
    var nextBillingDate: Date
    var isActive: Bool
    var note: String

    init(
        id: UUID = UUID(),
        name: String,
        amount: Double,
        cycle: BillingCycle = .monthly,
        category: ExpenseCategory = .subscriptions,
        nextBillingDate: Date = Date(),
        isActive: Bool = true,
        note: String = ""
    ) {
        self.id = id
        self.name = name
        self.amount = amount
        self.cycle = cycle
        self.category = category
        self.nextBillingDate = nextBillingDate
        self.isActive = isActive
        self.note = note
    }

    var monthlyCost: Double {
        amount * cycle.monthlyFactor
    }
}

struct LocalUser: Codable, Equatable {
    var id: UUID
    var name: String
    var email: String
    var createdAt: Date
    /// Komu patří data v telefonu: ID účtu na serveru, nebo `guest`. E-mail si uživatel může přepsat, tohle ne.
    var owner: String?

    static let guestOwner = "guest"
    /// Přihlášení ze starší verze, které nemá účet na serveru.
    static let localOwnerPrefix = "local-"

    /// Data hosta a starších přihlášení bez účtu zůstávají jen v telefonu.
    static func isServerOwner(_ owner: String?) -> Bool {
        guard let owner else { return false }
        return owner != guestOwner && !owner.hasPrefix(localOwnerPrefix)
    }

    init(id: UUID = UUID(), name: String, email: String, createdAt: Date = Date(), owner: String? = nil) {
        self.id = id
        self.name = name
        self.email = email
        self.createdAt = createdAt
        self.owner = owner
    }

    var displayName: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return trimmed }
        let emailName = email.split(separator: "@").first.map(String.init) ?? email
        return emailName.isEmpty ? "Uživatel" : emailName
    }

    var initials: String {
        let parts = displayName.split(separator: " ").prefix(2)
        let letters = parts.compactMap { $0.first.map(String.init) }
        return letters.joined().uppercased().isEmpty ? "S" : letters.joined().uppercased()
    }
}

/// Jiný uživatel Skrbly, jak ho posílá server.
struct ChatPerson: Codable, Identifiable, Hashable {
    var id: String
    var username: String
    var name: String
    var avatarUrl: String?
}
