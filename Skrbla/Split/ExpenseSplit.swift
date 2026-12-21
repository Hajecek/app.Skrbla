//
//  ExpenseSplit.swift
//  Skrbla
//
//  Rozdělení transakce mezi víc lidí. Částka se mění až s potvrzením podílu.
//

import Foundation

enum SplitState: String, Codable {
    case pending, accepted, declined
    /// Autor žádost smazal.
    case cancelled

    init(from decoder: Decoder) throws {
        self = SplitState(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .pending
    }

    var title: String {
        switch self {
        case .pending: return "Čeká"
        case .accepted: return "Potvrzeno"
        case .declined: return "Odmítnuto"
        case .cancelled: return "Zrušeno"
        }
    }
}

struct SplitShare: Codable, Equatable, Identifiable {
    var person: ChatPerson
    var amount: Double
    var state: SplitState

    var id: String { person.id }
}

struct ExpenseSplit: Codable, Equatable {
    /// Id rozdělení na serveru.
    var id: String
    /// Celá částka před rozdělením.
    var total: Double
    /// U cizího rozdělení prázdné, ostatní lidi neznám.
    var shares: [SplitShare] = []
    /// Kdo rozdělil. `nil` = já.
    var owner: ChatPerson?

    var pendingCount: Int { shares.count { $0.state == .pending } }
    var acceptedCount: Int { shares.count { $0.state == .accepted } }
    /// Všichni odmítli nebo jsem žádosti smazal.
    var isOver: Bool { owner == nil && pendingCount == 0 && acceptedCount == 0 }

    /// Jeden řádek pod transakci.
    var summary: String {
        if let owner { return "Split · \(owner.name)" }
        if pendingCount > 0 { return "Split · potvrdili \(acceptedCount) z \(pendingCount + acceptedCount)" }
        return isOver ? "Split · nikdo nepotvrdil" : "Split · potvrzeno"
    }

    static func rounded(_ value: Double) -> Double { (value * 100).rounded() / 100 }
}

extension Expense {
    /// Znovu jde rozdělit, až když z předchozího rozdělení nic nezbylo.
    var canSplit: Bool { amount >= 1 && (split == nil || split?.isOver == true) }

    /// Převezme stav podílů ze serveru. Odečítá jen nově potvrzené, ručně upravená částka tak zůstane.
    func applying(_ shares: [SplitShare]) -> Expense {
        guard var split, split.owner == nil else { return self }
        var result = self
        for share in shares {
            guard let index = split.shares.firstIndex(where: { $0.id == share.id }) else { continue }
            if share.state == .accepted, split.shares[index].state != .accepted {
                result.amount = max(0, ExpenseSplit.rounded(result.amount - split.shares[index].amount))
            }
            split.shares[index].state = share.state
        }
        result.split = split
        return result
    }
}
