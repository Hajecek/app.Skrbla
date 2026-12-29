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
        /// Nil bez nastaveného rozpočtu a při čekání na výplatu.
        var limit: Double?
        /// Útrata z rozpočtu, tedy za měsíc nebo od začátku období plánu.
        var monthSpent: Double
        /// Limit chybí, protože na webu nikdo nepotvrdil výplatu.
        var awaitsPayday: Bool? = nil

        var isOver: Bool { limit.map { spent > $0 } ?? false }
    }

    /// Rozpočet na měsíc nebo na období plánu z webu.
    var monthlyBudget: Double
    /// Po sobě jdoucí dny od začátku týdne.
    var days: [Day]
    /// Konec posledního dne. Potom už čísla neplatí.
    var end: Date

    /// Den, do kterého `date` spadá; nil, když pro něj souhrn nemá čísla.
    func day(at date: Date) -> Day? {
        guard date < end else { return nil }
        return days.last { $0.start <= date }
    }

    /// Dny od pondělí týdne, do kterého `date` spadá. Nil je den bez čísel.
    func week(at date: Date) -> [Day?] {
        let calendar = AnalyticsPeriod.calendar
        let monday = AnalyticsPeriod.containing(date, span: .week).start
        return (0..<7).map { offset in
            let start = calendar.date(byAdding: .day, value: offset, to: monday)
            return days.first { $0.start == start }
        }
    }
}

/// Kdy se má widget překreslit a který snímek pohybu maskota přitom ukázat.
/// Nekonečnou animaci iOS widgetu nedovolí, animuje jen přechod z jednoho snímku do dalšího.
struct WidgetFrame: Equatable {
    var date: Date
    var frame: Int

    static let burst = 9
    /// Hustší snímky iOS přeskakuje.
    private static let burstStep: TimeInterval = 2
    private static let idleStep: TimeInterval = 10 * 60

    /// Po každé změně se maskot chvíli hýbe, pak se do půlnoci občas pohne a další dny čekají na nová data.
    /// Po ťuknutí se začíná rovnou pohybem, ať maskot reaguje hned.
    static func plan(from now: Date, summary: WidgetSummary?, isPoked: Bool = false) -> [WidgetFrame] {
        let first = isPoked ? 1 : 0
        var frames = (first..<burst).map {
            WidgetFrame(date: now.addingTimeInterval(Double($0 - first) * burstStep), frame: $0 % 4)
        }
        guard let summary, let last = frames.last?.date else { return frames }

        let calendar = AnalyticsPeriod.calendar
        let midnight = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) ?? now
        // Celé desetiminuty, aby přesně vyšel i začátek noci.
        var date = Date(timeIntervalSinceReferenceDate:
            (last.timeIntervalSinceReferenceDate / idleStep).rounded(.up) * idleStep)
        if date <= last { date += idleStep }
        var index = 0
        while date < min(midnight, summary.end) {
            // Snímek 2 je mrknutí, se zavřenýma očima by maskot zůstat neměl.
            frames.append(WidgetFrame(date: date, frame: [1, 0, 3, 0][index % 4]))
            date += idleStep
            index += 1
        }
        let later = (summary.days.map(\.start) + [summary.end]).filter { $0 > now && $0 > last }
        return frames + later.map { WidgetFrame(date: $0, frame: 0) }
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
