//
//  WidgetSummary.swift
//  Skrbla
//
//  Souhrn, který aplikace předává widgetu přes App Group. Soubor patří do obou targetů.
//  Widget sám nic nepočítá: čísla na další dny dostane připravená, takže po půlnoci
//  ukáže nový limit i bez otevření aplikace.
//

import Foundation

struct WidgetSummary: Codable, Equatable {
    struct Day: Codable, Equatable {
        /// Začátek dne, od kterého čísla platí.
        var start: Date
        var spent: Double
        /// Nil bez nastaveného rozpočtu.
        var limit: Double?
        var monthSpent: Double
    }

    var monthlyBudget: Double
    /// Po sobě jdoucí dny od dneška.
    var days: [Day]
    /// Konec posledního dne. Potom už čísla neplatí.
    var end: Date

    /// Den, do kterého `date` spadá; nil, když pro něj souhrn nemá čísla.
    func day(at date: Date) -> Day? {
        guard date < end else { return nil }
        return days.last { $0.start <= date }
    }

    /// Okamžiky, kdy se má widget překreslit: hned a pak každou půlnoc až do konce souhrnu.
    func refreshDates(from now: Date) -> [Date] {
        [now] + (days.map(\.start) + [end]).filter { $0 > now }
    }
}

extension WidgetSummary {
    static let widgetKind = "SkrblaWidget"
    static let appGroup = "group.com.hajecek.Skrbla"
    private static let key = "widget.summary"

    static var sharedDefaults: UserDefaults? { UserDefaults(suiteName: appGroup) }

    static func load(from defaults: UserDefaults? = sharedDefaults) -> WidgetSummary? {
        guard let data = defaults?.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(WidgetSummary.self, from: data)
    }

    /// Nil souhrn smaže, třeba po odhlášení.
    static func save(_ summary: WidgetSummary?, to defaults: UserDefaults? = sharedDefaults) {
        guard let summary, let data = try? JSONEncoder().encode(summary) else {
            defaults?.removeObject(forKey: key)
            return
        }
        defaults?.set(data, forKey: key)
    }
}
