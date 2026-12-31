//
//  FinanceSyncTests.swift
//  SkrblaTests
//
//  Synchronizace financí: fronta změn v telefonu a přebírání stavu ze serveru.
//

import Foundation
import Testing
@testable import Skrbla

@MainActor
final class FinanceSyncTests {
    private let suite = "FinanceSyncTests.\(UUID())"
    private let defaults: UserDefaults

    init() { defaults = UserDefaults(suiteName: suite)! }
    deinit { UserDefaults.standard.removePersistentDomain(forName: suite) }

    /// Server v paměti: uloží, co přijde, a vrátí stav.
    private final class Server {
        var expenses: [String: [String: Any]] = [:]
        var subscriptions: [String: [String: Any]] = [:]
        var budget = 0.0
        var requests: [[String: Any]] = []
        var isOffline = false
        var taken: Set<String> = []
        var invalid: Set<String> = []
        /// Je na serveru tabulka s položkami účtenek?
        var hasItems = true
        /// Automatické spoření, `nil` = vypnuté.
        var saving: [String: Any]?
        /// Plán nastavený na webu, `nil` = žádný.
        var plan: [String: Any]?
        /// Co server odložil z každého poslaného výdaje, `nil` = nic.
        var deposit: [String: Any]?
        /// Starší server o odložených drobných v odpovědi nic neřekne.
        var tellsDeposits = true
        /// Otisk účtu, `nil` = starší server.
        var stamp: String?
        /// Co se stane v telefonu, než dorazí odpověď.
        var beforeReply: (() -> Void)?

        func reply(_ body: [String: Any]) throws -> FinanceSyncResponse {
            if isOffline { throw ServerError.offline }
            requests.append(body)
            var rejected: [[String: String]] = []
            func store(_ key: String, _ records: inout [String: [String: Any]]) {
                for record in body[key] as? [[String: Any]] ?? [] {
                    let id = record["id"] as! String
                    if taken.contains(id) {
                        rejected.append(["id": id, "reason": "taken"])
                    } else if invalid.contains(id) {
                        rejected.append(["id": id, "reason": "invalid"])
                    } else {
                        var saved = record
                        // Bez klíče zůstanou položky, jaké byly. Bez tabulky se ztratí.
                        if key == "expenses" { saved["items"] = hasItems ? record["items"] ?? records[id]?["items"] ?? [Any]() : nil }
                        records[id] = record["deleted"] == nil ? saved : nil
                    }
                }
            }
            store("expenses", &expenses)
            store("subscriptions", &subscriptions)
            if let new = body["budget"] as? [String: Any] { budget = new["amount"] as! Double }
            beforeReply?()
            beforeReply = nil
            var answer: [String: Any] = ["rejected": rejected]
            if tellsDeposits {
                answer["deposits"] = (body["expenses"] as? [[String: Any]] ?? []).compactMap { record in
                    deposit?.merging(["expense": record["id"]!]) { $1 }
                }
            }
            if body["more"] as? Bool != true {
                answer["version"] = "v\(requests.count)"
                answer["stamp"] = stamp
                // Kategorii příjmu skutečný server nevrací.
                let shown = expenses.values.map { saved -> [String: Any] in
                    var saved = saved
                    if saved["kind"] as? String == "income" { saved["category"] = nil }
                    if hasItems, saved["items"] == nil { saved["items"] = [Any]() }
                    return saved
                }
                var snapshot: [String: Any] = ["expenses": shown, "subscriptions": Array(subscriptions.values), "budget": budget]
                snapshot["saving"] = saving ?? NSNull()
                snapshot["plan"] = plan ?? NSNull()
                answer["snapshot"] = snapshot
            }
            // Stejná cesta jako u skutečné odpovědi.
            return try ServerSession.decode(FinanceSyncResponse.self, JSONSerialization.data(withJSONObject: answer))
        }
    }

