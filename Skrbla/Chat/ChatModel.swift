//
//  ChatModel.swift
//  Skrbla
//
//  Jeden otevřený chat: zprávy, odesílání s opakováním a dotaz na nové zprávy každé 2 s.
//

import Foundation

@MainActor @Observable
final class ChatModel {
    struct Item: Identifiable, Equatable {
        enum Status: Equatable { case sending, sent, failed }
        var message: ChatMessage
        var status: Status
        /// Příloha, dokud zprávu nepotvrdí server.
        var outgoing: ChatOutgoing?
        /// Průběh nahrávání přílohy, 0 až 1.
        var progress: Double?
        /// Proč zprávu SAI nepustila. Poslat ji znovu nejde.
        var refusal: String?
        /// Při nahrazení odesílané zprávy tou ze serveru se nemění.
        var id: String { message.clientId }
        /// Příloha je celá na serveru a SAI ji čte.
        var isChecking: Bool { status == .sending && (progress ?? 0) >= 1 }
    }

    /// Neodeslaná zpráva zpátky v poli na psaní.
    struct Rewrite: Equatable {
        var text: String
        var outgoing: ChatOutgoing?
    }

    /// Kam už moje zpráva došla.
    enum Delivery: Equatable {
        case sending, checking, sent, delivered, read

        var title: String {
            switch self {
            case .sending: return "Odesílá se"
            case .checking: return "Kontroluje se"
            case .sent: return "Odesláno"
            case .delivered: return "Doručeno"
            case .read: return "Přečteno"
            }
        }
    }

    let other: ChatPerson
    private(set) var conversation: ChatConversation?
    private(set) var items: [Item] = []
    private(set) var hasMore = false
    private(set) var isLoaded = false
    /// Proč teď nejde psát.
    private(set) var refusal: String?
    /// Konverzace zmizela, třeba kvůli zablokování.
    private(set) var isClosed = false
    private(set) var loadError: String?
    var sendError: String?
    var actionError: String?
    /// Zpráva, na kterou právě píšu odpověď.
    var replyingTo: ChatMessage?
    /// Převezme si ji pole na psaní.
    var rewrite: Rewrite?

    @ObservationIgnored private var conversationID: String?
    @ObservationIgnored private var isPolling = false
    @ObservationIgnored private var isLoadingOlder = false
    @ObservationIgnored private var readCursor = 0
    @ObservationIgnored private var round = 0
    /// Kdy jsem naposledy ohlásil, že píšu.
    @ObservationIgnored private var typingSentAt: Date?

    private var session: ServerSession { .shared }
    static let maxLength = 1000
    static let pendingText = "Další zprávu pošleš, až druhý žádost přijme."

    init(other: ChatPerson, conversation: ChatConversation? = nil) {
        self.other = other
        self.conversation = conversation
        conversationID = conversation?.id
    }

    var isIncomingRequest: Bool { conversation.map { $0.isRequest && !$0.isOutgoingRequest } ?? false }

    /// Přílohy jdou poslat až v přijaté konverzaci, nebo jako odpověď na cizí žádost.
    var canSendMedia: Bool { conversation.map { !$0.isOutgoingRequest } ?? false }

    /// Kam došla moje zpráva. Ukáže se, když se bublina potáhne doleva.
    func delivery(of item: Item) -> Delivery? {
        Self.delivery(of: item, delivered: conversation?.otherDeliveredCursor ?? 0, read: conversation?.otherReadCursor ?? 0)
    }

    nonisolated static func delivery(of item: Item, delivered: Int, read: Int) -> Delivery? {
        guard item.message.isMine, !item.message.isDeleted else { return nil }
        switch item.status {
        case .failed: return nil
        case .sending: return item.isChecking ? .checking : .sending
        case .sent:
            if item.message.cursor <= read { return .read }
            return item.message.cursor <= delivered ? .delivered : .sent
        }
    }

    // MARK: - Načítání

