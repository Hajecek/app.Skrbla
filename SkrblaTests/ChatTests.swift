//
//  ChatTests.swift
//  SkrblaTests
//

import Foundation
import Testing
@testable import Skrbla

@MainActor
struct ChatTests {
    private func message(_ cursor: Int, client: String? = nil, body: String = "x", isMine: Bool = false) -> ChatMessage {
        ChatMessage(id: "m\(cursor)", cursor: cursor, clientId: client ?? "c\(cursor)", isMine: isMine, body: body, isDeleted: false, createdAt: Date(timeIntervalSince1970: 0))
    }

    private func conversation(_ id: String, at time: TimeInterval) -> ChatConversation {
        ChatConversation(
            id: id, other: ChatPerson(id: "p\(id)", username: id, name: id), isRequest: false, isOutgoingRequest: false,
            lastMessage: nil, isUnread: false, isMuted: false, otherReadCursor: 0, otherDeliveredCursor: 0,
            isActive: false, isTyping: false, updatedAt: Date(timeIntervalSince1970: time)
        )
    }

    @Test func decodesServerPage() throws {
        let json = """
        {"conversation":{"id":"k","other":{"id":"p","username":"tomas","name":"Tomáš","avatar_url":null},"is_request":true,
        "is_outgoing_request":true,"last_message":null,"is_unread":false,"is_muted":false,"other_read_cursor":0,"other_delivered_cursor":0,"is_active":true,"last_active_at":"2026-12-21T20:15:42Z","is_typing":true,"updated_at":"2026-12-21T20:15:42Z"},
        "messages":[{"id":"m","cursor":1,"client_id":"a1","is_mine":true,"kind":"text","body":"Ahoj ☕️","media":null,
        "reply_to":{"id":"v","is_mine":false,"kind":"voice","body":"","is_deleted":false},"is_deleted":false,"created_at":"2026-12-21T20:15:42Z"},
        {"id":"n","cursor":2,"client_id":"a2","is_mine":false,"kind":"video","body":"","media":{"width":720,"height":1280,"duration_ms":8000,"waveform":[]},
        "reply_to":null,"is_deleted":false,"created_at":"2026-12-21T20:15:43Z"},
        {"id":"o","cursor":3,"client_id":"a3","is_mine":false,"kind":"sticker","body":"","media":null,"reply_to":null,"is_deleted":false,"created_at":"2026-12-21T20:15:44Z"}],
        "deleted":["z"],"has_more":false}
        """
        let page = try ServerSession.decode(ChatPage.self, Data(json.utf8))
        #expect(page.conversation.other.username == "tomas")
        #expect(page.messages.first?.clientId == "a1")
        #expect(page.messages[0].replyTo?.summary == "Hlasová zpráva")
        #expect(page.messages[1].media?.durationMs == 8000)
        #expect(page.messages[2].kind == .unknown)
        #expect(page.deleted == ["z"])
    }

    @Test func serverMessageReplacesSendingOne() {
        let sending = ChatModel.Item(message: message(.max, client: "a", isMine: true), status: .sending)
        let failed = ChatModel.Item(message: message(.max, client: "b", isMine: true), status: .failed)
        let items = ChatModel.merge([sending, failed], [message(7), message(5, client: "a", isMine: true)])
        #expect(items.map(\.id) == ["a", "c7", "b"])
        #expect(items.map(\.status) == [.sent, .sent, .failed])
    }

    @Test func deletedMessageStaysDeleted() {
        let items = ChatModel.removing(["m1"], from: ChatModel.merge([], [message(1, body: "tajné"), message(2)]))
        #expect(items[0].message.isDeleted && items[0].message.body.isEmpty)
        #expect(!items[1].message.isDeleted)
        let late = ChatModel.merge(items, [message(1, body: "tajné")])
        #expect(late[0].message.isDeleted)
    }

    @Test func deletedMessageDisappearsFromQuotes() {
        var reply = message(2)
        reply.replyTo = message(1, body: "tajné").quote
        let items = ChatModel.removing(["m1"], from: ChatModel.merge([], [reply]))
        #expect(items[0].message.replyTo?.isDeleted == true)
        #expect(items[0].message.replyTo?.body.isEmpty == true)
        #expect(!items[0].message.isDeleted)
    }

    @Test func deliveryFollowsCursors() {
        func delivery(_ message: ChatMessage, _ status: ChatModel.Item.Status = .sent) -> ChatModel.Delivery? {
            ChatModel.delivery(of: ChatModel.Item(message: message, status: status), delivered: 4, read: 2)
        }
        #expect(delivery(message(2, isMine: true)) == .read)
        #expect(delivery(message(4, isMine: true)) == .delivered)
        #expect(delivery(message(5, isMine: true)) == .sent)
        #expect(delivery(message(.max, isMine: true), .sending) == .sending)
        #expect(delivery(message(.max, isMine: true), .failed) == nil)
        #expect(delivery(message(1)) == nil)
    }

    @Test func lastActiveText() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let now = Date(timeIntervalSince1970: 1_800_014_400) // 12:00 UTC
        func text(_ ago: TimeInterval) -> String { ChatDate.lastActive(now.addingTimeInterval(-ago), now: now, calendar: calendar) }
        // Hodiny telefonu můžou jít oproti serveru pozadu.
        #expect(text(-30) == "Aktivní před chvílí")
        #expect(text(12 * 60) == "Aktivní před 12 min")
        #expect(text(3 * 3600) == "Aktivní před 3 h")
        #expect(text(25 * 3600) == "Aktivní včera")
        #expect(text(4 * 86_400) == "Aktivní před 4 dny")
    }

    @Test func voiceWaveformSeparatesSpeechFromSilence() {
        let samples = Array(repeating: CGFloat(-50), count: 100) + Array(repeating: CGFloat(-15), count: 100)
        let bars = ChatVoiceRecorder.waveform(samples)
        #expect(bars.count == ChatVoiceRecorder.bars)
        #expect(bars.first == 0 && bars.last == 100)
        #expect(ChatDate.duration(67_400) == "1:07")
    }

    @Test func refreshKeepsOlderPages() {
        let current = [conversation("a", at: 30), conversation("b", at: 20), conversation("c", at: 10)]
        let page = [conversation("b", at: 40), conversation("a", at: 30)]
        #expect(ChatStore.merge(current, page: page, hasMore: true).map(\.id) == ["b", "a", "c"])
        #expect(ChatStore.merge(current, page: page, hasMore: false).map(\.id) == ["b", "a"])
    }

    @Test func readsSenderFromPush() {
        let person = ChatStore.person(from: ["type": "chat", "user_id": "p", "user_name": "Petra", "username": "petra"])
        #expect(person == ChatPerson(id: "p", username: "petra", name: "Petra"))
        #expect(ChatStore.person(from: ["type": "budget"]) == nil)
    }

    @Test func separatesDaysAndPauses() {
        let now = Date()
        #expect(ChatDate.separator(before: now, previous: nil, now: now)?.hasPrefix("Dnes") == true)
        #expect(ChatDate.separator(before: now, previous: now.addingTimeInterval(-1), now: now) == nil)
        #expect(ChatDate.separator(before: now, previous: now.addingTimeInterval(-90_000), now: now) != nil)
        #expect(ChatDate.day(now.addingTimeInterval(-86_400), now: now) == "Včera")
    }
}