    private func phone(_ server: Server, owner: String? = "jana", account: String? = "jana") -> (FinanceStore, FinanceSync) {
        let store = FinanceStore(defaults: UserDefaults(suiteName: "\(suite).\(UUID())")!)
        store.open(owner)
        return (store, FinanceSync(store: store) { try server.reply($0) } account: { account })
    }

    private func expense(_ title: String, amount: Double = 100, date: Date = Date()) -> Expense {
        Expense(title: title, amount: amount, category: .food, date: date)
    }

    @Test func dataAppearOnSecondPhone() async {
        let server = Server()
        let (first, firstSync) = phone(server)
        let person = ChatPerson(id: "p", username: "petr", name: "Petr", avatarUrl: "https://x/y.jpg")
        var lunch = expense("Oběd 🍜", amount: 189.9)
        lunch.note = "S Petrem"
        lunch.isHiddenFromHome = true
        lunch.split = ExpenseSplit(id: "s", total: 379.8, shares: [SplitShare(person: person, amount: 189.9, state: .accepted)])
        first.addExpense(lunch)
        var salary = Expense(title: "Výplata", amount: 40_000, category: .entertainment, kind: .income, isExcludedFromAnalytics: true)
        first.addExpense(salary)
        first.addSubscription(SubscriptionItem(name: "Voda", amount: 900, cycle: .quarterly, category: .housing, isActive: false, note: "Záloha"))
        first.monthlyBudget = 20_000
        #expect(first.pendingCount == 4)
        await firstSync.sync()
        #expect(first.pendingCount == 0)
        // Co server nezná (skrytí z Domů, split, kategorie příjmu, poznámka předplatného), v telefonu zůstane.
        // Od serveru už telefon ví, že účtenku nemají.
        lunch.items = []
        salary.items = []
        #expect(first.expenses.contains(lunch) && first.expenses.contains(salary))
        #expect(first.subscriptions.first?.note == "Záloha")

        let (second, secondSync) = phone(server)
        await secondSync.sync()
        let copy = second.expenses.first { $0.id == lunch.id }
        #expect(copy?.title == lunch.title && copy?.amount == 189.9 && copy?.note == "S Petrem")
        #expect(copy?.category == .food && copy?.isHiddenFromHome == false && copy?.split == nil)
        #expect(abs((copy?.date ?? .distantPast).timeIntervalSince(lunch.date)) < 1)
        #expect(second.expenses.contains { $0.kind == .income && $0.isExcludedFromAnalytics })
        #expect(second.subscriptions.first?.cycle == .quarterly && second.subscriptions.first?.isActive == false)
        #expect(second.monthlyBudget == 20_000)
        // Přijatá data se neposílají zpátky.
        #expect(second.pendingCount == 0)

        second.deleteExpense(id: lunch.id)
        await secondSync.sync()
        await firstSync.sync()
        #expect(first.expenses.map(\.title) == ["Výplata"])
    }

    private let bought = [
        ExpenseItem(raw: "MLEKO POLOT 1L", name: "Mléko polotučné", quantity: 2, unitPrice: 24.9, total: 49.8, category: .food),
        ExpenseItem(raw: "SLEVA", name: "Sleva", total: -5.5, category: .other)
    ]

    @Test func receiptItemsAppearOnSecondPhone() async {
        let server = Server()
        let (first, firstSync) = phone(server)
        var shopping = expense("Albert", amount: 44.3)
        shopping.items = bought
        first.addExpense(shopping)
        await firstSync.sync()
        #expect(first.expenses == [shopping] && first.pendingCount == 0)

        let (second, secondSync) = phone(server)
        await secondSync.sync()
        #expect(second.expenses.first?.items == bought && second.pendingCount == 0)
        second.expenses[0].items = []
        await secondSync.sync()
        await firstSync.sync()
        #expect(first.expenses.first?.items == [])
    }