    func load() async {
        do {
            let with: ChatWith = try await session.send("GET", "chats/with/\(other.id)")
            refusal = with.canMessage ? nil : with.reason
            conversationID = with.conversation?.id ?? conversationID
            if let conversationID {
                let page: ChatPage = try await session.send("GET", "chats/\(conversationID)/messages")
                items = Self.merge(items, page.messages)
                hasMore = page.hasMore
                recordSplits()
                apply(page.conversation)
                markRead()
            }
            loadError = nil
            isLoaded = true
        } catch is CancellationError {
            return
        } catch let error as ServerError where error.status == 404 {
            isClosed = true
            isLoaded = true
        } catch {
            if !isLoaded { loadError = error.localizedDescription }
        }
    }

    func poll() async {
        guard !isPolling, !isClosed else { return }
        guard isLoaded, let conversationID else {
            // Chat bez konverzace: jen občas zjistí, jestli druhý mezitím nenapsal první.
            round += 1
            if round % 3 == 0 { await load() }
            return
        }
        isPolling = true
        defer { isPolling = false }
        do {
            let after = items.last { $0.status == .sent }?.message.cursor ?? 0
            let page: ChatPage = try await session.send(
                "GET", "chats/\(conversationID)/messages", query: ["after": String(after)]
            )
            let merged = Self.updating(page.splits ?? [], in: Self.removing(page.deleted, from: Self.merge(items, page.messages)))
            if merged != items {
                items = merged
                recordSplits()
            }
            forget(page.deleted)
            apply(page.conversation)
            markRead()
        } catch let error as ServerError where error.status == 404 {
            isClosed = true
        } catch {
            // Výpadek sítě, zkusí to další kolo.
        }
    }

    /// Vrátí, jestli se povedlo načíst starší zprávy.
    func loadOlder() async -> Bool {
        guard hasMore, !isLoadingOlder, let conversationID,
              let first = items.first(where: { $0.status == .sent })?.message.cursor else { return false }
        isLoadingOlder = true
        defer { isLoadingOlder = false }
        guard let page: ChatPage = try? await session.send(
            "GET", "chats/\(conversationID)/messages", query: ["before": String(first)]
        ) else { return false }
        items = Self.merge(items, page.messages)
        hasMore = page.hasMore
        return true
    }

    /// Najde zprávu, případně kvůli ní dočte starší. Vrátí id řádku.
    func reveal(_ messageID: String) async -> String? {
        while true {
            if let item = items.first(where: { $0.message.id == messageID }) { return item.id }
            guard await loadOlder() else { return nil }
        }
    }

    /// Zprávy ze serveru podle pořadí, odesílané a neodeslané zůstávají na konci.
    nonisolated static func merge(_ current: [Item], _ incoming: [ChatMessage]) -> [Item] {
        var items = current
        for message in incoming {
            let item = Item(message: message, status: .sent)
            if let index = items.firstIndex(where: { $0.message.clientId == message.clientId }) {
                // Pomalejší odpověď nesmí vrátit text už smazané zprávy.
                if !items[index].message.isDeleted { items[index] = item }
            } else {
                items.append(item)
            }
        }
        return items.filter { $0.status == .sent }.sorted { $0.message.cursor < $1.message.cursor }
            + items.filter { $0.status != .sent }
    }

    nonisolated static func removing(_ deleted: [String], from items: [Item]) -> [Item] {
        guard !deleted.isEmpty else { return items }
        let ids = Set(deleted)
        return items.map { item in
            var item = item
            if ids.contains(item.message.id) {
                item.message.isDeleted = true
                item.message.body = ""
                item.message.media = nil
                item.message.split = nil
                item.message.caution = nil
                item.message.replyTo = nil
            }
            // Smazaná zpráva nesmí zůstat čitelná ani v citaci.
            if let quote = item.message.replyTo, ids.contains(quote.id) {
                item.message.replyTo?.isDeleted = true
                item.message.replyTo?.body = ""
            }
            return item
        }
    }

