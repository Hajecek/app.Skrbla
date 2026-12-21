//
//  ChatStore.swift
//  Skrbla
//
//  Seznam konverzací a žádostí, počty pro odznaky a otevření chatu z oznámení.
//

import UIKit
import UserNotifications

@MainActor @Observable
final class ChatStore {
    static let shared = ChatStore()

    enum Box: String, CaseIterable, Identifiable {
        case inbox, requests
        var id: String { rawValue }
    }

    private(set) var inbox: [ChatConversation] = []
    private(set) var requests: [ChatConversation] = []
    /// Konverzace s nepřečtenou zprávou. Žádosti se nepočítají, cizí člověk tak nikomu nezvedne odznak.
    private(set) var unread = 0
    private(set) var requestCount = 0
    private(set) var isLoaded = false
    /// Ukazuju ostatním, kdy jsem aktivní.
    private(set) var showsActivity = true
    var error: String?
    /// Chat z klepnutí na oznámení, čeká na odemčení aplikace.
    var pendingPerson: ChatPerson?
    /// Člověk v právě otevřeném chatu, jeho oznámení se v aplikaci neukazují.
    @ObservationIgnored var visiblePersonID: String?

    @ObservationIgnored private var cursors: [Box: Int] = [:]
    @ObservationIgnored private var isLoadingMore = false
    /// Mění se odhlášením a úplným načtením, pozdní odpovědi se pak zahodí.
    @ObservationIgnored private var epoch = 0

    private var session: ServerSession { .shared }

    func conversations(_ box: Box) -> [ChatConversation] {
        box == .inbox ? inbox : requests
    }

    /// Bez `replace` se první stránka sloučí s už načtenými staršími.
    func reload(replace: Bool = false) async {
        let started = epoch
        do {
            async let inboxPage = page(.inbox, before: nil)
            async let requestsPage = page(.requests, before: nil)
            let (new, newRequests) = try await (inboxPage, requestsPage)
            guard started == epoch else { return }
            let replaces = replace || !isLoaded
            if replaces { epoch += 1 }
            apply(new, to: .inbox, replaces: replaces)
            apply(newRequests, to: .requests, replaces: replaces)
            setCounts(new.unread, new.requests)
            if showsActivity != new.showsActivity { showsActivity = new.showsActivity }
            isLoaded = true
            error = nil
        } catch is CancellationError {
            return
        } catch {
            guard started == epoch else { return }
            if !isLoaded || replace { self.error = error.localizedDescription }
        }
    }

    func loadMore(_ box: Box) async {
        guard !isLoadingMore, let cursor = cursors[box] else { return }
        isLoadingMore = true
        defer { isLoadingMore = false }
        let started = epoch
        guard let page = try? await page(box, before: cursor), started == epoch else { return }
        let known = Set(conversations(box).map(\.id))
        set(conversations(box) + page.conversations.filter { !known.contains($0.id) }, box)
        cursors[box] = page.nextCursor
    }

    func refreshCounts() async {
        guard session.user != nil else { return }
        let started = epoch
        guard let counts: ChatCounts = try? await session.send("GET", "chats/unread"), started == epoch else { return }
        setCounts(counts.unread, counts.requests)
        await SplitStore.shared.refresh()
    }

    /// Ohlásí, že je aplikace otevřená, a rovnou obnoví počty.
    func reportActive() async {
        guard session.user != nil else { return }
        let started = epoch
        guard let counts: ChatCounts = try? await session.send("POST", "chats/presence", body: ["open": true]),
              started == epoch else { return }
        setCounts(counts.unread, counts.requests)
        await SplitStore.shared.refresh()
    }

    /// Odchod do pozadí. Systém nechá požadavek doběhnout.
    func reportAway() {
        guard session.user != nil else { return }
        let app = UIApplication.shared
        var task = UIBackgroundTaskIdentifier.invalid
        let end = {
            guard task != .invalid else { return }
            app.endBackgroundTask(task)
            task = .invalid
        }
        task = app.beginBackgroundTask(withName: "chat-presence") { end() }
        Task {
            let _: ServerSession.Empty? = try? await session.send("POST", "chats/presence", body: ["open": false])
            end()
        }
    }

    func setShowsActivity(_ isShown: Bool) async throws {
        showsActivity = isShown
        // Právě běžící načtení by vrátilo staré nastavení.
        epoch += 1
        do {
            let _: ServerSession.Empty = try await session.send("POST", "chats/presence", body: ["shown": isShown])
            await reload()
        } catch {
            showsActivity = !isShown
            throw error
        }
    }

    func remove(_ id: String) {
        let wasUnread = inbox.contains { $0.id == id && $0.isUnread }
        let wasRequest = requests.contains { $0.id == id }
        inbox.removeAll { $0.id == id }
        requests.removeAll { $0.id == id }
        setCounts(max(0, unread - (wasUnread ? 1 : 0)), max(0, requestCount - (wasRequest ? 1 : 0)))
    }

    func markReadLocally(_ id: String) {
        guard let index = inbox.firstIndex(where: { $0.id == id }), inbox[index].isUnread else { return }
        inbox[index].isUnread = false
        setCounts(max(0, unread - 1), requestCount)
    }

    func reset() {
        epoch += 1
        inbox = []
        requests = []
        cursors = [:]
        pendingPerson = nil
        isLoaded = false
        showsActivity = true
        error = nil
        setCounts(0, 0)
    }

    // MARK: - Oznámení

    /// Odesílatel z dat pushe, nebo `nil`, když push není ze zpráv.
    nonisolated static func person(from userInfo: [AnyHashable: Any]) -> ChatPerson? {
        guard userInfo["type"] as? String == "chat", let id = userInfo["user_id"] as? String, !id.isEmpty else { return nil }
        let username = userInfo["username"] as? String ?? ""
        return ChatPerson(id: id, username: username, name: userInfo["user_name"] as? String ?? username)
    }

    // MARK: -

    private func page(_ box: Box, before: Int?) async throws -> ChatList {
        var query = ["box": box.rawValue]
        if let before { query["before"] = String(before) }
        return try await session.send("GET", "chats", query: query)
    }

    private func apply(_ page: ChatList, to box: Box, replaces: Bool) {
        let merged = replaces ? page.conversations : Self.merge(conversations(box), page: page.conversations, hasMore: page.nextCursor != nil)
        if merged != conversations(box) { set(merged, box) }
        if merged.count == page.conversations.count { cursors[box] = page.nextCursor }
    }

    /// Čerstvá první stránka jde nahoru, starší načtené řádky pod ní zůstanou.
    nonisolated static func merge(_ current: [ChatConversation], page: [ChatConversation], hasMore: Bool) -> [ChatConversation] {
        guard hasMore, let oldest = page.last?.updatedAt else { return page }
        let ids = Set(page.map(\.id))
        return page + current.filter { !ids.contains($0.id) && $0.updatedAt <= oldest }
    }

    private func set(_ conversations: [ChatConversation], _ box: Box) {
        if box == .inbox { inbox = conversations } else { requests = conversations }
    }

    private func setCounts(_ unread: Int, _ requests: Int) {
        if self.unread != unread { self.unread = unread }
        if requestCount != requests { requestCount = requests }
        UNUserNotificationCenter.current().setBadgeCount(unread) { _ in }
    }
}