    @Test func receiptItemsWaitForServerThatCannotStoreThemYet() async {
        let server = Server()
        server.hasItems = false
        let (store, sync) = phone(server)
        var shopping = expense("Albert", amount: 44.3)
        shopping.items = bought
        store.addExpense(shopping)
        await sync.sync()
        #expect(store.pendingCount == 0 && store.expenses.first?.items == bought)

        server.hasItems = true
        await sync.sync()
        #expect(store.expenses.first?.items == bought && store.pendingCount == 0)
        #expect((server.expenses.values.first?["items"] as? [Any])?.count == 2)
        let requests = server.requests.count
        await sync.sync()
        #expect(server.requests.count == requests + 1)
    }

    @Test func updateFromVersionWithoutItemsKeepsQueueAndAsksForWholeState() async throws {
        let server = Server()
        let old = FinanceStore(defaults: defaults)
        old.open("jana")
        let sync = FinanceSync(store: old) { try server.reply($0) } account: { "jana" }
        old.addExpense(expense("Odeslané"))
        await sync.sync()
        old.addExpense(expense("Čeká"))
        // Fronta tak, jak ji uložila starší verze: bez klíče `itemsWaiting`.
        let key = "Skrbla.sync.jana"
        var saved = try #require(try JSONSerialization.jsonObject(with: defaults.data(forKey: key)!) as? [String: Any])
        saved["itemsWaiting"] = nil
        #expect(saved["version"] != nil)
        defaults.set(try JSONSerialization.data(withJSONObject: saved), forKey: key)

        let updated = FinanceStore(defaults: defaults)
        updated.open("jana")
        #expect(updated.pendingCount == 1 && updated.journal.known.count == 1)
        #expect(updated.syncBody(FinanceJournal(), more: false)["version"] == nil)
    }

    @Test func unknownItemsAreNotSent() {
        #expect(expense("Ručně").serverFields["items"] == nil)
        var shopping = expense("Albert")
        shopping.items = []
        #expect((shopping.serverFields["items"] as? [Any])?.isEmpty == true)
        shopping.items = bought
        shopping.kind = .income
        #expect((shopping.serverFields["items"] as? [Any])?.isEmpty == true)
    }

    @Test func offlineChangesSurviveRestart() async {
        let server = Server()
        server.isOffline = true
        let store = FinanceStore(defaults: defaults)
        store.open("jana")
        store.addExpense(expense("Bez signálu"))
        let sync = FinanceSync(store: store) { try server.reply($0) } account: { "jana" }
        await sync.sync()
        #expect(sync.failure != nil && store.pendingCount == 1 && store.expenses.count == 1)

        server.isOffline = false
        let restarted = FinanceStore(defaults: defaults)
        restarted.open("jana")
        let again = FinanceSync(store: restarted) { try server.reply($0) } account: { "jana" }
        await again.sync()
        #expect(server.expenses.count == 1 && restarted.pendingCount == 0 && again.failure == nil)
    }

    @Test func dataFromBeforeSyncUploadOnceWithUnknownTime() async throws {
        let old = expense("Staré")
        defaults.set(1, forKey: "Skrbla.dataVersion")
        defaults.set(try JSONEncoder().encode([old]), forKey: "Skrbla.expenses.jana")
        defaults.set(900.0, forKey: "Skrbla.monthlyBudget.jana")
        let server = Server()
        let store = FinanceStore(defaults: defaults)
        store.open("jana")
        let sync = FinanceSync(store: store) { try server.reply($0) } account: { "jana" }
        await sync.sync()
        let sent = (server.requests.first?["expenses"] as? [[String: Any]])?.first
        #expect(sent?["changed_at"] as? Int == 0 && sent?["id"] as? String == old.id.uuidString.lowercased())
        #expect((server.requests.first?["budget"] as? [String: Any])?["changed_at"] as? Int == 0)
        store.open(nil)
        store.open("jana")
        #expect(store.pendingCount == 0)
    }