    nonisolated static func updating(_ splits: [ChatSplitState], in items: [Item]) -> [Item] {
        guard !splits.isEmpty else { return items }
        let states = Dictionary(splits.map { ($0.messageId, $0.split) }) { first, _ in first }
        return items.map { item in
            var item = item
            if !item.message.isDeleted, let split = states[item.message.id] { item.message.split = split }
            return item
        }
    }

    /// Odpověď na rozdělení se hned promítne do transakcí.
    private func recordSplits() {
        guard items.contains(where: { $0.message.split != nil }) else { return }
        items.forEach { SplitStore.shared.record($0.message, from: other) }
        Task { await SplitStore.shared.refresh() }
    }

    func answerSplit(_ item: Item, accepts: Bool) async {
        await act {
            let message = try await SplitStore.shared.answer(item.message, from: other, accepts: accepts)
            items = Self.merge(items, [message])
        }
    }

    /// Smazané zprávy nenechá v rozepsané odpovědi ani v souborech.
    private func forget(_ deleted: [String]) {
        if let id = replyingTo?.id, deleted.contains(id) { replyingTo = nil }
        deleted.forEach(ChatMediaCache.remove)
    }

    private func apply(_ new: ChatConversation) {
        conversationID = new.id
        // Druhý žádost přijal, zase jde psát.
        if conversation?.isOutgoingRequest != false, !new.isRequest { refusal = nil }
        if conversation != new { conversation = new }
    }

    private func markRead() {
        guard let conversationID, let last = items.last(where: { $0.status == .sent })?.message.cursor, last > readCursor else { return }
        readCursor = last
        ChatStore.shared.markReadLocally(conversationID)
        Task {
            do {
                let _: ServerSession.Empty = try await session.send("POST", "chats/\(conversationID)/read", body: ["cursor": last])
            } catch {
                // Další kolo to zkusí znovu.
                if readCursor == last { readCursor = 0 }
            }
        }
    }

    // MARK: - Odesílání

    func send(_ text: String, _ outgoing: ChatOutgoing? = nil) async {
        let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty || outgoing != nil else { return }
        let clientID = UUID().uuidString.lowercased()
        items.append(Item(
            message: ChatMessage(
                id: "local-\(clientID)", cursor: .max, clientId: clientID, isMine: true, kind: outgoing?.kind ?? .text, body: body,
                media: outgoing?.attachment, replyTo: replyingTo?.quote, isDeleted: false, createdAt: Date()
            ),
            status: .sending,
            outgoing: outgoing
        ))
        replyingTo = nil
        await deliver(clientID)
    }

    func retry(_ item: Item) async {
        // Bez souhlasu se příloha vrátí k úpravě, tam se na něj aplikace zeptá znovu.
        if item.outgoing != nil, !SaiConsent.isGiven { return edit(item) }
        guard let index = items.firstIndex(where: { $0.id == item.id && $0.status == .failed }) else { return }
        items[index].status = .sending
        items[index].refusal = nil
        await deliver(item.id)
    }

    func discard(_ item: Item) {
        items.removeAll { $0.id == item.id && $0.status == .failed }
        item.outgoing?.deleteFile()
        sendError = nil
    }

    /// Zprávu, kterou SAI nepustila, vrátí k úpravě i s přílohou a citací.
    func edit(_ item: Item) {
        guard let index = items.firstIndex(where: { $0.id == item.id && $0.status == .failed }) else { return }
        items.remove(at: index)
        if let quoted = item.message.replyTo?.id { replyingTo = items.first { $0.message.id == quoted && !$0.message.isDeleted }?.message }
        rewrite = Rewrite(text: item.message.body, outgoing: item.outgoing)
    }

