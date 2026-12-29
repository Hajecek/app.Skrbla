//
//  TestData.swift
//  Skrbla
//
//  Náhodná testovací data pro ruční zkoušení aplikace. Jen ve vývojovém buildu.
//

#if DEBUG
import Foundation

struct TestData {
    /// Měsíců historie; přes tři roky, aby se v analýzách projevily i roční sloupce.
    static let months = 38
    static let monthlyBudget = 34_500.0

    let expenses: [Expense]
    let subscriptions: [SubscriptionItem]

    /// Testovací záznamy se poznají podle začátku ID, takže jdou smazat bez zásahu do vlastních.
    static func isTest(_ id: UUID) -> Bool {
        id.uuid.0 == 0x7E && id.uuid.1 == 0x57 && id.uuid.2 == 0xDA && id.uuid.3 == 0x7A
    }

    static func generate(now: Date = Date()) -> TestData {
        var random = SystemRandomNumberGenerator()
        return generate(now: now, using: &random)
    }

    static func generate(now: Date, using random: inout some RandomNumberGenerator) -> TestData {
        let calendar = AnalyticsPeriod.calendar
        var expenses: [Expense] = []

        for offset in 0..<months {
            guard let day = calendar.date(byAdding: .month, value: -offset, to: now),
                  let month = calendar.dateInterval(of: .month, for: day) else { continue }

            var entries = monthlyEntries(offset: offset, month: month, calendar: calendar, using: &random)
            for _ in 0..<Int.random(in: 11...17, using: &random) {
                entries.append(randomExpense(in: month, calendar: calendar, using: &random))
            }
            // Rozběhnutý měsíc končí teď, budoucí data mají na starost krajní případy.
            expenses += entries.filter { $0.date <= now }
        }

        // Dnešek a poslední dny, ať něco ukáže i týden a otázky na dnes a včera.
        let today = calendar.startOfDay(for: now)
        for offset in 0..<7 {
            guard let start = calendar.date(byAdding: .day, value: -offset, to: today) else { continue }
            let end = offset == 0 ? now : start.addingTimeInterval(86_000)
            for _ in 0..<2 {
                expenses.append(randomExpense(in: DateInterval(start: start, end: end), calendar: nil, using: &random))
            }
        }

        expenses += edgeCases(now: now, calendar: calendar, using: &random)
        return TestData(
            expenses: expenses.sorted { $0.date > $1.date },
            subscriptions: subscriptions(now: now, calendar: calendar, using: &random)
        )
    }

    // MARK: - Běžné záznamy

    private struct Merchant {
        let title: String
        let category: ExpenseCategory
        let amount: ClosedRange<Double>
        var notes: [String] = []
    }

    private static let merchants = [
        Merchant(title: "Albert", category: .food, amount: 80...1_600, notes: ["Velký nákup", "Večeře"]),
        Merchant(title: "Lidl", category: .food, amount: 90...1_900, notes: ["Na víkend"]),
        Merchant(title: "Rohlík", category: .food, amount: 600...2_400, notes: ["Rozvoz"]),
        Merchant(title: "Kavárna", category: .food, amount: 65...240, notes: ["Flat white", "S Klárou"]),
        Merchant(title: "Oběd", category: .food, amount: 139...260, notes: ["Polední menu"]),
        Merchant(title: "Pizzerie", category: .food, amount: 189...780),
        Merchant(title: "Shell", category: .transport, amount: 600...2_100, notes: ["Natural 95"]),
        Merchant(title: "České dráhy", category: .transport, amount: 49...690, notes: ["Praha – Brno"]),
        Merchant(title: "Bolt", category: .transport, amount: 90...420, notes: ["Z letiště"]),
        Merchant(title: "Parkování", category: .transport, amount: 20...200),
        Merchant(title: "IKEA", category: .housing, amount: 150...4_500, notes: ["Police", "Lampa"]),
        Merchant(title: "Hornbach", category: .housing, amount: 120...3_200, notes: ["Barva a štětce"]),
        Merchant(title: "Alza", category: .shopping, amount: 199...6_900, notes: ["Sluchátka", "Kabel"]),
        Merchant(title: "Zalando", category: .shopping, amount: 450...3_800, notes: ["Vrátit do 14 dnů"]),
        Merchant(title: "Knihy Dobrovský", category: .shopping, amount: 199...990, notes: ["Dárek"]),
        Merchant(title: "Kino", category: .entertainment, amount: 180...640),
        Merchant(title: "Koncert", category: .entertainment, amount: 490...2_300, notes: ["Lucerna"]),
        Merchant(title: "Steam", category: .entertainment, amount: 99...1_499),
        Merchant(title: "Dr. Max", category: .health, amount: 60...980, notes: ["Vitamíny"]),
        Merchant(title: "Zubař", category: .health, amount: 500...3_500, notes: ["Dentální hygiena"]),
        Merchant(title: "Posilovna", category: .health, amount: 120...1_200),
        Merchant(title: "Netflix", category: .subscriptions, amount: 199...319),
        Merchant(title: "Spotify", category: .subscriptions, amount: 169...259),
        Merchant(title: "Kadeřník", category: .other, amount: 350...1_200),
        Merchant(title: "Pošta", category: .other, amount: 35...320, notes: ["Balík"]),
        Merchant(title: "Dárek", category: .other, amount: 250...2_500, notes: ["Narozeniny"])
    ]