    @Test func guestStaysInPhoneUntilSignIn() async {
        let server = Server()
        let (store, sync) = phone(server, owner: LocalUser.guestOwner, account: "jana")
        store.addExpense(expense("Host"))
        store.monthlyBudget = 5_000
        await sync.sync()
        #expect(server.requests.isEmpty && store.pendingCount == 0)

        store.open("jana")
        store.takeOver(LocalUser.guestOwner)
        #expect(store.journal.budget == 0 && store.journal.expenses.values.allSatisfy { $0 == 0 })
        await sync.sync()
        #expect(server.expenses.count == 1)
    }

    @Test func otherAccountIsNeverSent() async {
        let server = Server()
        let (store, sync) = phone(server, owner: "jana", account: "petr")
        store.addExpense(expense("Jana"))
        await sync.sync()
        #expect(server.requests.isEmpty && store.pendingCount == 1)
    }

    @Test func replyForPreviousAccountIsIgnored() async {
        let server = Server()
        let (store, sync) = phone(server)
        store.addExpense(expense("Jana"))
        server.beforeReply = { store.open("petr") }
        await sync.sync()
        #expect(store.expenses.isEmpty && store.journal.known.isEmpty)
        store.open("jana")
        #expect(store.expenses.count == 1)
    }

    @Test func changeDuringSyncIsKeptAndSent() async {
        let server = Server()
        let (store, sync) = phone(server)
        var item = expense("Původní")
        store.addExpense(item)
        server.beforeReply = {
            item.title = "Opravený"
            store.updateExpense(item)
        }
        await sync.sync()
        #expect(store.expenses.first?.title == "Opravený" && store.pendingCount == 0)
        #expect(server.expenses.values.first?["title"] as? String == "Opravený")
    }

    @Test func recordDeletedElsewhereDisappearsButRefusedStays() async {
        let server = Server()
        let (store, sync) = phone(server)
        let gone = expense("Smazaný jinde")
        let bad = expense("Odmítnutý")
        server.invalid = [bad.id.uuidString.lowercased()]
        store.addExpense(gone)
        store.addExpense(bad)
        await sync.sync()
        server.expenses = [:]
        await sync.sync()
        #expect(store.expenses.map(\.title) == ["Odmítnutý"])
        #expect(store.journal.refused == [bad.id] && store.pendingCount == 0)
    }

    @Test func takenIDGetsNewOne() async {
        let server = Server()
        let (store, sync) = phone(server)
        let item = expense("Ze zálohy")
        server.taken = [item.id.uuidString.lowercased()]
        store.addExpense(item)
        await sync.sync()
        #expect(store.expenses.count == 1 && store.expenses.first?.id != item.id)
        #expect(server.expenses.count == 1 && store.pendingCount == 0)
    }

    @Test func undoneDeletionComesBack() async {
        let server = Server()
        let (store, sync) = phone(server)
        let item = expense("Zpět")
        store.addExpense(item)
        await sync.sync()
        store.deleteExpense(id: item.id)
        await sync.sync()
        #expect(server.expenses.isEmpty)
        store.restoreExpense(item, at: 0)
        await sync.sync()
        #expect(server.expenses.count == 1)
    }

    @Test func expenseReturnedOnWebComesBack() async {
        let server = Server()
        let (store, sync) = phone(server)
        let item = expense("Netflix")
        store.addExpense(item)
        await sync.sync()
        let kept = server.expenses
        store.deleteExpense(id: item.id)
        await sync.sync()
        #expect(store.expenses.isEmpty && server.expenses.isEmpty)
        // Na webu ho člověk odškrtl jako zaplacený, server vrátil stejný výdaj.
        server.expenses = kept
        await sync.sync()
        #expect(store.expenses.map(\.id) == [item.id] && store.pendingCount == 0)
        await sync.sync()
        #expect(store.expenses.count == 1 && server.expenses.count == 1)
        // A smazat jde i podruhé.
        store.deleteExpense(id: item.id)
        await sync.sync()
        #expect(store.expenses.isEmpty && server.expenses.isEmpty)
    }