    private func deliver(_ clientID: String) async {
        guard let item = items.first(where: { $0.id == clientID }) else { return }
        sendError = nil
        var fields = ["client_id": clientID, "body": item.message.body, "kind": item.message.kind.rawValue]
        fields["reply_to"] = item.message.replyTo?.id
        do {
            let sent: ChatSent
            if let outgoing = item.outgoing {
                setProgress(0, clientID)
                // Bez souhlasu server přílohu odmítne.
                if SaiConsent.isGiven { fields["ai_consent"] = "1" }
                sent = try await session.upload(
                    "chats/with/\(other.id)", fields: fields.merging(outgoing.fields) { $1 }, files: outgoing.uploads
                ) { [weak self] value in
                    Task { @MainActor in self?.setProgress(value, clientID) }
                }
                ChatMediaCache.keep(outgoing, as: sent.message.id)
            } else {
                sent = try await session.send("POST", "chats/with/\(other.id)", body: fields)
            }
            items = Self.merge(items, [sent.message])
            apply(sent.conversation)
            if sent.conversation.isOutgoingRequest { refusal = Self.pendingText }
        } catch {
            let error = error as? ServerError
            let isRefused = error?.code == "rules"
            if let index = items.firstIndex(where: { $0.id == clientID && $0.status == .sending }) {
                items[index].status = .failed
                items[index].progress = nil
                items[index].refusal = isRefused ? error?.message : nil
            }
            // Důvod od SAI je přímo u zprávy.
            if let error, error.status != 0, !isRefused { sendError = error.message }
        }
    }

    /// Druhému ukáže, že píšu. Server to po 6 s bez obnovení zapomene.
    func typingChanged(_ text: String) {
        guard let conversationID, conversation?.isRequest == false else { return }
        let isTyping = !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if isTyping {
            if let typingSentAt, Date().timeIntervalSince(typingSentAt) < 3 { return }
            typingSentAt = Date()
        } else {
            guard typingSentAt != nil else { return }
            typingSentAt = nil
        }
        Task {
            let _: ServerSession.Empty? = try? await session.send("POST", "chats/\(conversationID)/typing", body: ["typing": isTyping])
        }
    }

    private func setProgress(_ value: Double, _ clientID: String) {
        guard let index = items.firstIndex(where: { $0.id == clientID && $0.status == .sending }) else { return }
        items[index].progress = value
    }

    // MARK: - Akce

    func delete(_ item: Item) async {
        await act {
            let _: ServerSession.Empty = try await session.send("DELETE", "chats/messages/\(item.message.id)")
            items = Self.removing([item.message.id], from: items)
            forget([item.message.id])
        }
    }

    func accept() async {
        guard let conversationID else { return }
        await act {
            let _: ServerSession.Empty = try await session.send("POST", "chats/\(conversationID)/accept")
            conversation?.isRequest = false
            await ChatStore.shared.reload()
        }
    }

    /// Smaže konverzaci u mě, příchozí žádost tím odmítne.
    func hide() async -> Bool {
        guard let conversationID else { return true }
        return await act {
            let _: ServerSession.Empty = try await session.send("POST", "chats/\(conversationID)/hide")
            ChatStore.shared.remove(conversationID)
        }
    }

    func setMuted(_ isMuted: Bool) async {
        guard let conversationID else { return }
        await act {
            let _: ServerSession.Empty = try await session.send("POST", "chats/\(conversationID)/mute", body: ["muted": isMuted])
            conversation?.isMuted = isMuted
        }
    }

    func block() async -> Bool {
        await act {
            let _: ServerSession.Empty = try await session.send("POST", "chats/blocks/\(other.id)")
            if let conversationID { ChatStore.shared.remove(conversationID) }
        }
    }

    func report(_ reason: ChatReportReason, message: Item?) async -> Bool {
        guard let conversationID else { return false }
        var body = ["reason": reason.rawValue]
        if let message { body["message_id"] = message.message.id }
        return await act {
            let _: ServerSession.Empty = try await session.send("POST", "chats/\(conversationID)/report", body: body)
        }
    }

    @discardableResult
    private func act(_ action: () async throws -> Void) async -> Bool {
        do {
            try await action()
            return true
        } catch {
            actionError = error.localizedDescription
            return false
        }
    }
}
