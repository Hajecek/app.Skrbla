//
//  WebPlan.swift
//  Skrbla
//
//  Plán nastavený na webu: výplata, pravidelné platby a spoření už jsou odečtené a zbývá částka na život.
//  Počítá ho server (`App\Plan\Planner::phone`). Telefon ji jen dělí dny a mezi synchronizacemi od ní odečítá nové
//  výdaje, ať číslo sedí hned a platí i bez připojení. Má přednost před měsíčním rozpočtem zadaným v aplikaci.
//

import Foundation

struct WebPlan: Codable, Equatable {
    /// Den příštího příjmu, třeba `2027-01-07`. Do něj musí peníze vydržet.
    var until: String
    /// Výplata měla přijít a na webu ji nikdo nepotvrdil. Kolik jde utratit, teď neví ani web.
    var isDue: Bool
    /// Další období začne až potvrzenou výplatou. Bez známého příjmu naváže samo.
    var confirms: Bool
    /// Peníze na účtech, které do výplaty nemají jiný účel. Chybí, když se čeká na výplatu.
    var open: Double?
    /// Kolik zbývá z rozpočtu období a do kdy platí. Plány z původního průvodce ho nemají.
    var capLeft: Double?
    var capUntil: String?
    /// Od kdy se útrata počítá a kolik jí už bylo.
    var from: String
    var spent: Double
    /// Běžný den celého období.
    var typical: Double?
    /// Účty vedené ručně: výdaj z telefonu ubere peníze hned. S bankou až s její další zprávou.
    var spends: Bool
    /// Výdaje, které z denní částky nejdou: zaplacené pravidelné platby a nákupy z kapsiček.
    var skip: Set<UUID>
    /// Kategorie, které z denní částky jdou.
    var categories: Set<String>
    /// Kolik ze `spent` jsou výdaje z telefonu. Server ho neposílá, doplní se při převzetí plánu.
    var counted: Double?

    func counts(_ expense: Expense) -> Bool {
        expense.kind == .expense && !expense.isExcludedFromAnalytics
            && categories.contains(expense.category.rawValue) && !skip.contains(expense.id)
    }

    /// Útrata z denní částky od začátku období do konce dneška.
    func sum(_ expenses: [Expense], now: Date = Date()) -> Double {
        guard let start = Self.day(from), let end = Self.calendar.date(byAdding: .day, value: 1, to: Self.calendar.startOfDay(for: now))
        else { return 0 }
        return expenses.reduce(0) { $1.date >= start && $1.date < end && counts($1) ? $0 + $1.amount : $0 }
    }

    fileprivate static let calendar = AnalyticsPeriod.calendar

    fileprivate static func day(_ string: String?) -> Date? {
        string.flatMap(FinanceDay.date).map(calendar.startOfDay)
    }
}

extension String {
    /// Velké písmeno na začátku věty, zbytek beze změny.
    var sentenceStart: String { prefix(1).uppercased() + dropFirst() }
}

/// Plán přepočítaný na `now` s výdaji, které jsou právě v telefonu.
struct PlanOutlook {
    /// Všechny výdaje z telefonu, které jdou z denní částky.
    private let entries: [Expense]
    private let plan: WebPlan
    private let until: Date
    private let today: Date
    private let from: Date
    private let capUntil: Date?
    /// Co v telefonu přibylo od chvíle, kdy plán spočítal server.
    private let news: Double

    init(_ plan: WebPlan, expenses: [Expense], now: Date = Date()) {
        self.plan = plan
        today = WebPlan.calendar.startOfDay(for: now)
        until = WebPlan.day(plan.until) ?? .distantPast
        from = WebPlan.day(plan.from) ?? .distantPast
        capUntil = WebPlan.day(plan.capUntil)
        entries = expenses.filter(plan.counts)
        news = plan.sum(expenses, now: now) - (plan.counted ?? 0)
    }

    /// Limit bude, až někdo na webu potvrdí výplatu.
    var awaitsPayday: Bool { awaitsPayday(on: today) }

    func awaitsPayday(on day: Date) -> Bool { plan.isDue || (day >= until && plan.confirms) }

    // MARK: - Do výplaty

    /// Období skončilo a nové server ještě neposlal. Než se ozve, platí běžný den.
    private var isOver: Bool { today >= until }

    /// Do kdy musí peníze vydržet, třeba „do 7. ledna“.
    var deadline: String {
        "do " + (isOver ? Self.next(today) : until).formatted(.dateTime.day().month(.wide).locale(Locale(identifier: "cs_CZ")))
    }

    var daysLeft: Int { isOver ? 1 : Self.days(from: today, to: until) }

    var spent: Double { isOver ? spent(on: today) : plan.spent + news }

    /// Kolik se dá utratit, záporné = tolik chybí na platby a spoření.
    var remaining: Double {
        if isOver { return max((plan.typical ?? 0) - spent(on: today), 0).rounded() }
        let open = (plan.open ?? 0) - (plan.spends ? news : 0)
        guard open >= 0, let perDay = perDay(on: today) else { return open.rounded() }
        // Celé haléře na den jako na webu, jinak by se součet lišil.
        return (Self.floor(perDay * 100) / 100 * Double(daysLeft)).rounded()
    }

    /// Celá částka na období.
    var total: Double { (spent + max(remaining, 0)).rounded(.down) }

    /// Kolik vychází na den, když se započítá i dnešní útrata.
    var daily: Double? {
        isOver && !awaitsPayday ? remaining : perDay(on: today).map(Self.floor)
    }

    // MARK: - Po dnech

    /// Útrata z rozpočtu, jak bude vypadat ten den. S výplatou začíná nové období.
    func periodSpent(on day: Date) -> Double { day < until || day <= today ? spent : 0 }

    func spent(on day: Date) -> Double {
        entries.reduce(0) { WebPlan.calendar.isDate($1.date, inSameDayAs: day) ? $0 + $1.amount : $0 }
    }

    /// Kolik na ten den vycházelo, než se v něm začalo utrácet.
    func limit(on day: Date) -> Double? {
        let back = day > today ? 0 : entries.reduce(0) { $1.date >= day && $1.date < Self.next(today) ? $0 + $1.amount : $0 }
        return perDay(on: day, returning: back).map(Self.floor)
    }

    /// Menší z toho, co drží peníze na účtu a co rozpočet období. Stejný výpočet jako `App\Plan\Engine::now`.
    private func perDay(on day: Date, returning back: Double = 0) -> Double? {
        guard !plan.isDue, let open = plan.open else { return nil }
        guard day < until else { return plan.confirms ? nil : plan.typical }
        // Minulé období už plán nezná.
        guard day >= from else { return plan.typical }
        let money = max(open - (plan.spends ? news - back : 0), 0) / Double(Self.days(from: day, to: until))
        guard let capLeft = plan.capLeft, let capUntil else { return money }
        // S novým měsícem začíná nový rozpočet.
        guard day < capUntil else { return min(money, plan.typical ?? money) }
        return min(money, max(capLeft - news + back, 0) / Double(Self.days(from: day, to: capUntil)))
    }

    private static func days(from day: Date, to end: Date) -> Int {
        max(WebPlan.calendar.dateComponents([.day], from: day, to: end).day ?? 1, 1)
    }

    private static func next(_ day: Date) -> Date {
        WebPlan.calendar.date(byAdding: .day, value: 1, to: day) ?? day
    }

    /// Součty desetinných čísel bývají o chlup vedle, celá částka by se tak zaokrouhlila o korunu níž.
    private static func floor(_ value: Double) -> Double { (value + 0.000_001).rounded(.down) }
}