    private static func randomExpense(
        in interval: DateInterval, calendar: Calendar?, using random: inout some RandomNumberGenerator
    ) -> Expense {
        let merchant = merchants.randomElement(using: &random)!
        let amount = Double.random(in: merchant.amount, using: &random)
        var date = interval.start.addingTimeInterval(Double.random(in: 0..<max(interval.duration, 1), using: &random))
        if let calendar {
            // Nakupuje se přes den.
            let hour = Int.random(in: 7...21, using: &random)
            date = calendar.date(bySettingHour: hour, minute: Int.random(in: 0...59, using: &random), second: 0, of: date) ?? date
        }
        return Expense(
            id: testID(using: &random),
            title: merchant.title,
            // Většina cen je celá, zbytek má haléře.
            amount: Int.random(in: 0..<4, using: &random) == 0 ? (amount * 100).rounded() / 100 : amount.rounded(),
            note: Bool.random(using: &random) ? merchant.notes.randomElement(using: &random) ?? "" : "",
            category: merchant.category,
            date: date,
            isExcludedFromAnalytics: Int.random(in: 0..<40, using: &random) == 0
        )
    }

    /// Platby a příjmy, které se opakují každý měsíc. `offset` je stáří měsíce.
    private static func monthlyEntries(
        offset: Int, month: DateInterval, calendar: Calendar, using random: inout some RandomNumberGenerator
    ) -> [Expense] {
        func date(_ day: Int, _ hour: Int) -> Date {
            month.start.addingTimeInterval(Double((day - 1) * 24 + hour) * 3_600)
        }
        // Nájem i výplata s lety rostou.
        let years = Double(offset / 12)
        var entries = [
            Expense(
                id: testID(using: &random), title: "Nájem", amount: 16_500 - years * 1_000,
                note: "Trvalý příkaz", category: .housing, date: date(1, 8)
            ),
            Expense(
                id: testID(using: &random), title: "Energie",
                amount: Double.random(in: 1_900...3_400, using: &random).rounded(), category: .housing, date: date(5, 9)
            ),
            Expense(
                id: testID(using: &random), title: "Výplata", amount: 48_000 - years * 3_500,
                note: "Zaměstnavatel", kind: .income, date: date(10, 6)
            )
        ]
        if Int.random(in: 0..<3, using: &random) == 0 {
            let title = ["Faktura", "Prodej na bazaru", "Vrácené peníze", "Dárek od babičky"].randomElement(using: &random)!
            entries.append(Expense(
                id: testID(using: &random), title: title,
                amount: Double.random(in: 300...12_000, using: &random).rounded(),
                kind: .income, date: date(Int.random(in: 2...27, using: &random), 14)
            ))
        }
        return entries
    }

    // MARK: - Krajní případy

    private static func edgeCases(
        now: Date, calendar: Calendar, using random: inout some RandomNumberGenerator
    ) -> [Expense] {
        func date(_ unit: Calendar.Component, _ value: Int) -> Date {
            calendar.date(byAdding: unit, value: value, to: now) ?? now
        }
        let monthStart = calendar.dateInterval(of: .month, for: now)?.start ?? now
        let yearStart = calendar.dateInterval(of: .year, for: now)?.start ?? now

        return [
            Expense(
                id: testID(using: &random),
                title: "Velmi dlouhý název obchodu, který se na jeden řádek telefonu určitě nevejde ani na šířku",
                amount: 1_234.56,
                note: "Dlouhá poznámka: " + String(repeating: "příliš žluťoučký kůň úpěl ďábelské ódy, ", count: 8),
                category: .shopping, date: date(.hour, -3)
            ),
            Expense(id: testID(using: &random), title: "Zmrzlina 🍦🍓", amount: 59, note: "👨‍👩‍👧‍👦", category: .food, date: date(.day, -2)),
            Expense(id: testID(using: &random), title: "X", amount: 0.01, date: date(.day, -3)),
            Expense(id: testID(using: &random), title: "Ojeté auto", amount: 248_900, category: .transport, date: date(.month, -14)),
            Expense(
                id: testID(using: &random), title: "Převod na spoření", amount: 1_500_000,
                note: "Nepočítá se do analýz", date: date(.month, -2), isExcludedFromAnalytics: true
            ),
            // Stejný obchod jinak napsaný má v analýzách splynout.
            Expense(id: testID(using: &random), title: "ALBERT ", amount: 312, category: .food, date: date(.day, -4)),
            Expense(id: testID(using: &random), title: "albert", amount: 148, category: .food, date: date(.day, -4)),
            // Dvojitá platba ve stejný okamžik.
            Expense(id: testID(using: &random), title: "Dvojitá platba", amount: 499, date: date(.day, -5)),
            Expense(id: testID(using: &random), title: "Dvojitá platba", amount: 499, date: date(.day, -5)),
            // Hranice období.
            Expense(id: testID(using: &random), title: "Začátek měsíce", amount: 100, date: monthStart),
            Expense(id: testID(using: &random), title: "Konec minulého měsíce", amount: 100, date: monthStart.addingTimeInterval(-1)),
            Expense(id: testID(using: &random), title: "Začátek roku", amount: 100, date: yearStart),
            Expense(id: testID(using: &random), title: "Silvestr", amount: 100, category: .entertainment, date: yearStart.addingTimeInterval(-1)),
            // Budoucí data.
            Expense(id: testID(using: &random), title: "Zítřejší platba", amount: 350, date: date(.day, 1)),
            Expense(id: testID(using: &random), title: "Záloha na dovolenou", amount: 8_000, category: .entertainment, date: date(.month, 1))
        ]
    }

