//
//  DashboardWidget.swift
//  Skrbla
//
//  Co může na domovské obrazovce být a v jakém pořadí. Rozložení se ukládá
//  v telefonu zvlášť pro každého uživatele.
//

import Combine
import Foundation

/// Původní karty domovské obrazovky. Odebrat nejdou, jen přesunout.
enum DashboardBlock: String, CaseIterable {
    case transactions
    case features
    case month

    var title: String {
        switch self {
        case .transactions: return "Transakce"
        case .features: return "Tipy"
        case .month: return "Tento měsíc"
        }
    }
}

enum DashboardWidgetSize: String, Codable, CaseIterable, Identifiable {
    case small
    case medium
    case large

    var id: String { rawValue }

    var title: String {
        switch self {
        case .small: return "Malý"
        case .medium: return "Střední"
        case .large: return "Velký"
        }
    }
}

/// Nabídka obsahuje jen widgety, pro které aplikace opravdu má data.
enum DashboardWidgetKind: String, Codable, CaseIterable, Identifiable {
    case balance
    case income
    case expenses
    case cashflow
    case trend
    case savingsRate
    case safeDaily
    case today
    case categories
    case largest
    case budget
    case forecast
    case upcoming
    case subscriptions
    case recent
    case assistant
    case savingsRadar
    case quickActions

    var id: String { rawValue }

    var title: String {
        switch self {
        case .balance: return "Celkový zůstatek"
        case .income: return "Příjmy"
        case .expenses: return "Výdaje"
        case .cashflow: return "Cash Flow"
        case .trend: return "Vývoj hospodaření"
        case .savingsRate: return "Míra úspor"
        case .safeDaily: return "Bezpečná denní útrata"
        case .today: return "Dnešní útrata"
        case .categories: return "Výdajové kategorie"
        case .largest: return "Největší výdaje"
        case .budget: return "Rozpočet"
        case .forecast: return "Predikce zůstatku"
        case .upcoming: return "Blížící se platby"
        case .subscriptions: return "Předplatná"
        case .recent: return "Poslední transakce"
        case .assistant: return "Skrbla AI"
        case .savingsRadar: return "Savings Radar"
        case .quickActions: return "Rychlé akce"
        }
    }

    var detail: String {
        switch self {
        case .balance: return "Příjmy minus výdaje ze všech záznamů a jejich vývoj."
        case .income: return "Kolik přišlo a jak si stojíš proti minulému období."
        case .expenses: return "Kolik odešlo a jak si stojíš proti minulému období."
        case .cashflow: return "Rozdíl příjmů a výdajů: přebytek, nebo schodek."
        case .trend: return "Příjmy a výdaje vedle sebe po měsících."
        case .savingsRate: return "Jaká část příjmů zůstala neutracená."
        case .safeDaily: return "Kolik můžeš denně utratit, aby rozpočet vydržel."
        case .today: return "Dnešní výdaje proti dennímu limitu."
        case .categories: return "Kam peníze odcházejí a co se změnilo."
        case .largest: return "Nejdražší položky za zvolené období."
        case .budget: return "Kolik z měsíčního rozpočtu je vyčerpáno."
        case .forecast: return "Odhad na konec měsíce podle posledních měsíců."
        case .upcoming: return "Nejbližší platby z tvých předplatných."
        case .subscriptions: return "Kolik stojí předplatná měsíčně a ročně."
        case .recent: return "Poslední pohyby na jednom místě."
        case .assistant: return "Krátké postřehy o tvých financích."
        case .savingsRadar: return "Kde by se dalo ušetřit."
        case .quickActions: return "Zkratky k přidání záznamu a analýzám."
        }
    }

    var sizes: [DashboardWidgetSize] {
        switch self {
        case .balance, .income, .expenses, .categories, .forecast, .upcoming: return [.small, .medium, .large]
        case .cashflow, .savingsRate, .safeDaily, .today, .budget, .subscriptions, .quickActions: return [.small, .medium]
        case .trend, .largest, .recent, .assistant: return [.medium, .large]
        case .savingsRadar: return [.medium]
        }
    }

    /// Prázdné, když widget období nemá.
    var spans: [AnalyticsSpan] {
        switch self {
        case .balance, .income, .expenses, .cashflow, .savingsRate, .categories, .largest: return AnalyticsSpan.allCases
        case .trend: return [.halfYear, .year]
        default: return []
        }
    }

    var hasCategories: Bool {
        switch self {
        case .expenses, .categories, .largest: return true
        default: return false
        }
    }

    var hasChart: Bool {
        switch self {
        case .balance, .income, .expenses, .cashflow, .savingsRate, .today, .categories, .budget, .forecast: return true
        default: return false
        }
    }

    var hasChange: Bool {
        switch self {
        case .balance, .income, .expenses, .cashflow, .categories: return true
        default: return false
        }
    }
}

struct DashboardWidget: Identifiable, Codable, Equatable {
    var id = UUID()
    let kind: DashboardWidgetKind
    var size: DashboardWidgetSize
    var span: AnalyticsSpan
    /// Prázdné = všechny kategorie.
    var categories: Set<ExpenseCategory> = []
    var showsChart = true
    var showsAmountChange = true
    var showsPercentChange = true