    @Test func manyChangesGoInBatches() async {
        let server = Server()
        let (store, sync) = phone(server)
        store.expenses = (0..<450).map { expense("\($0)") }
        store.monthlyBudget = 1_000
        await sync.sync()
        #expect(server.requests.count == 3 && server.expenses.count == 450 && server.budget == 1_000)
        #expect(store.expenses.count == 450 && store.pendingCount == 0)
    }

    @Test func clearingRemovesEverythingFromServer() async {
        let server = Server()
        let (store, sync) = phone(server)
        store.addExpense(expense("A"))
        store.addSubscription(SubscriptionItem(name: "B", amount: 1))
        store.monthlyBudget = 10
        await sync.sync()
        store.clearAllData()
        await sync.sync()
        #expect(server.expenses.isEmpty && server.subscriptions.isEmpty && server.budget == 0)
    }

    @Test func testDataStayInPhone() async {
        let server = Server()
        let (store, sync) = phone(server)
        store.fillWithTestData()
        store.addExpense(expense("Vlastní"))
        let count = store.expenses.count
        await sync.sync()
        #expect(server.expenses.count == 1 && server.subscriptions.isEmpty && server.budget == 0)
        #expect(store.expenses.count == count && store.monthlyBudget == TestData.monthlyBudget)
    }

    // MARK: - Automatické spoření

    private func saving(step: Int = 50, free: Double = 1_000, spends: Bool = true, saved: Double = 100, target: Double = 5_000) -> [String: Any] {
        ["step": step, "free": free, "spends": spends,
         "pocket": ["id": "p1", "name": "Japonsko", "icon": "sun", "saved": saved, "target": target]]
    }

    @Test func expenseSetsMoneyAsideRightAwayAndOffline() async {
        let server = Server()
        server.saving = saving()
        let (store, sync) = phone(server)
        await sync.sync()
        #expect(store.saving?.pocket.name == "Japonsko" && store.saving?.step == 50)
        server.isOffline = true

        let lunch = expense("Oběd", amount: 146.5)
        store.addExpense(lunch)
        let deposit = store.takeDeposit(for: lunch.id)
        #expect(deposit?.amount == 3.5 && deposit?.from.saved == 100 && deposit?.to.saved == 103.5)
        #expect(store.saving?.pocket.saved == 103.5 && store.saving?.free == 850)
        // Podruhé už ne, ať se animace neopakuje po úpravě výdaje.
        #expect(store.takeDeposit(for: lunch.id) == nil)
    }

    @Test func nothingIsSetAsideWhenSavingIsOff() async {
        let server = Server()
        let (store, sync) = phone(server)
        await sync.sync()
        let lunch = expense("Oběd", amount: 146)
        store.addExpense(lunch)
        #expect(store.saving == nil && store.takeDeposit(for: lunch.id) == nil)
        await sync.sync()

        // Zapnuto na webu a zase vypnuto.
        server.saving = saving()
        await sync.sync()
        #expect(store.saving != nil)
        server.saving = nil
        await sync.sync()
        #expect(store.saving == nil)
        let coffee = expense("Káva", amount: 61)
        store.addExpense(coffee)
        #expect(store.takeDeposit(for: coffee.id) == nil)
    }

