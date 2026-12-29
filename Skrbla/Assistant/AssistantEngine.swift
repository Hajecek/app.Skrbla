//
//  AssistantEngine.swift
//  Skrbla
//
//  Odpovědi asistenta. Počítají se přímo v telefonu z uložených záznamů,
//  nic se nikam neposílá. Otázku rozpozná podle klíčových slov.
//

import Foundation

struct AssistantEngine {
    var expenses: [Expense]
    var subscriptions: [SubscriptionItem]
    var monthlyBudget: Double
    var webPlan: WebPlan?
    var now = Date()

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.firstWeekday = 2
        return calendar
    }

    /// Text odpovědi, u přehledu kategorií i data pro kartu.
    struct Reply: Equatable {
        let text: String
        let breakdown: AssistantBreakdown?

        init(_ text: String, breakdown: AssistantBreakdown? = nil) {
            self.text = text
            self.breakdown = breakdown
        }
    }

    func answer(to question: String) -> String { reply(to: question).text }

    func reply(to question: String) -> Reply {
        let text = Self.fold(question)
        func has(_ stems: String...) -> Bool { stems.contains { text.contains($0) } }
        let period = period(in: text)

        if has("pridat", "pridam", "zapsat", "zapis", "zadat", "novy vydaj", "novy prijem") { return Reply(Self.howToAdd) }
        if has("predplat") {
            return Reply(has("kdy", "nejbliz", "pristi") ? nextBillingAnswer : subscriptionsAnswer)
        }
        if has("rozpoc", "zbyv", "zbyde", "jeste utratit", "muzu utratit") { return Reply(budgetAnswer) }
        if has("srovn", "porovn", "oproti", "nez minul") { return Reply(comparisonAnswer) }
        if has("usetr", "setrit") { return Reply(savingAnswer) }
        if let category = category(in: text) { return Reply(categoryAnswer(category, period)) }
        if has("prijem", "prijm", "vydelal", "vyplat") { return Reply(incomeAnswer(period)) }
        if has("nejvetsi", "nejdraz") { return Reply(largestAnswer(period)) }
        if has("za co", "nejvic", "kategori") { return topCategoriesReply(period) }
        if has("utrat", "utrac", "vydaj", "kolik") { return Reply(spentAnswer(period)) }
        return Reply(Self.fallback)
    }

    static let howToAdd = "Klepni na plus vedle pole pro zprávu a vyber výdaj nebo příjem. "
        + "Stejně funguje i plus ve spodní liště."

    static let fallback = "Tomuhle zatím nerozumím. Umím odpovědět na otázky o tvých výdajích, příjmech, "
        + "rozpočtu a předplatných. Zkus třeba „Kolik jsem utratil za jídlo minulý měsíc?“"

    // MARK: - Období

    private struct Period {
        let label: String
        let interval: DateInterval
    }

    private func period(in text: String) -> Period {
        let words = text.split { !$0.isLetter }
        let isPrevious = text.contains("minul")

        if words.contains("vcera") { return period(.day, offset: -1, label: "včera") }
        if words.contains("dnes") || words.contains("dneska") { return period(.day, offset: 0, label: "dnes") }
        if text.contains("tyden") || text.contains("tydnu") {
            return period(.weekOfYear, offset: isPrevious ? -1 : 0, label: isPrevious ? "minulý týden" : "tento týden")
        }
        if words.contains("loni") || (isPrevious && words.contains("rok")) {
            return period(.year, offset: -1, label: "loni")
        }
        if words.contains("letos") || words.contains("rok") { return period(.year, offset: 0, label: "letos") }
        return period(.month, offset: isPrevious ? -1 : 0, label: isPrevious ? "minulý měsíc" : "tento měsíc")
    }

    private func period(_ unit: Calendar.Component, offset: Int, label: String) -> Period {
        let date = calendar.date(byAdding: unit, value: offset, to: now) ?? now
        let interval = calendar.dateInterval(of: unit, for: date) ?? DateInterval(start: now, duration: 0)
        return Period(label: label, interval: interval)
    }

    private func entries(_ kind: ExpenseKind, in interval: DateInterval) -> [Expense] {
        // Konec `DateInterval` už patří dalšímu období.
        expenses.filter {
            $0.kind == kind && !$0.isExcludedFromAnalytics && $0.date >= interval.start && $0.date < interval.end
        }
    }

    private func total(_ entries: [Expense]) -> Double {
        entries.reduce(0) { $0 + $1.amount }
    }

    private func ranking(_ entries: [Expense]) -> [(category: ExpenseCategory, total: Double)] {
        Dictionary(grouping: entries, by: \.category)
            .map { (category: $0.key, total: total($0.value)) }
            .sorted { ($1.total, $0.category.rawValue) < ($0.total, $1.category.rawValue) }
    }

    // MARK: - Odpovědi

    private func spentAnswer(_ period: Period) -> String {
        let spent = entries(.expense, in: period.interval)
        guard !spent.isEmpty else { return noExpenses(period) }
        return "Výdaje \(period.label): \(money(total(spent))). Počet záznamů: \(spent.count)."
    }

    private func topCategoriesReply(_ period: Period) -> Reply {
        let spent = entries(.expense, in: period.interval)
        let sum = total(spent)
        guard sum > 0 else { return Reply(noExpenses(period)) }
        let ranking = ranking(spent)
        let rows = ranking.prefix(3).enumerated().map { index, item in
            "\(index + 1). \(item.category.rawValue): \(money(item.total)) (\(percent(item.total / sum)))"
        }
        let title = "Nejvíc peněz šlo \(period.label) sem:"
        return Reply(
            "\(title)\n\n\(rows.joined(separator: "\n"))\n\nCelkem: \(money(sum)).",
            breakdown: AssistantBreakdown(title: title, total: sum, slices: ranking.map { item in
                AssistantBreakdown.Slice(
                    category: item.category,
                    total: item.total,
                    share: item.total / sum,
                    entries: spent.filter { $0.category == item.category }.sorted { $0.amount > $1.amount }
                )
            })
        )
    }

    private func categoryAnswer(_ category: ExpenseCategory, _ period: Period) -> String {
        let spent = entries(.expense, in: period.interval)
        let part = total(spent.filter { $0.category == category })
        guard part > 0 else { return "V kategorii \(category.rawValue) není \(period.label) žádný výdaj." }
        return "\(category.rawValue) \(period.label): \(money(part)), to je \(percent(part / total(spent))) všech výdajů."
    }

    private func largestAnswer(_ period: Period) -> String {
        guard let largest = entries(.expense, in: period.interval).max(by: { $0.amount < $1.amount }) else {
            return noExpenses(period)
        }
        return "Největší výdaj \(period.label): \(largest.title) za \(money(largest.amount)), "
            + "\(SkrblaTheme.formatDate(largest.date)), kategorie \(largest.category.rawValue)."
    }

    private func incomeAnswer(_ period: Period) -> String {
        let income = entries(.income, in: period.interval)
        guard !income.isEmpty else { return "Nemáš \(period.label) zapsaný žádný příjem." }
        return "Příjmy \(period.label): \(money(total(income)))."
    }

    private func planAnswer(_ plan: PlanOutlook) -> String {
        if plan.awaitsPayday { return "Přišla výplata? Potvrď ji na webu a řeknu ti, kolik můžeš do další utratit." }
        let deadline = plan.deadline.sentenceStart
        if plan.remaining < 0 { return "\(deadline) chybí \(money(-plan.remaining)) na platby a spoření." }
        guard plan.remaining > 0 else { return "\(deadline) už na útratu nic nezbývá." }
        return "\(deadline) můžeš utratit \(money(plan.remaining)), na den to vychází na \(money(plan.daily ?? 0)). "
            + "Platby a spoření už jsou odečtené."
    }

    private var budgetAnswer: String {
        if let webPlan { return planAnswer(PlanOutlook(webPlan, expenses: expenses, now: now)) }
        guard monthlyBudget > 0 else {
            return "Měsíční rozpočet zatím nemáš nastavený. Nastavíš ho na domovské obrazovce přes Účty a Upravit rozpočet."
        }
        // Stejně jako domovská obrazovka počítá i záznamy vyřazené z analýz.
        let month = period(.month, offset: 0, label: "").interval
        let spent = total(expenses.filter { $0.kind == .expense && $0.date >= month.start && $0.date < month.end })
        let remaining = monthlyBudget - spent
        guard remaining > 0 else {
            return "Rozpočet \(money(monthlyBudget)) je na tento měsíc vyčerpaný. Přečerpáno: \(money(-remaining))."
        }
        let today = calendar.startOfDay(for: now)
        let days = max(calendar.dateComponents([.day], from: today, to: month.end).day ?? 1, 1)
        return "Do konce měsíce zbývá \(money(remaining)) z \(money(monthlyBudget)). "
            + "Na den to vychází zhruba na \(money((remaining / Double(days)).rounded(.down)))."
    }

    private var comparisonAnswer: String {
        let current = period(.month, offset: 0, label: "").interval
        let previous = period(.month, offset: -1, label: "").interval
        // Rozjetý měsíc se porovnává jen se stejně dlouhou částí minulého.
        let cut = min(previous.start.addingTimeInterval(now.timeIntervalSince(current.start)), previous.end)
        let currentTotal = total(entries(.expense, in: current))
        let previousTotal = total(entries(.expense, in: DateInterval(start: previous.start, end: cut)))

        guard previousTotal > 0 else {
            return "Výdaje tento měsíc: \(money(currentTotal)). Ze stejné části minulého měsíce nemám s čím porovnávat."
        }
        let difference = currentTotal - previousTotal
        let verdict = difference == 0
            ? "Vychází to nastejno."
            : "To je o \(money(abs(difference))) \(difference > 0 ? "více" : "méně")."
        return "Výdaje tento měsíc: \(money(currentTotal)). "
            + "Za stejnou část minulého měsíce: \(money(previousTotal)). \(verdict)"
    }

    private var savingAnswer: String {
        let month = period(.month, offset: 0, label: "tento měsíc")
        let top = ranking(entries(.expense, in: month.interval)).first
        let subscription = active.max { $0.monthlyCost < $1.monthlyCost }
        guard top != nil || subscription != nil else {
            return "Zatím nemám z čeho vycházet. Zapiš pár výdajů a podívám se na to."
        }
        var parts: [String] = []
        if let top {
            parts.append("Nejvíc teď odchází na kategorii \(top.category.rawValue): \(money(top.total)). "
                + "O desetinu méně by znamenalo \(money((top.total * 0.1).rounded())) navíc.")
        }
        if let subscription {
            parts.append("Nejdražší předplatné je \(subscription.name) za \(money(subscription.monthlyCost)) měsíčně. "
                + "Stojí za zvážení, jestli ho ještě používáš.")
        }
        return parts.joined(separator: "\n\n")
    }

    private var active: [SubscriptionItem] { subscriptions.filter(\.isActive) }

    private static let noSubscriptions = "Nemáš zapsané žádné aktivní předplatné."

    private var subscriptionsAnswer: String {
        guard !active.isEmpty else { return Self.noSubscriptions }
        let rows = active.sorted { $0.monthlyCost > $1.monthlyCost }.prefix(5)
            .map { "• \($0.name): \(money($0.monthlyCost))" }
        let sum = active.reduce(0) { $0 + $1.monthlyCost }
        return "Aktivní předplatná stojí měsíčně \(money(sum)).\n\n\(rows.joined(separator: "\n"))"
    }

    private var nextBillingAnswer: String {
        guard !active.isEmpty else { return Self.noSubscriptions }
        let today = calendar.startOfDay(for: now)
        guard let next = active.filter({ $0.nextBillingDate >= today })
            .min(by: { $0.nextBillingDate < $1.nextBillingDate }) else {
            return "U předplatných nemáš zapsanou žádnou nadcházející platbu."
        }
        return "Nejbližší platba: \(next.name), \(money(next.amount)), \(SkrblaTheme.formatDate(next.nextBillingDate))."
    }

    private func noExpenses(_ period: Period) -> String {
        "Nemáš \(period.label) zapsaný žádný výdaj."
    }

    // MARK: - Pomocné

    private func category(in text: String) -> ExpenseCategory? {
        let stems: [(ExpenseCategory, [String])] = [
            (.food, ["jidl", "potravin", "restaur"]),
            (.transport, ["doprav", "benzin"]),
            (.housing, ["bydlen", "najem"]),
            (.shopping, ["nakup"]),
            (.entertainment, ["zabav"]),
            (.health, ["zdrav", "lekar"]),
            (.other, ["ostatni"])
        ]
        return stems.first { $0.1.contains { text.contains($0) } }?.0
    }

    static func fold(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "cs_CZ"))
    }

    private func money(_ value: Double) -> String {
        SkrblaTheme.formatCurrency((value * 100).rounded() / 100)
    }

    private func percent(_ value: Double) -> String {
        "\(Int((value * 100).rounded()))\u{00A0}%"
    }
}

/// Rozpad výdajů do kategorií, od největší.
struct AssistantBreakdown: Equatable {
    struct Slice: Identifiable, Equatable {
        let category: ExpenseCategory
        let total: Double
        /// Podíl na celku, 0 až 1.
        let share: Double
        /// Výdaje kategorie od nejdražšího.
        let entries: [Expense]

        var id: ExpenseCategory { category }
    }

    let title: String
    let total: Double
    let slices: [Slice]

    /// Kategorie na daném místě prstence; 0 i 1 jsou nahoře, dál po směru hodin.
    func category(at position: Double) -> ExpenseCategory? {
        var end = 0.0
        for slice in slices {
            end += slice.share
            if position < end { return slice.category }
        }
        return slices.last?.category
    }
}