    // MARK: - Předplatná

    private static func subscriptions(
        now: Date, calendar: Calendar, using random: inout some RandomNumberGenerator
    ) -> [SubscriptionItem] {
        let items: [(name: String, amount: Double, cycle: BillingCycle, category: ExpenseCategory, day: Int, isActive: Bool, note: String)] = [
            ("Netflix", 319, .monthly, .subscriptions, 0, true, "Premium"),
            ("Spotify", 259, .monthly, .subscriptions, 1, true, "Rodinné"),
            ("iCloud+", 79, .monthly, .subscriptions, 4, true, ""),
            ("YouTube Premium", 179, .monthly, .entertainment, 9, true, ""),
            ("Posilovna", 990, .monthly, .health, 12, true, "Výpověď měsíc předem"),
            ("Internet", 499, .monthly, .housing, 15, true, ""),
            ("Mobilní tarif", 649.5, .monthly, .other, 21, true, ""),
            ("Bedýnka zeleniny", 389, .weekly, .food, 3, true, "Každý týden"),
            ("Lítačka", 3_650, .yearly, .transport, 120, true, ""),
            ("Pojištění domácnosti", 2_890, .yearly, .housing, 260, true, ""),
            ("Vodné a stočné", 1_450, .quarterly, .housing, 45, true, "Záloha"),
            ("Povinné ručení", 2_340, .halfYearly, .transport, 80, true, ""),
            ("Doména a hosting", 1_188, .yearly, .other, 35, true, ""),
            ("Předplatné s opravdu dlouhým názvem, který se nevejde na řádek", 149, .monthly, .subscriptions, 18, true, ""),
            ("Platba po splatnosti", 199, .monthly, .subscriptions, -6, true, "Datum v minulosti"),
            ("HBO Max", 239, .monthly, .entertainment, -40, false, "Zrušeno"),
            ("Adobe", 1_560, .monthly, .subscriptions, -90, false, ""),
            ("Časopis", 890, .yearly, .shopping, 60, false, "")
        ]
        return items.map { item in
            SubscriptionItem(
                id: testID(using: &random), name: item.name, amount: item.amount, cycle: item.cycle,
                category: item.category,
                nextBillingDate: calendar.date(byAdding: .day, value: item.day, to: now) ?? now,
                isActive: item.isActive, note: item.note
            )
        }
    }

    private static func testID(using random: inout some RandomNumberGenerator) -> UUID {
        func byte() -> UInt8 { UInt8.random(in: .min ... .max, using: &random) }
        return UUID(uuid: (
            0x7E, 0x57, 0xDA, 0x7A, byte(), byte(), byte(), byte(),
            byte(), byte(), byte(), byte(), byte(), byte(), byte(), byte()
        ))
    }
}

extension FinanceStore {
    /// Přidá testovací data k vlastním; předchozí testovací sadu nahradí.
    func fillWithTestData() {
        let data = TestData.generate()
        expenses = expenses.filter { !TestData.isTest($0.id) } + data.expenses
        subscriptions = subscriptions.filter { !TestData.isTest($0.id) } + data.subscriptions
        if monthlyBudget == 0 { withoutSync { monthlyBudget = TestData.monthlyBudget } }
    }

    func removeTestData() {
        expenses.removeAll { TestData.isTest($0.id) }
        subscriptions.removeAll { TestData.isTest($0.id) }
        if monthlyBudget == TestData.monthlyBudget { withoutSync { monthlyBudget = 0 } }
    }
}
#endif
