//
//  SplitAmounts.swift
//  Skrbla
//
//  Kdo kolik zaplatí. Ručně nastavené podíly drží, zbytek se dělí rovným dílem.
//

import Foundation

/// Počítá v haléřích, součet vždycky přesně sedí na celou částku.
struct SplitAmounts: Equatable {
    static let me = "me"

    private struct Fixed: Equatable {
        var id: String
        var cents: Int
    }

    let total: Int
    private(set) var friends: [String] = []
    /// Od nejdéle nastaveného.
    private var fixed: [Fixed] = []

    init(total: Double) { self.total = Int((total * 100).rounded()) }

    private var people: [String] { [Self.me] + friends }
    /// Každý kamarád dá aspoň korunu, u drobných rovný díl.
    private var friendMinimum: Int { min(100, equal) }

    /// Rovný díl.
    var equal: Int { total / (friends.count + 1) }
    var isEqual: Bool { fixed.isEmpty }
    var requested: Int { friends.reduce(0) { $0 + cents($1) } }
    /// Na každého musí vyjít aspoň haléř.
    var canAddFriend: Bool { total / (friends.count + 2) > 0 }

    func cents(_ id: String) -> Int {
        if let own = fixed.first(where: { $0.id == id }) { return own.cents }
        let floating = people.filter { person in !fixed.contains { $0.id == person } }
        guard floating.contains(id) else { return 0 }
        let rest = total - fixed.reduce(0) { $0 + $1.cents }
        // Haléře po dělení zůstávají mně.
        return rest / floating.count + (floating.first == id ? rest % floating.count : 0)
    }

    /// Podíl vůči rovnému dílu, 1 = stejně jako ostatní.
    func weight(_ id: String) -> Double { equal > 0 ? Double(cents(id)) / Double(equal) : 1 }

    func range(_ id: String) -> ClosedRange<Int> {
        let others = held(besides: id)
        let floating = people.filter { person in person != id && !others.contains { $0.id == person } }
        let reserved = floating == [Self.me] ? 0 : floating.count * friendMinimum
        let low = id == Self.me ? 0 : friendMinimum
        return low...max(low, total - others.reduce(0) { $0 + $1.cents } - reserved)
    }

    mutating func set(_ id: String, to cents: Int) {
        guard people.contains(id), !friends.isEmpty else { return }
        let range = range(id)
        fixed = held(besides: id) + [Fixed(id: id, cents: min(max(cents, range.lowerBound), range.upperBound))]
    }

    mutating func setFriends(_ ids: [String]) {
        friends = ids
        let present = people
        fixed.removeAll { !present.contains($0.id) }
        if fixed.count == people.count { fixed.removeFirst() }
        // Na nově přidaného by z ručních podílů nic nezbylo.
        if friends.isEmpty || friends.contains(where: { cents($0) < friendMinimum }) { fixed = [] }
    }

    mutating func reset() { fixed = [] }

    /// Někdo musí rozdíl dorovnat. Když jsou nastavení všichni, je to ten nejdéle nastavený.
    private func held(besides id: String) -> [Fixed] {
        let others = fixed.filter { $0.id != id }
        return others.count == people.count - 1 ? Array(others.dropFirst()) : others
    }
}