    init(kind: DashboardWidgetKind, size: DashboardWidgetSize? = nil) {
        self.kind = kind
        self.size = size ?? (kind.sizes.contains(.medium) ? .medium : kind.sizes[0])
        span = kind.spans.contains(.month) ? .month : kind.spans.first ?? .month
    }

    private enum CodingKeys: String, CodingKey {
        case id, kind, size, span, categories, showsChart, showsAmountChange, showsPercentChange
    }

    /// Chybějící nebo neznámé nastavení nahradí výchozí, aby se kvůli němu neztratil celý widget.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(kind: try container.decode(DashboardWidgetKind.self, forKey: .kind))
        id = try container.decode(UUID.self, forKey: .id)
        if let saved = try? container.decode(DashboardWidgetSize.self, forKey: .size), kind.sizes.contains(saved) {
            size = saved
        }
        if let raw = try? container.decode(String.self, forKey: .span),
           let saved = AnalyticsSpan(rawValue: raw), kind.spans.contains(saved) {
            span = saved
        }
        let names = (try? container.decode([String].self, forKey: .categories)) ?? []
        categories = Set(names.compactMap(ExpenseCategory.init))
        showsChart = (try? container.decode(Bool.self, forKey: .showsChart)) ?? true
        showsAmountChange = (try? container.decode(Bool.self, forKey: .showsAmountChange)) ?? true
        showsPercentChange = (try? container.decode(Bool.self, forKey: .showsPercentChange)) ?? true
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(kind, forKey: .kind)
        try container.encode(size, forKey: .size)
        try container.encode(span.rawValue, forKey: .span)
        try container.encode(categories.map(\.rawValue).sorted(), forKey: .categories)
        try container.encode(showsChart, forKey: .showsChart)
        try container.encode(showsAmountChange, forKey: .showsAmountChange)
        try container.encode(showsPercentChange, forKey: .showsPercentChange)
    }
}

enum DashboardItem: Identifiable, Equatable {
    case block(DashboardBlock)
    case widget(DashboardWidget)

    var id: String {
        switch self {
        case .block(let block): return block.rawValue
        case .widget(let widget): return widget.id.uuidString
        }
    }

    var title: String {
        switch self {
        case .block(let block): return block.title
        case .widget(let widget): return widget.kind.title
        }
    }

    var widget: DashboardWidget? {
        if case .widget(let widget) = self { return widget }
        return nil
    }

    var isHalf: Bool { widget?.size == .small }

    static let original = DashboardBlock.allCases.map(DashboardItem.block)
}

/// Uložená podoba: pořadí všech částí a zvlášť nastavení widgetů.
private struct SavedDashboard: Codable {
    let order: [String]
    let widgets: [DashboardWidget]

    private struct Tolerant: Decodable {
        let widget: DashboardWidget?
        init(from decoder: Decoder) throws { widget = try? DashboardWidget(from: decoder) }
    }

    init(items: [DashboardItem]) {
        order = items.map(\.id)
        widgets = items.compactMap(\.widget)
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        order = try container.decode([String].self, forKey: .order)
        widgets = try container.decode([Tolerant].self, forKey: .widgets).compactMap(\.widget)
    }

    var items: [DashboardItem] {
        let widgets = Dictionary(widgets.map { ($0.id.uuidString, $0) }) { first, _ in first }
        let known = order.compactMap { id -> DashboardItem? in
            DashboardBlock(rawValue: id).map(DashboardItem.block) ?? widgets[id].map(DashboardItem.widget)
        }
        // Původní karta se nesmí ztratit, ani kdyby v uložených datech chyběla.
        return known + DashboardItem.original.filter { !known.contains($0) }
    }
}

@MainActor
final class DashboardStore: ObservableObject {
    @Published private(set) var items: [DashboardItem] {
        didSet { if items != oldValue { save() } }
    }

    private let key: String
    private let defaults: UserDefaults

    /// `user` je `LocalUser.owner`: `LocalUser.id` je po každém přihlášení jiné.
    init(user: String, defaults: UserDefaults = .standard) {
        key = Self.key(user)
        self.defaults = defaults
        let saved = defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(SavedDashboard.self, from: $0) }
        items = saved?.items ?? DashboardItem.original
    }

    private static func key(_ user: String) -> String { "Skrbla.dashboard.\(user.lowercased())" }

    func add(_ widget: DashboardWidget) {
        items.append(.widget(widget))
    }

    func remove(_ id: DashboardItem.ID) {
        items.removeAll { $0.id == id && $0.widget != nil }
    }

    func update(_ widget: DashboardWidget) {
        guard let index = items.firstIndex(where: { $0.id == widget.id.uuidString }) else { return }
        items[index] = .widget(widget)
    }

    func move(_ id: DashboardItem.ID, to index: Int) {
        guard let from = items.firstIndex(where: { $0.id == id }), items.indices.contains(index), from != index else { return }
        var moved = items
        moved.insert(moved.remove(at: from), at: index)
        items = moved
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(SavedDashboard(items: items)) else { return }
        defaults.set(data, forKey: key)
    }

    /// Předá rozložení jinému vlastníkovi. Kdo už svoje má, tomu zůstane.
    static func rename(from old: String, to new: String, defaults: UserDefaults = .standard) {
        guard key(old) != key(new), let data = defaults.data(forKey: key(old)) else { return }
        if defaults.data(forKey: key(new)) == nil { defaults.set(data, forKey: key(new)) }
        defaults.removeObject(forKey: key(old))
    }
}