    /// Aplikace zůstala otevřená a nastavení se mezitím změnilo na webu.
    @Test func settingChangedOnWebAppliesToNextExpense() async {
        let server = Server()
        server.saving = saving()
        let (store, sync) = phone(server)
        await sync.sync()

        // Vypnuto: nic neukázat.
        server.saving = nil
        let coffee = expense("Káva", amount: 61)
        store.addExpense(coffee)
        #expect(await sync.deposit(for: coffee.id) == nil)
        #expect(store.saving == nil)

        // Zapnuto s jiným krokem a jinou kapsičkou, platí částka i kapsička ze serveru.
        let bike: [String: Any] = ["id": "p2", "name": "Kolo", "icon": "ball", "saved": 239, "target": 9_000]
        server.saving = ["step": 100, "free": 500, "spends": true, "pocket": bike]
        server.deposit = ["amount": 39, "pocket": bike]
        let lunch = expense("Oběd", amount: 61)
        store.addExpense(lunch)
        let deposit = await sync.deposit(for: lunch.id)
        #expect(deposit?.amount == 39 && deposit?.to.name == "Kolo" && deposit?.from.saved == 200 && deposit?.to.saved == 239)
        #expect(store.saving?.step == 100 && store.saving?.pocket.saved == 239)
        // Podruhé už ne, ať se animace neopakuje po úpravě výdaje.
        #expect(await sync.deposit(for: lunch.id) == nil)
    }

    @Test func serverDecidesWhatWasSetAside() async {
        let server = Server()
        server.saving = saving()
        let (store, sync) = phone(server)
        await sync.sync()
        // Telefon by odložil 4 Kč, server nic, třeba proto, že volné peníze mezitím utratila banka.
        let lunch = expense("Oběd", amount: 146)
        store.addExpense(lunch)
        #expect(await sync.deposit(for: lunch.id) == nil)
        #expect(store.saving?.pocket.saved == 100)

        // Úprava staršího výdaje se serveru na nic neptá.
        let count = server.requests.count
        #expect(await sync.deposit(for: UUID()) == nil)
        #expect(server.requests.count == count)
    }

    @Test func withoutServerLastKnownSettingApplies() async {
        let server = Server()
        server.saving = saving()
        let (store, sync) = phone(server)
        await sync.sync()
        server.isOffline = true
        let lunch = expense("Oběd", amount: 146)
        store.addExpense(lunch)
        #expect(await sync.deposit(for: lunch.id)?.amount == 4)

        // Starší server drobné v odpovědi nevypisuje.
        server.isOffline = false
        server.tellsDeposits = false
        let coffee = expense("Káva", amount: 61)
        store.addExpense(coffee)
        #expect(await sync.deposit(for: coffee.id)?.amount == 39)
    }

    /// Otevřená aplikace: změna na webu se ukáže sama a beze změny se celý stav nestahuje.
    @Test func webChangeAppearsByItself() async throws {
        let server = Server()
        server.stamp = "a"
        var peeks = 0
        let store = FinanceStore(defaults: UserDefaults(suiteName: "\(suite).\(UUID())")!)
        store.open("jana")
        let sync = FinanceSync(store: store) { try server.reply($0) } account: { "jana" } peek: {
            peeks += 1
            if server.isOffline { throw ServerError.offline }
            return server.stamp
        }
        // Před první synchronizací není s čím srovnávat.
        #expect(await sync.catchUp() && peeks == 0)
        await sync.sync()
        #expect(await sync.catchUp() && peeks == 1 && server.requests.count == 1)

        let id = UUID()
        server.expenses[id.uuidString.lowercased()] = [
            "id": id.uuidString.lowercased(), "title": "Z webu", "amount": 50, "note": "", "category": "Jídlo",
            "kind": "expense", "at": "2026-12-20T11:30:00Z", "excluded": false
        ]
        server.stamp = "b"
        let watching = Task { await sync.watch(every: .milliseconds(20)) }
        for _ in 0..<100 where store.expenses.isEmpty { try await Task.sleep(for: .milliseconds(20)) }
        #expect(store.expenses.first?.title == "Z webu")
        try await Task.sleep(for: .milliseconds(100))
        #expect(server.requests.count == 2 && peeks > 2)
        watching.cancel()
        await watching.value

        // Výpadek se pozná, prázdný otisk ani cizí účet nic nestahuje.
        server.isOffline = true
        #expect(await sync.catchUp() == false)
        server.isOffline = false
        server.stamp = ""
        #expect(await sync.catchUp() && server.requests.count == 2)
        server.stamp = "c"
        store.open("petr")
        let asked = peeks
        #expect(await sync.catchUp() && peeks == asked && server.requests.count == 2)
    }

