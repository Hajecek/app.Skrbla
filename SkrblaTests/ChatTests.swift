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

    // MARK: - SAI

    private func decode(caution: String) throws -> ChatMessage {
        try ServerSession.decode(ChatMessage.self, Data("""
        {"id":"m","cursor":1,"client_id":"a1","is_mine":false,"kind":"photo","body":"","media":null,"reply_to":null,
        "split":null,"caution":\(caution),"is_deleted":false,"created_at":"2026-12-21T20:15:42Z"}
        """.utf8))
    }

    @Test func decodesCautions() throws {
        let scam = try decode(caution: #"{"kind":"scam","text":"Pozor."}"#)
        #expect(scam.caution == ChatCaution(kind: .scam, text: "Pozor."))
        // Novější server smí přidat další druhy.
        let new = try decode(caution: #"{"kind":"neznámý","text":"Nové."}"#)
        #expect(new.caution == ChatCaution(kind: .unknown, text: "Nové."))
        #expect(try decode(caution: "null").caution == nil)
    }

    @Test func checkingStartsWhenUploadEnds() {
        var item = ChatModel.Item(message: message(.max, isMine: true), status: .sending, progress: 0.6)
        #expect(!item.isChecking)
        item.progress = 1
        #expect(ChatModel.delivery(of: item, delivered: 0, read: 0) == .checking)
        item.status = .failed
        #expect(!item.isChecking)
    }

    @Test func deletedMessageLosesCaution() {
        var message = message(1)
        message.caution = ChatCaution(kind: .link, text: "Pozor.")
        #expect(ChatModel.removing(["m1"], from: ChatModel.merge([], [message]))[0].message.caution == nil)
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

@MainActor
struct SplitTests {
    private let bara = ChatPerson(id: "b", username: "bara", name: "Bára")
    private let cyril = ChatPerson(id: "c", username: "cyril", name: "Cyril")

    private func expense(_ states: [SplitState]) -> Expense {
        let shares = zip([bara, cyril], states).map { SplitShare(person: $0, amount: 400, state: $1) }
        return Expense(title: "Večeře", amount: 1200, split: ExpenseSplit(id: "s", total: 1200, shares: shares))
    }

    private func answers(_ states: [SplitState]) -> [SplitShare] { expense(states).split?.shares ?? [] }

    private func amounts(_ total: Double, _ friends: String...) -> SplitAmounts {
        var amounts = SplitAmounts(total: total)
        amounts.setFriends(friends)
        return amounts
    }

    private func sum(_ amounts: SplitAmounts) -> Int { amounts.cents(SplitAmounts.me) + amounts.requested }

    @Test func remainderStaysWithMe() {
        let split = amounts(100, "a", "b")
        #expect(split.cents("a") == 3333 && split.cents(SplitAmounts.me) == 3334)
    }

    @Test func othersCoverAdjustedShare() {
        var split = amounts(1200, "a", "b")
        split.set("a", to: 20_000)
        #expect(split.cents("a") == 20_000 && split.cents("b") == 50_000 && split.cents(SplitAmounts.me) == 50_000)
        // Druhá úprava první nechá být, dorovnám to já.
        split.set("b", to: 70_000)
        #expect(split.cents("a") == 20_000 && split.cents(SplitAmounts.me) == 30_000)
        // Nastavení jsou všichni, uvolní se nejdéle nastavený.
        split.set(SplitAmounts.me, to: 10_000)
        #expect(split.cents("a") == 40_000 && split.cents("b") == 70_000)
        split.reset()
        #expect(split.isEqual && split.cents("a") == 40_000)
    }

    @Test func adjustedSharesAlwaysAddUp() {
        for total in [1, 7.77, 89, 1200, 99_999.99] {
            for count in 1...SplitLayout.maxFriends {
                var split = SplitAmounts(total: total)
                split.setFriends((0..<count).map(String.init))
                for id in split.friends + [SplitAmounts.me] + split.friends.reversed() {
                    for value in [0, split.total / 3, split.total * 2] {
                        split.set(id, to: value)
                        #expect(sum(split) == split.total)
                        #expect(split.friends.allSatisfy { split.cents($0) > 0 } && split.cents(SplitAmounts.me) >= 0)
                    }
                }
            }
        }
    }

    @Test func addingFriendKeepsAdjustedShareWhenItFits() {
        var split = amounts(1200, "a")
        split.set("a", to: 30_000)
        split.setFriends(["a", "b"])
        #expect(split.cents("a") == 30_000 && split.cents("b") == 45_000)
        split.setFriends(["b"])
        #expect(split.isEqual && split.cents("b") == 60_000)
        split.set("b", to: 120_000)
        #expect(split.cents(SplitAmounts.me) == 0)
        split.setFriends(["b", "c"])
        #expect(split.isEqual && sum(split) == split.total)
    }

    @Test func amountDropsWithEachConfirmation() {
        let one = expense([.pending, .pending]).applying(answers([.accepted, .pending]))
        #expect(one.amount == 800 && one.split?.pendingCount == 1)
        // Stejná odpověď podruhé už nic neodečte.
        #expect(one.applying(answers([.accepted, .pending])) == one)
        let both = one.applying(answers([.accepted, .accepted]))
        #expect(both.amount == 400 && both.split?.total == 1200)
    }

    @Test func declinedShareStaysWithMe() {
        let declined = expense([.pending, .pending]).applying(answers([.declined, .cancelled]))
        #expect(declined.amount == 1200)
        #expect(declined.split?.isOver == true && declined.canSplit)
        #expect(!expense([.pending]).canSplit)
    }

    @Test func manualEditSurvivesConfirmation() {
        var edited = expense([.pending, .pending])
        edited.amount = 1300
        #expect(edited.applying(answers([.accepted, .pending])).amount == 900)
    }

    @Test func splitSurvivesStorageAndBadDataDoesNotLoseExpense() throws {
        let original = expense([.accepted, .pending])
        let data = try JSONEncoder().encode(original)
        #expect(try JSONDecoder().decode(Expense.self, from: data) == original)
        let broken = String(decoding: data, as: UTF8.self).replacingOccurrences(of: "\"total\":1200", with: "\"total\":\"x\"")
        let loaded = try JSONDecoder().decode(Expense.self, from: Data(broken.utf8))
        #expect(loaded.split == nil && loaded.amount == 1200)
    }

    @Test func confirmedShareBecomesMyExpense() throws {
        let json = """
        {"id":"s","kind":"income","title":"Prodej kola","category":"Neznámá","total":900,"amount":450.5,"state":"accepted","occurred_at":"2026-12-20T18:00:00Z"}
        """
        let split = try ServerSession.decode(ChatSplit.self, Data(json.utf8))
        let id = "0b5f1c1e-7a37-4a0f-9c0a-3d1f7a1d2c3b"
        let expense = split.expense(messageID: id, from: bara)
        #expect(expense.id == UUID(uuidString: id) && expense.amount == 450.5 && expense.kind == .income)
        #expect(expense.category == .other && expense.split?.owner == bara && !expense.canSplit)
    }

    @Test func openChatUpdatesSplitState() {
        var split = ChatSplit(id: "s", kind: "expense", title: "x", category: "Jídlo", total: 2, amount: 1, state: .pending, occurredAt: .distantPast)
        let message = ChatMessage(id: "m", cursor: 1, clientId: "c", isMine: true, kind: .split, body: "x", split: split, isDeleted: false, createdAt: .distantPast)
        split.state = .accepted
        let items = ChatModel.updating([ChatSplitState(messageId: "m", split: split)], in: ChatModel.merge([], [message]))
        #expect(items[0].message.split?.state == .accepted)
    }

    @Test func rulerCoversWholeRangeAndLandsOnRoundAmounts() {
        for (upper, equal) in [(100, 50), (900, 500), (8_800, 4_450), (119_900, 40_000), (2_499_900, 833_333), (99_999_900, 100)] {
            let scale = SplitScale(range: min(100, equal)...upper, equal: equal)
            #expect(scale.length <= 2_401)
            #expect(scale.cents(at: -20) == scale.range.lowerBound && scale.cents(at: scale.length + 20) == upper)
            #expect(scale.cents(at: scale.x(equal)) == equal)
            #expect(scale.major % scale.minor == 0 && CGFloat(scale.minor) * scale.density >= 8)
            for x in stride(from: CGFloat(0), through: scale.length, by: 7) {
                let cents = scale.cents(at: x)
                #expect(scale.range.contains(cents))
                #expect(cents % scale.unit == 0 || cents == equal || cents == upper || cents == scale.range.lowerBound)
            }
        }
        // Tisícovku jde nastavit na korunu přesně.
        #expect(SplitScale(range: 100...119_900, equal: 40_000).unit == 100)
    }

    @Test func blobsSettleInsidePanel() {
        for count in 0...SplitLayout.maxFriends {
            for (me, first, rest) in [(1.0, 1.0, 1.0), (0, 3, 1), (3, 0.1, 0.1), (0, 0.1, 2)] {
                let weights = count == 0 ? [] : [first] + Array(repeating: rest, count: count - 1)
                let slots = SplitLayout.slots(me: me, friends: weights, center: CGPoint(x: 191, y: SplitLayout.centerY))
                for slot in slots.friends + [slots.me] {
                    #expect(slot.point.x - slot.radius >= 0 && slot.point.x + slot.radius <= 382)
                    #expect(slot.point.y - slot.radius >= 70 && slot.point.y + slot.radius <= SplitLayout.trayY - 25)
                }
            }
        }
    }

    @MainActor @Test func pickedFriendIsSwallowedAndSettles() {
        let engine = SplitEngine()
        engine.start(center: CGPoint(x: 191, y: SplitLayout.centerY), cents: 120_000)
        let begin = Date(timeIntervalSince1970: 0)
        var time = 0.0
        func run(_ seconds: Double) {
            let end = time + seconds
            while time < end {
                _ = engine.frame(at: begin + time)
                time += 1 / 60.0
            }
        }
        run(2)
        #expect(engine.blobs[SplitEngine.me].map { abs($0.radius.value - 80) < 1 } == true)
        var split = amounts(1200, "a")
        engine.arrange(split, origin: CGPoint(x: 80, y: SplitLayout.trayY))
        #expect(engine.blobs["a"]?.isJoining == true)
        run(3)
        #expect(engine.blobs["a"]?.isJoining == false && engine.blobs["a"]?.shownAmount == 600)
        #expect(engine.labelOpacity("a") > 0.95 && engine.labelOpacity(SplitEngine.me) > 0.95)
        split.set("a", to: 100_000)
        engine.arrange(split, origin: nil)
        run(3)
        #expect(engine.blobs["a"]!.radius.value > engine.blobs[SplitEngine.me]!.radius.value + 10)
        #expect(engine.blob(at: engine.blobs["a"]!.point) == "a")
    }
}
