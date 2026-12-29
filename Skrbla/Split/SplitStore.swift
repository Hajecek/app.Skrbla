//
//  SplitStore.swift
//  Skrbla
//
//  Odeslání rozdělení, odpovědi na žádosti a hlídání, kdo už potvrdil.
//

import Foundation

@MainActor
final class SplitStore {
    static let shared = SplitStore()

    private struct ServerSplit: Decodable {
        var id: String
        var shares: [SplitShare]
    }

    private struct Created: Decodable { var split: ServerSplit }
    private struct States: Decodable { var splits: [ServerSplit] }
    private struct Answered: Decodable { var message: ChatMessage }

    /// Potvrzení, na která ještě nepřišla odpověď. Když se ztratí po cestě, výdaj se zapíše, až ho ukáže chat.
    private let acceptingKey = "Skrbla.acceptingSplits"
    private var accepting: [String] {
        get { UserDefaults.standard.stringArray(forKey: acceptingKey) ?? [] }
        set { UserDefaults.standard.set(newValue, forKey: acceptingKey) }
    }
    private var isRefreshing = false
    private var store: FinanceStore { .shared }
    private var session: ServerSession { .shared }

    /// Každému pošle žádost do chatu. Stejné `clientID` podruhé nic nezdvojí.
    func create(_ expense: Expense, shares: [SplitShare], clientID: String) async throws {
        let created: Created = try await session.send("POST", "chats/splits", body: [
            "client_id": clientID,
            "kind": expense.kind == .income ? "income" : "expense",
            "title": expense.title.isEmpty ? expense.category.rawValue : expense.title,
            "category": expense.category.rawValue,
            "total": expense.amount,
            "occurred_at": expense.date.formatted(.iso8601),
            "shares": shares.map { ["user_id": $0.id, "amount": $0.amount] as [String: Any] }
        ])
        guard var updated = store.expenses.first(where: { $0.id == expense.id }) else { return }
        // Od nuly, ať se započítá i podíl potvrzený dřív, než dorazila odpověď.
        updated.split = ExpenseSplit(id: created.split.id, total: expense.amount, shares: created.split.shares.map {
            SplitShare(person: $0.person, amount: $0.amount, state: .pending)
        })
        store.updateExpense(updated.applying(created.split.shares))
    }

    /// Zjistí, jestli někdo mezitím potvrdil. Bez čekajících podílů se serveru neptá.
    func refresh() async {
        let waiting = store.expenses.compactMap(\.split).filter { $0.owner == nil && $0.pendingCount > 0 }.prefix(50)
        guard !waiting.isEmpty, !isRefreshing, session.user != nil else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        guard let states: States = try? await session.send(
            "GET", "chats/splits", query: ["ids": waiting.map(\.id).joined(separator: ",")]
        ) else { return }
        for split in states.splits {
            guard let expense = store.expenses.first(where: { $0.split?.id == split.id && $0.split?.owner == nil }) else { continue }
            let updated = expense.applying(split.shares)
            if updated != expense { store.updateExpense(updated) }
        }
    }

    /// Odpoví na žádost a potvrzený podíl zapíše mezi moje transakce.
    func answer(_ message: ChatMessage, from owner: ChatPerson, accepts: Bool) async throws -> ChatMessage {
        let account = store.owner
        if accepts, !accepting.contains(message.id) { accepting.append(message.id) }
        do {
            let answered: Answered = try await session.send("POST", "chats/splits/\(message.id)/\(accepts ? "accept" : "decline")")
            // Mezitím se mohl přihlásit někdo jiný, tomu výdaj nepatří.
            if store.owner == account { record(answered.message, from: owner) }
            return answered.message
        } catch let error as ServerError where error.status != 0 {
            // Server odmítl, zapisovat není co.
            accepting.removeAll { $0 == message.id }
            throw error
        }
    }

    func record(_ message: ChatMessage, from owner: ChatPerson) {
        guard !message.isMine, let split = message.split, split.state != .pending, accepting.contains(message.id) else { return }
        accepting.removeAll { $0 == message.id }
        let expense = split.expense(messageID: message.id, from: owner)
        guard split.state == .accepted, !store.expenses.contains(where: { $0.id == expense.id }) else { return }
        store.addExpense(expense)
        Task { SaveWave.play(await FinanceSync.shared.deposit(for: expense.id)) }
    }
}
