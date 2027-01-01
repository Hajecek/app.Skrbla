//
//  ChatModels.swift
//  Skrbla
//
//  Zprávy mezi lidmi, stejné tvary jako `ChatService` na serveru.
//

import Foundation

enum ChatKind: String, Decodable {
    case text, photo, video, voice, split
    /// Druh z novějšího serveru, ukáže se jen text.
    case unknown

    init(from decoder: Decoder) throws {
        self = ChatKind(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .unknown
    }

    var title: String? {
        switch self {
        case .text: return nil
        case .photo: return "Fotka"
        case .video: return "Video"
        case .voice: return "Hlasová zpráva"
        case .split: return "Rozdělení"
        case .unknown: return "Zpráva z novější verze aplikace"
        }
    }

    /// Jeden řádek do seznamu, citace a pro VoiceOver.
    func summary(_ body: String) -> String {
        [title, body.isEmpty ? nil : body.replacingOccurrences(of: "\n", with: " ")].compactMap { $0 }.joined(separator: ": ")
    }
}

/// Údaje přílohy. Soubor se stahuje zvlášť, viz `ChatMediaCache`.
struct ChatAttachment: Decodable, Equatable {
    var width: Int?
    var height: Int?
    var durationMs: Int?
    /// Hlasitost po sloupcích, 0 až 100.
    var waveform: [Int] = []
}

/// Zpráva, na kterou jiná odpovídá.
struct ChatQuote: Decodable, Equatable {
    var id: String
    var isMine: Bool
    var kind: ChatKind
    var body: String
    var isDeleted: Bool

    var summary: String { isDeleted ? "Zpráva byla smazána" : kind.summary(body) }
}

struct ChatMessage: Decodable, Identifiable, Equatable {
    var id: String
    /// Rostoucí pořadí zprávy na serveru.
    var cursor: Int
    /// Id od pisatele, opakované odeslání díky němu nevytvoří duplikát.
    var clientId: String
    var isMine: Bool
    var kind: ChatKind = .text
    /// U přílohy popisek, může být prázdný.
    var body: String
    var media: ChatAttachment?
    var replyTo: ChatQuote?
    /// Podíl z rozdělené transakce.
    var split: ChatSplit?
    /// Varování od SAI.
    var caution: ChatCaution?
    var isDeleted: Bool
    var createdAt: Date

    var summary: String { isDeleted ? "Zpráva byla smazána" : kind.summary(body) }
    var quote: ChatQuote { ChatQuote(id: id, isMine: isMine, kind: kind, body: body, isDeleted: isDeleted) }
}

struct ChatConversation: Decodable, Identifiable, Equatable {
    var id: String
    var other: ChatPerson
    var isRequest: Bool
    var isOutgoingRequest: Bool
    var lastMessage: ChatMessage?
    var isUnread: Bool
    var isMuted: Bool
    var otherReadCursor: Int
    var otherDeliveredCursor: Int
    /// Druhý má aplikaci právě otevřenou.
    var isActive: Bool
    /// `nil`, když aktivitu někdo z nás neukazuje nebo je starší než týden.
    var lastActiveAt: Date?
    var isTyping: Bool
    var updatedAt: Date
}

struct ChatList: Decodable {
    var conversations: [ChatConversation]
    var nextCursor: Int?
    var showsActivity: Bool
    var unread: Int
    var requests: Int
}

struct ChatCounts: Decodable {
    var unread: Int
    var requests: Int
}

struct ChatPeople: Decodable {
    var people: [ChatPerson]
}

struct ChatPage: Decodable {
    var conversation: ChatConversation
    var messages: [ChatMessage]
    /// Nedávno smazané zprávy, i ty starší než kurzor.
    var deleted: [String]
    /// Současný stav podílů v konverzaci, i u starších zpráv.
    var splits: [ChatSplitState]?
    var hasMore: Bool
}

struct ChatSplitState: Decodable {
    var messageId: String
    var split: ChatSplit
}

struct ChatWith: Decodable {
    var conversation: ChatConversation?
    var canMessage: Bool
    var reason: String?
}

struct ChatSent: Decodable {
    var conversation: ChatConversation
    var message: ChatMessage
}

/// Podíl ve zprávě v chatu.
struct ChatSplit: Decodable, Equatable {
    var id: String
    var kind: String
    var title: String
    var category: String
    var total: Double
    var amount: Double
    var state: SplitState
    var occurredAt: Date

    /// Moje transakce z potvrzeného podílu. Id má podle zprávy, dvakrát se nezapíše.
    func expense(messageID: String, from owner: ChatPerson) -> Expense {
        Expense(
            id: UUID(uuidString: messageID) ?? UUID(), title: title, amount: amount,
            category: ExpenseCategory(rawValue: category) ?? .other, kind: kind == "income" ? .income : .expense,
            date: occurredAt, split: ExpenseSplit(id: id, total: total, owner: owner)
        )
    }
}

enum ChatReportReason: String, CaseIterable, Identifiable {
    case spam, scam, abuse, other

    var id: String { rawValue }

    var title: String {
        switch self {
        case .spam: return "Spam"
        case .scam: return "Podvod nebo vylákání peněz"
        case .abuse: return "Urážky nebo obtěžování"
        case .other: return "Něco jiného"
        }
    }
}

enum ChatDate {
    private static func format(_ date: Date, _ pattern: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "cs_CZ")
        formatter.dateFormat = pattern
        return formatter.string(from: date)
    }

    static func day(_ date: Date, now: Date = Date(), calendar: Calendar = .current) -> String {
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: now)).day ?? 0
        switch days {
        case ...0: return "Dnes"
        case 1: return "Včera"
        case 2...6: return format(date, "EEEE").capitalized(with: Locale(identifier: "cs_CZ"))
        default:
            let sameYear = calendar.isDate(date, equalTo: now, toGranularity: .year)
            return format(date, sameYear ? "d. M." : "d. M. yyyy")
        }
    }

    /// Kdy byl člověk naposledy v aplikaci, třeba „Aktivní před 12 min“.
    static func lastActive(_ date: Date, now: Date = Date(), calendar: Calendar = .current) -> String {
        let seconds = Int(now.timeIntervalSince(date))
        if seconds < 60 { return "Aktivní před chvílí" }
        if seconds < 3600 { return "Aktivní před \(seconds / 60) min" }
        if seconds < 86_400 { return "Aktivní před \(seconds / 3600) h" }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: now)).day ?? 0
        return days <= 1 ? "Aktivní včera" : "Aktivní před \(days) dny"
    }

    /// Délka videa a hlasovky, třeba 0:07.
    static func duration(_ milliseconds: Int) -> String {
        let seconds = max(0, milliseconds / 1000)
        return "\(seconds / 60):" + String(format: "%02d", seconds % 60)
    }

    static func time(_ date: Date) -> String { format(date, "H:mm") }

    /// Dnes jen čas, jinak den.
    static func short(_ date: Date, now: Date = Date()) -> String {
        Calendar.current.isDate(date, inSameDayAs: now) ? time(date) : day(date, now: now)
    }

    /// Oddělovač nad zprávou: nový den nebo pauza delší než hodina.
    static func separator(before date: Date, previous: Date?, now: Date = Date()) -> String? {
        if let previous, Calendar.current.isDate(previous, inSameDayAs: date), date.timeIntervalSince(previous) < 3600 { return nil }
        return "\(day(date, now: now)) \(time(date))"
    }
}
