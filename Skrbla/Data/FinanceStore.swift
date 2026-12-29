//
//  FinanceStore.swift
//  Skrbla
//
//  Lokální úložiště výdajů a předplatných (UserDefaults), pro každý účet zvlášť.
//  Na server je posílá `FinanceSync`.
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
    private static let journalKey = "Skrbla.sync"
    private static let savingKey = "Skrbla.saving"
    private static let planKey = "Skrbla.plan"
    private static let keys = [expensesKey, subscriptionsKey, budgetKey, journalKey, savingKey, planKey]
    private let dataVersionKey = "Skrbla.dataVersion"
    /// Zvýš při změně, která má jednorázově vymazat lokální data.
    private let currentDataVersion = 1

    private let defaults: UserDefaults
    /// Čí data jsou otevřená (`LocalUser.owner`). Bez vlastníka je úložiště prázdné a nic neukládá.
    private(set) var owner: String?
    private var isLoading = false
    /// Čas, se kterým se změny zapíšou do `journal`. Převzatá data ho mají 0, `nil` = teď.
    private var changeTime: Double?
    /// Právě se zapisuje stav ze serveru, tomu se nic neposílá zpátky.
    private var isApplying = false

    /// Neodeslané změny otevřeného účtu.
    @Published private(set) var journal = FinanceJournal()
    /// Přibyla změna k odeslání.
    let changes = PassthroughSubject<Void, Never>()
    /// Otevřel se účet nebo převzal cizí data.
    let openings = PassthroughSubject<Void, Never>()

    var pendingCount: Int { journal.count }

    @Published var expenses: [Expense] = [] {
        didSet {
            save(expenses, Self.expensesKey)
            track(\.expenses, oldValue, expenses)
        }
    }

    @Published var subscriptions: [SubscriptionItem] = [] {
        didSet {
            save(subscriptions, Self.subscriptionsKey)
            track(\.subscriptions, oldValue, subscriptions)
        }
    }

    @Published var monthlyBudget: Double = 0 {
        didSet {
            save(monthlyBudget, Self.budgetKey)
            guard monthlyBudget != oldValue else { return }
            track { $0.budget = $1 }
        }
    }

    /// Automatické spoření otevřeného účtu, `nil` = vypnuté. Nastavuje se na webu.
    @Published private(set) var saving: AutoSaving? {
        didSet { if saving != oldValue { saveFromWeb(saving, Self.savingKey) } }
    }

    /// Plán otevřeného účtu, `nil` = žádný není. Nastavuje se na webu a má přednost před `monthlyBudget`.
    @Published private(set) var plan: WebPlan? {
        didSet { if plan != oldValue { saveFromWeb(plan, Self.planKey) } }
    }

    /// Poslední přidaný výdaj a co se z něj odložilo. Vyzvedne si to obrazovka, která výdaj přidala.
    private(set) var addedID: UUID?
    private var deposit: PocketDeposit?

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
        openFromWeb()
        openJournal()
        // Starší verze měla jedna data pro všechny. Dostane je jen první účet, který se otevře.
        if owner != nil { takeOver(nil) }
        if owner != nil { openings.send() }
    }

    /// Otevřený účet převezme data jiného vlastníka a tomu nic nezbude.
    func takeOver(_ old: String?) {
        guard let owner, owner != old else { return }
        let found = read(old)
        if !found.expenses.isEmpty || !found.subscriptions.isEmpty || found.monthlyBudget != 0 {
            // Rozpočet, který už účet na serveru má, nesmí přepsat rozpočet hosta.
            changeTime = 0
            defer { changeTime = nil }
            var records = Records(expenses: expenses, subscriptions: subscriptions, monthlyBudget: monthlyBudget)
            records.merge(found)
            expenses = records.expenses
            subscriptions = records.subscriptions
            monthlyBudget = records.monthlyBudget
        }
        remove(old)
        if old != nil { openings.send() }
    }

    private func show(_ records: Records) {
        isLoading = true
        defer { isLoading = false }
        expenses = records.expenses
        subscriptions = records.subscriptions
        monthlyBudget = records.monthlyBudget
    }

    /// Co se nastavuje jen na webu.
    private func openFromWeb() {
        isLoading = true
        defer { isLoading = false }
        (addedID, deposit) = (nil, nil)
        saving = owner.flatMap { value(Self.savingKey, $0) }
        plan = owner.flatMap { value(Self.planKey, $0) }
    }

    // MARK: - Synchronizace

    private func openJournal() {
        journal = FinanceJournal()
        guard let owner, LocalUser.isServerOwner(owner) else { return }
        if let data = defaults.data(forKey: Self.key(Self.journalKey, owner)),
           let saved = try? JSONDecoder().decode(FinanceJournal.self, from: data) {
            journal = saved
            if journal.itemsWaiting == nil {
                // Starší verze položky ze serveru přeskočila, ať si o celý stav účtu řekne znovu.
                journal.itemsWaiting = []
                journal.version = nil
                saveJournal()
            }
            return
        }
        // Data z doby před synchronizací: nahraje se všechno, čas změny není známý.
        for expense in expenses where Self.isSynced(expense.id) { journal.expenses[expense.id] = 0 }
        for item in subscriptions where Self.isSynced(item.id) { journal.subscriptions[item.id] = 0 }
        if monthlyBudget > 0 { journal.budget = 0 }
        saveJournal()
    }

    private func saveJournal() {
        guard let owner, LocalUser.isServerOwner(owner), let data = try? JSONEncoder().encode(journal) else { return }
        defaults.set(data, forKey: Self.key(Self.journalKey, owner))
    }

    /// Vygenerovaná testovací data na server nepatří.
    private static func isSynced(_ id: UUID) -> Bool {
        #if DEBUG
        return !TestData.isTest(id)
        #else
        return true
        #endif
    }

    private func track(_ change: (inout FinanceJournal, Double) -> Void) {
        guard !isLoading, !isApplying, LocalUser.isServerOwner(owner) else { return }
        var updated = journal
        change(&updated, changeTime ?? Date().timeIntervalSince1970)
        guard updated != journal else { return }
        journal = updated
        saveJournal()
        changes.send()
    }

    /// Najde přidané, změněné i smazané záznamy, ať už je změnil kdokoli.
    private func track<T: Identifiable & Equatable>(
        _ path: WritableKeyPath<FinanceJournal, [UUID: Double]>, _ old: [T], _ new: [T]
    ) where T.ID == UUID {
        track { journal, time in
            let before = Dictionary(old.map { ($0.id, $0) }) { first, _ in first }
            var removed = Set(before.keys)
            for item in new {
                removed.remove(item.id)
                if before[item.id] != item, Self.isSynced(item.id) {
                    journal[keyPath: path][item.id] = time
                    journal.refused.remove(item.id)
                }
            }
            for id in removed where Self.isSynced(id) {
                journal[keyPath: path][id] = time
                journal.refused.remove(id)
            }
        }
    }

    /// Tělo požadavku `POST sync`. Účet v něm server porovná s přihlášeným.
    func syncBody(_ batch: FinanceJournal, more: Bool) -> [String: Any] {
        func records<T: Identifiable>(
            _ times: [UUID: Double], _ items: [T], _ fields: (T) -> [String: Any]
        ) -> [[String: Any]] where T.ID == UUID {
            let current = Dictionary(items.map { ($0.id, $0) }) { first, _ in first }
            return times.map { id, time in
                var record: [String: Any] = current[id].map(fields) ?? ["deleted": true]
                record["id"] = id.uuidString.lowercased()
                record["changed_at"] = Int(time)
                record["known"] = journal.known.contains(id)
                return record
            }
        }
        var body: [String: Any] = [
            "account": owner ?? "", "now": Date().timeIntervalSince1970, "more": more,
            "expenses": records(batch.expenses, expenses, \.serverFields),
            "subscriptions": records(batch.subscriptions, subscriptions, \.serverFields)
        ]
        if let time = batch.budget { body["budget"] = ["amount": monthlyBudget, "changed_at": Int(time)] }
        if let version = journal.version { body["version"] = version }
        return body
    }

    func apply(_ response: FinanceSyncResponse, sent: FinanceJournal) {
        isApplying = true
        defer { isApplying = false }
        var updated = journal
        updated.confirm(sent)
        for rejected in response.rejected {
            guard let id = UUID(uuidString: rejected.id) else { continue }
            if rejected.reason == "taken" {
                giveNewID(id, sent: sent, &updated)
            } else {
                updated.refused.insert(id)
            }
        }
        if let snapshot = response.snapshot {
            show(snapshot, &updated)
        }
        // O výdaji, který už server má, rozhodl on.
        if let addedID, sent.expenses[addedID] != nil, let deposits = response.deposits {
            deposit = deposits.first { $0.expense == addedID }?.deposit
        }
        if let version = response.version {
            updated.version = version
            updated.syncedAt = Date()
        }
        journal = updated
        saveJournal()
    }

    /// Stejné ID už má jiný účet, třeba po obnově telefonu ze zálohy.
    private func giveNewID(_ id: UUID, sent: FinanceJournal, _ journal: inout FinanceJournal) {
        let new = UUID()
        if let index = expenses.firstIndex(where: { $0.id == id }) {
            expenses[index].id = new
            journal.expenses[new] = journal.expenses[id] ?? sent.expenses[id]
        } else if let index = subscriptions.firstIndex(where: { $0.id == id }) {
            subscriptions[index].id = new
            journal.subscriptions[new] = journal.subscriptions[id] ?? sent.subscriptions[id]
        }
        journal.expenses[id] = nil
        journal.subscriptions[id] = nil
    }

    /// Převezme stav ze serveru. Neodeslané změny a odmítnuté záznamy nechá, jak jsou v telefonu.
    private func show(_ snapshot: FinanceSnapshot, _ journal: inout FinanceJournal) {
        func merged<T: Identifiable>(
            _ local: [T], _ server: [T], pending: [UUID: Double], refused: Set<UUID>
        ) -> (items: [T], added: Bool) where T.ID == UUID {
            var incoming = Dictionary(server.map { ($0.id, $0) }) { first, _ in first }
            let kept: [T] = local.compactMap { item in
                let new = incoming.removeValue(forKey: item.id)
                return pending[item.id] != nil || refused.contains(item.id) || !Self.isSynced(item.id) ? item : new
            }
            // Co chybí v telefonu a čeká na odeslání, je tu smazané.
            let added = server.filter { incoming[$0.id] != nil && pending[$0.id] == nil }
            return (kept + added, !added.isEmpty)
        }

        let localExpenses = Dictionary(expenses.map { ($0.id, $0) }) { first, _ in first }
        var waiting = (journal.itemsWaiting ?? []).intersection(snapshot.expenses.map(\.id))
        var resent: [UUID] = []
        let serverExpenses = snapshot.expenses.map { entry -> Expense in
            let local = localExpenses[entry.id]
            var expense = entry.expense(local: local)
            if entry.items == nil {
                if local?.items?.isEmpty == false { waiting.insert(entry.id) }
            } else if waiting.remove(entry.id) != nil, entry.items == [], let items = local?.items, !items.isEmpty {
                // Server už položky uložit umí, dostane je znovu.
                expense.items = items
                resent.append(entry.id)
            }
            return expense
        }
        var (newExpenses, hasNew) = merged(expenses, serverExpenses, pending: journal.expenses, refused: journal.refused)
        for id in resent where journal.expenses[id] == nil { journal.expenses[id] = Date().timeIntervalSince1970 }
        journal.itemsWaiting = waiting
        if hasNew { newExpenses.sort { $0.date > $1.date } }
        if newExpenses != expenses { expenses = newExpenses }

        let localItems = Dictionary(subscriptions.map { ($0.id, $0) }) { first, _ in first }
        let newItems = merged(
            subscriptions, snapshot.subscriptions.compactMap { $0.item(local: localItems[$0.id]) },
            pending: journal.subscriptions, refused: journal.refused
        ).items
        if newItems != subscriptions { subscriptions = newItems }

        if journal.budget == nil, monthlyBudget != snapshot.budget, !keepsTestBudget(snapshot.budget) {
            monthlyBudget = snapshot.budget
        }
        journal.known = Set(snapshot.expenses.map(\.id)).union(snapshot.subscriptions.map(\.id))

        // Výdaje přidané během synchronizace server ještě nezapočítal, jinak by jejich drobné z kapsičky na chvíli zmizely.
        var newSaving = snapshot.saving
        for expense in expenses where (journal.expenses[expense.id] ?? 0) > 0 && !journal.known.contains(expense.id) {
            let found = newSaving?.add(expense)
            if expense.id == addedID { deposit = found }
        }
        if newSaving != saving { saving = newSaving }

        // Server plán spočítal s výdaji, které zná. Podle nich se pozná, co v telefonu přibylo.
        var newPlan = snapshot.plan
        newPlan?.counted = snapshot.plan?.sum(serverExpenses)
        if newPlan != plan { plan = newPlan }
    }

    private func keepsTestBudget(_ budget: Double) -> Bool {
        #if DEBUG
        return budget == 0 && monthlyBudget == TestData.monthlyBudget && expenses.contains { TestData.isTest($0.id) }
        #else
        return false
        #endif
    }

    /// Změní data jen v telefonu.
    func withoutSync(_ change: () -> Void) {
        isApplying = true
        defer { isApplying = false }
        change()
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

    /// Poslední transakce pro Domů, bez těch, které uživatel z Domů skryl.
    var recentExpenses: [Expense] {
        Array(expenses.filter { !$0.isHiddenFromHome }.sorted { $0.date > $1.date }.prefix(8))
    }

    // MARK: - Mutations

    func addExpense(_ expense: Expense) {
        expenses.insert(expense, at: 0)
        addedID = expense.id
        deposit = saving?.add(expense)
    }

    /// Drobné odložené z právě přidaného výdaje. Vydá je jen jednou, ať se animace neopakuje při úpravě.
    func takeDeposit(for id: UUID) -> PocketDeposit? {
        guard addedID == id else { return nil }
        defer { (addedID, deposit) = (nil, nil) }
        return deposit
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

    private func value<T: Decodable>(_ name: String, _ owner: String?) -> T? {
        defaults.data(forKey: Self.key(name, owner)).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
    }

    /// Prázdná hodnota klíč smaže.
    private func saveFromWeb<T: Encodable>(_ value: T?, _ name: String) {
        guard !isLoading, let owner else { return }
        defaults.set(value.flatMap { try? JSONEncoder().encode($0) }, forKey: Self.key(name, owner))
    }

    private func read(_ owner: String?) -> Records {
        Records(
            expenses: value(Self.expensesKey, owner) ?? [],
            subscriptions: value(Self.subscriptionsKey, owner) ?? [],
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
