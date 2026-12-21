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
    /// Došel celý měsíční rozpočet.
    case broke
    case asleep
    case noBudget
    /// Widget nemá čísla.
    case away

    init(day: WidgetSummary.Day?, monthlyBudget: Double, date: Date) {
        guard let day else { self = .away; return }
        guard let limit = day.limit else { self = .noBudget; return }
        let hour = AnalyticsPeriod.calendar.component(.hour, from: date)
        if day.monthSpent >= monthlyBudget {
            self = .broke
        } else if day.isOver {
            self = .over
        } else if hour >= 22 || hour < 6 {
            self = .asleep
        } else if day.spent == 0 {
            self = .fresh
        } else {
            let share = limit > 0 ? day.spent / limit : 1
            self = share >= 0.8 ? .nervous : share >= 0.5 ? .careful : .chill
        }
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
        case .noBudget: ["Nastav mi rozpočet", "Kolik smíme utratit?", "Jaký máme plán?"]
        case .away: ["Chybí mi čísla", "Dlouho jsme se neviděli", "Ukaž mi čísla"]
        }
    }

    /// Hláška se během dne střídá po dvou hodinách.
    func line(at date: Date) -> String {
        lines[AnalyticsPeriod.calendar.component(.hour, from: date) / 2 % lines.count]
    }
}
