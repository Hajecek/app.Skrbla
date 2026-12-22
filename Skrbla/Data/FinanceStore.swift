//
//  FinanceStore.swift
//  Skrbla
//
//  Lokální úložiště výdajů a předplatných (UserDefaults), pro každý účet zvlášť.
//  Později se napojí na databázi.
//

import Foundation
import Combine

@MainActor
final class FinanceStore: ObservableObject {
    static let shared = FinanceStore()

    private struct Records {
        var expenses: [Expense] = []
        var subscriptions: [SubscriptionItem] = []
        var monthlyBudget = 0.0

        /// Přidá, co ještě chybí. Vlastní rozpočet má přednost.
        mutating func merge(_ other: Records) {
            expenses += other.expenses.filter { new in !expenses.contains { $0.id == new.id } }
            subscriptions += other.subscriptions.filter { new in !subscriptions.contains { $0.id == new.id } }
            if monthlyBudget == 0 { monthlyBudget = other.monthlyBudget }
        }
    }

    private static let expensesKey = "Skrbla.expenses"
    private static let subscriptionsKey = "Skrbla.subscriptions"
    private static let budgetKey = "Skrbla.monthlyBudget"
    private static let keys = [expensesKey, subscriptionsKey, budgetKey]
    private let dataVersionKey = "Skrbla.dataVersion"
    /// Zvýš při změně, která má jednorázově vymazat lokální data.
    private let currentDataVersion = 1

    private let defaults: UserDefaults
    /// Čí data jsou otevřená (`LocalUser.owner`). Bez vlastníka je úložiště prázdné a nic neukládá.
    private(set) var owner: String?
    private var isLoading = false

    @Published var expenses: [Expense] = [] {
        didSet { save(expenses, Self.expensesKey) }
    }

    @Published var subscriptions: [SubscriptionItem] = [] {
        didSet { save(subscriptions, Self.subscriptionsKey) }
    }

    @Published var monthlyBudget: Double = 0 {
        didSet { save(monthlyBudget, Self.budgetKey) }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if defaults.integer(forKey: dataVersionKey) < currentDataVersion {
            remove(nil)
            defaults.set(currentDataVersion, forKey: dataVersionKey)
        }
    }

    // MARK: - Vlastník

    /// Otevře data jednoho účtu, `nil` po odhlášení všechna zavře.
    func open(_ owner: String?) {
        guard owner != self.owner else { return }
        self.owner = owner
        show(owner.map(read) ?? Records())
        // Starší verze měla jedna data pro všechny. Dostane je jen první účet, který se otevře.
        if owner != nil { takeOver(nil) }
    }

    /// Otevřený účet převezme data jiného vlastníka a tomu nic nezbude.
    func takeOver(_ old: String?) {
        guard let owner, owner != old else { return }
        let found = read(old)
        if !found.expenses.isEmpty || !found.subscriptions.isEmpty || found.monthlyBudget != 0 {
            var records = Records(expenses: expenses, subscriptions: subscriptions, monthlyBudget: monthlyBudget)
            records.merge(found)
            expenses = records.expenses
            subscriptions = records.subscriptions
            monthlyBudget = records.monthlyBudget
        }
        remove(old)
    }

    private func show(_ records: Records) {
        isLoading = true
        defer { isLoading = false }
        expenses = records.expenses
        subscriptions = records.subscriptions
        monthlyBudget = records.monthlyBudget
    }

    // MARK: - Computed

    var thisMonthExpenses: [Expense] {
        let cal = Calendar.current
        return expenses.filter { cal.isDate($0.date, equalTo: Date(), toGranularity: .month) }
    }

    var thisMonthSpent: Double {
        Self.monthSpent(expenses, at: Date())
    }

    /// Útrata v měsíci, do kterého spadá `date`.
    static func monthSpent(_ expenses: [Expense], at date: Date) -> Double {
        let cal = Calendar.current
        return expenses
            .filter { $0.kind == .expense && cal.isDate($0.date, equalTo: date, toGranularity: .month) }
            .reduce(0) { $0 + $1.amount }
    }

    var thisMonthIncome: Double {
        thisMonthExpenses
            .filter { $0.kind == .income }
            .reduce(0) { $0 + $1.amount }
    }

    var activeSubscriptions: [SubscriptionItem] {
        subscriptions.filter(\.isActive).sorted { $0.nextBillingDate < $1.nextBillingDate }
    }

    var monthlySubscriptionsCost: Double {
        activeSubscriptions.reduce(0) { $0 + $1.monthlyCost }
    }

    var budgetProgress: Double {
        guard monthlyBudget > 0 else { return 0 }
        return min(thisMonthSpent / monthlyBudget, 1)
    }

    var remainingBudget: Double {
        max(monthlyBudget - thisMonthSpent, 0)
    }

    /// Poslední transakce pro Domů, bez těch, které uživatel z Domů skryl.
    var recentExpenses: [Expense] {
        Array(expenses.filter { !$0.isHiddenFromHome }.sorted { $0.date > $1.date }.prefix(8))
    }

    // MARK: - Mutations

    func addExpense(_ expense: Expense) {
        expenses.insert(expense, at: 0)
    }

    func updateExpense(_ expense: Expense) {
        guard let index = expenses.firstIndex(where: { $0.id == expense.id }) else { return }
        expenses[index] = expense
    }

    func deleteExpense(id: UUID) {
        expenses.removeAll { $0.id == id }
    }

    /// Vrátí smazanou transakci na její původní místo.
    func restoreExpense(_ expense: Expense, at index: Int) {
        guard !expenses.contains(where: { $0.id == expense.id }) else { return }
        expenses.insert(expense, at: min(index, expenses.count))
    }

    func setHiddenFromHome(_ isHidden: Bool, id: UUID) {
        guard let index = expenses.firstIndex(where: { $0.id == id }) else { return }
        expenses[index].isHiddenFromHome = isHidden
    }

    func addSubscription(_ item: SubscriptionItem) {
        subscriptions.insert(item, at: 0)
    }

    func updateSubscription(_ item: SubscriptionItem) {
        guard let index = subscriptions.firstIndex(where: { $0.id == item.id }) else { return }
        subscriptions[index] = item
    }

    func deleteSubscription(id: UUID) {
        subscriptions.removeAll { $0.id == id }
    }

    func clearAllData() {
        expenses = []
        subscriptions = []
        monthlyBudget = 0
    }

    // MARK: - Persistence

    private static func key(_ name: String, _ owner: String?) -> String {
        owner.map { "\(name).\($0)" } ?? name
    }

    private func read(_ owner: String?) -> Records {
        func value<T: Decodable>(_ name: String, _ type: T.Type) -> T? {
            defaults.data(forKey: Self.key(name, owner)).flatMap { try? JSONDecoder().decode(type, from: $0) }
        }
        return Records(
            expenses: value(Self.expensesKey, [Expense].self) ?? [],
            subscriptions: value(Self.subscriptionsKey, [SubscriptionItem].self) ?? [],
            monthlyBudget: defaults.double(forKey: Self.key(Self.budgetKey, owner))
        )
    }

    private func remove(_ owner: String?) {
        Self.keys.forEach { defaults.removeObject(forKey: Self.key($0, owner)) }
    }

    private func save(_ value: some Encodable, _ name: String) {
        guard !isLoading, let owner else { return }
        if let number = value as? Double {
            defaults.set(number, forKey: Self.key(name, owner))
        } else if let data = try? JSONEncoder().encode(value) {
            defaults.set(data, forKey: Self.key(name, owner))
        }
    }
}