    @Test func slowServerDoesNotHoldTheConfirmation() async {
        let server = Server()
        server.saving = saving()
        let store = FinanceStore(defaults: UserDefaults(suiteName: "\(suite).\(UUID())")!)
        store.open("jana")
        var isSlow = false
        let sync = FinanceSync(store: store) { body in
            if isSlow { try await Task.sleep(for: .seconds(2)) }
            return try server.reply(body)
        } account: { "jana" }
        await sync.sync()
        isSlow = true
        let lunch = expense("Oběd", amount: 146)
        store.addExpense(lunch)
        let start = ContinuousClock.now
        #expect(await sync.deposit(for: lunch.id, within: .milliseconds(200))?.amount == 4)
        #expect(ContinuousClock.now - start < .seconds(1))
    }

    @Test func expenseAddedDuringSyncUsesFreshSetting() async {
        let server = Server()
        server.saving = saving()
        let (store, sync) = phone(server)
        await sync.sync()
        server.saving = nil
        let lunch = expense("Oběd", amount: 146)
        // Odpověď už nese vypnuté spoření, další požadavek ale neprojde.
        server.beforeReply = {
            store.addExpense(lunch)
            server.isOffline = true
        }
        await sync.sync()
        #expect(store.pendingCount == 1)
        #expect(await sync.deposit(for: lunch.id) == nil)
    }

