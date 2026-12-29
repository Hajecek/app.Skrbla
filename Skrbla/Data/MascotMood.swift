//
//  MascotMood.swift
//  Skrbla
//
//  Nálada maskota ve widgetu podle dnešní útraty. Soubor patří do obou targetů.
//

import Foundation

enum MascotMood: String, CaseIterable {
    /// Dnes se ještě neutrácelo.
    case fresh
    case chill
    /// Přes půlku limitu.
    case careful
    /// Limit skoro došel.
    case nervous
    case over
    /// Došel celý měsíční rozpočet, ale dnes se limit nepřekročil.
    case broke
    case asleep
    /// Bez rozpočtu není limit. Maskot sedí a čeká, až ho někdo vyplní, i v noci.
    case noBudget
    /// Widget nemá čísla.
    case away

    init(day: WidgetSummary.Day?, monthlyBudget: Double, date: Date) {
        guard let day else { self = .away; return }
        guard let limit = day.limit else { self = .noBudget; return }
        let hour = AnalyticsPeriod.calendar.component(.hour, from: date)
        let mood = Self.awake(spent: day.spent, limit: limit, isBroke: day.monthSpent >= monthlyBudget)
        let isNight = hour >= 22 || hour < 6
        self = isNight && mood != .broke && mood != .over ? .asleep : mood
    }

    /// Nálada bez ohledu na hodinu. Živá aktivita reaguje na právě zapsaný výdaj, i v noci tedy vzhůru.
    static func awake(spent: Double, limit: Double, isBroke: Bool) -> MascotMood {
        // Dnešní překročení je naléhavější než prázdný měsíc.
        if spent > limit { return .over }
        if isBroke { return .broke }
        if spent == 0 { return .fresh }
        let share = limit > 0 ? spent / limit : 1
        return share >= 0.8 ? .nervous : share >= 0.5 ? .careful : .chill
    }

    private var lines: [String] {
        switch self {
        case .fresh: ["Čistý štít!", "Dnes ani koruna", "Peněženka odpočívá"]
        case .chill: ["Pohoda, klídek", "Takhle se mi to líbí", "Máme to pod palcem"]
        case .careful: ["Zbytek si pohlídám", "Půlka je pryč", "Opatrně s tím"]
        case .nervous: ["Už jen drobné!", "Začínám se potit", "Fakt to potřebuješ?"]
        case .over: ["Kdo to utratil?!", "Zavři tu peněženku!", "Hoří nám limit!"]
        case .broke: ["Zbyl nám jen mol", "Rozpočet je pryč", "Přežijeme to?"]
        case .asleep: ["Dobrou noc", "Obchody spí taky", "Zzz…"]
        case .noBudget: ["Čekám na rozpočet…", "Vyplníš mi rozpočet?", "Pořád tu sedím…"]
        case .away: ["Chybí mi čísla", "Dlouho jsme se neviděli", "Ukaž mi čísla"]
        }
    }

    /// Bez výplaty není z čeho počítat. Maskot sedí stejně jako bez rozpočtu, jen se ptá na něco jiného.
    private static let paydayLines = ["Přišla výplata?", "Vyhlížím výplatu…", "Tak co, už cinkla?"]

    /// Hláška po ťuknutí.
    var pokedLine: String { self == .noBudget ? "Radši vyplň rozpočet…" : "Hihi, to lechtá!" }

    /// Hláška se během dne střídá po dvou hodinách.
    func line(at date: Date, awaitsPayday: Bool = false) -> String {
        let lines = awaitsPayday ? Self.paydayLines : lines
        return lines[AnalyticsPeriod.calendar.component(.hour, from: date) / 2 % lines.count]
    }
}