    @Test func depositFollowsSameRulesAsServer() {
        func add(_ amount: Double, kind: ExpenseKind = .expense, excluded: Bool = false, to json: [String: Any]) throws -> (AutoSaving, PocketDeposit?) {
            var saving = try JSONDecoder().decode(AutoSaving.self, from: JSONSerialization.data(withJSONObject: json))
            let deposit = saving.add(Expense(title: "x", amount: amount, kind: kind, isExcludedFromAnalytics: excluded))
            return (saving, deposit)
        }
        #expect(throws: Never.self) {
            // Celá částka nemá co zaokrouhlit.
            #expect(try add(150, to: saving()).1 == nil)
            #expect(try add(0.1, to: saving(step: 10)).1?.amount == 9.9)
            // Příjem se nezaokrouhluje, jen přidá volné peníze.
            let income = try add(146, kind: .income, to: saving())
            #expect(income.1 == nil && income.0.free == 1_146)
            #expect(try add(146, excluded: true, to: saving()).1 == nil)
            // Víc než do plné kapsičky se nevejde a plná nebere nic.
            #expect(try add(146, to: saving(saved: 4_998)).1?.amount == 2)
            #expect(try add(146, to: saving(saved: 5_000)).1 == nil)
            // Na co nejsou volné peníze, to se neodloží. S bankou výdaj volné peníze hned nemění.
            #expect(try add(146, to: saving(free: 149)).1 == nil)
            #expect(try add(146, to: saving(free: 150)).1?.amount == 4)
            #expect(try add(146, to: saving(free: 149, spends: false)).1?.amount == 4)
        }
    }

    @Test func savingSurvivesRestartAndStaysWithItsAccount() async {
        let server = Server()
        server.saving = saving()
        let suite = UserDefaults(suiteName: "\(suite).\(UUID())")!
        let store = FinanceStore(defaults: suite)
        store.open("jana")
        await FinanceSync(store: store) { try server.reply($0) } account: { "jana" }.sync()
        let lunch = expense("Oběd", amount: 146)
        store.addExpense(lunch)

        let restarted = FinanceStore(defaults: suite)
        restarted.open("jana")
        #expect(restarted.saving?.pocket.saved == 104)
        restarted.open("petr")
        #expect(restarted.saving == nil)
        restarted.open(nil)
        #expect(restarted.saving == nil)
        restarted.open("jana")
        #expect(restarted.saving?.pocket.saved == 104)
        // Drobné, na které se ještě čeká, se v jiném účtu neukážou.
        store.open("petr")
        #expect(store.takeDeposit(for: lunch.id) == nil)
    }

    @Test func expenseAddedDuringSyncKeepsItsDeposit() async {
        let server = Server()
        server.saving = saving()
        let (store, sync) = phone(server)
        store.addExpense(expense("První", amount: 100))
        server.beforeReply = { store.addExpense(self.expense("Druhý", amount: 146)) }
        await sync.sync()
        // Druhý výdaj odešel hned dalším požadavkem, platí stav ze serveru.
        #expect(server.requests.count == 2 && store.saving?.pocket.saved == 100)

        server.beforeReply = {
            store.addExpense(self.expense("Třetí", amount: 146))
            server.isOffline = true
        }
        store.addExpense(expense("Čtvrtý", amount: 100))
        await sync.sync()
        #expect(store.pendingCount == 1 && store.saving?.pocket.saved == 104)
    }

    /// Plán přesně tak, jak ho posílá server: 4 000 Kč na 10 dní.
    private func plan(open: Any = 4_000, spent: Double = 0, isDue: Bool = false, skip: [String] = []) -> [String: Any] {
        let payday = FinanceDay.string(Calendar.current.date(byAdding: .day, value: 10, to: Date())!)
        return [
            "until": payday, "is_due": isDue, "confirms": true, "open": open, "cap_left": 9_000, "cap_until": payday,
            "from": FinanceDay.string(Date()), "spent": spent, "typical": 638.58, "spends": true, "skip": skip,
            "categories": ["Jídlo", "Ostatní"]
        ]
    }

    @Test func planFromWebSetsDailyLimit() async {
        let server = Server()
        let (store, sync) = phone(server)
        store.monthlyBudget = 60_000
        await sync.sync()
        #expect(store.plan == nil && DashboardFinance(store: store).budget == 60_000)

        server.plan = plan()
        await sync.sync()
        #expect(DashboardFinance(store: store).todayLimit == 400)

        // Výdaj ubere hned, a když ho server započítá, podruhé už ne.
        let lunch = expense("Oběd", amount: 500)
        store.addExpense(lunch)
        #expect(DashboardFinance(store: store).safeDaily == 350)
        server.plan = plan(open: 3_500, spent: 500)
        await sync.sync()
        #expect(DashboardFinance(store: store).safeDaily == 350 && DashboardFinance(store: store).budgetSpent == 500)

        // Server v něm poznal pravidelnou platbu.
        server.plan = plan(open: 4_000, skip: [lunch.id.uuidString.lowercased()])
        await sync.sync()
        #expect(DashboardFinance(store: store).safeDaily == 400 && DashboardFinance(store: store).todaySpent == 0)

        server.plan = plan(open: NSNull(), isDue: true)
        await sync.sync()
        #expect(DashboardFinance(store: store).awaitsPayday)

        // Zrušený plán vrátí rozpočet z aplikace.
        server.plan = nil
        await sync.sync()
        #expect(store.plan == nil && DashboardFinance(store: store).budget == 60_000)
    }

    @Test func planSurvivesRestartAndStaysWithItsAccount() async {
        let server = Server()
        server.plan = plan()
        let suite = UserDefaults(suiteName: "\(suite).\(UUID())")!
        let store = FinanceStore(defaults: suite)
        store.open("jana")
        await FinanceSync(store: store) { try server.reply($0) } account: { "jana" }.sync()

        let restarted = FinanceStore(defaults: suite)
        restarted.open("jana")
        #expect(restarted.plan != nil && restarted.plan == store.plan)
        restarted.open("petr")
        #expect(restarted.plan == nil)
    }

    @Test func dayDoesNotDependOnTime() {
        let day = FinanceDay.date("2026-03-29")
        #expect(day.map(FinanceDay.string) == "2026-03-29")
        #expect(BillingCycle.allCases.allSatisfy { BillingCycle(serverValue: $0.serverValue) == $0 })
    }
}
