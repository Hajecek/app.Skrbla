//
//  ExpenseTests.swift
//  SkrblaTests
//

import Foundation
import SwiftUI
import Testing
@testable import Skrbla

struct ExpenseTests {
    /// Transakce uložené před přidáním skrytí z Domů se musí načíst dál.
    @Test func decodesWithoutHiddenFromHome() throws {
        let json = """
        {"id":"12345678-0000-4000-8000-000000000000","title":"Lidl","amount":335,"date":0}
        """
        let expense = try JSONDecoder().decode(Expense.self, from: Data(json.utf8))
        #expect(!expense.isHiddenFromHome)
        #expect(expense.title == "Lidl")
    }

    @Test func keepsHiddenFromHome() throws {
        let expense = Expense(title: "Kino", amount: 490, isHiddenFromHome: true)
        let decoded = try JSONDecoder().decode(Expense.self, from: JSONEncoder().encode(expense))
        #expect(decoded.isHiddenFromHome)
        #expect(decoded == expense)
    }

    @Test func emptyTitleFallsBackToCategory() {
        #expect(ExpenseCategory.food.title(from: "  \n") == "Jídlo")
        #expect(ExpenseCategory.food.title(from: " Oběd ") == "Oběd")
    }

    /// Po návratu z detailů musí na klávesnici zůstat stejná částka.
    @Test func amountReturnsToKeypad() throws {
        let whole = ManualAddView.input(for: 1249, separator: ",")
        #expect(whole.text == "1249")
        #expect(whole.cursor == nil)

        let fraction = ManualAddView.input(for: try #require(Decimal(string: "249.5")), separator: ",")
        #expect(fraction.text == "249,50")
        #expect(fraction.cursor == 2)

        let small = ManualAddView.input(for: try #require(Decimal(string: "0.05")), separator: ",")
        #expect(small.text == "0,05")
    }

    @Test func suggestsTitlesFromHistory() {
        func expense(_ title: String, _ category: ExpenseCategory, _ kind: ExpenseKind = .expense, day: Double) -> Expense {
            Expense(title: title, amount: 1, category: category, kind: kind, date: Date(timeIntervalSince1970: day * 86_400))
        }
        let history = [
            expense("Lidl", .food, day: 1), expense("lidl", .food, day: 2), expense("Kavárna", .food, day: 3),
            expense("Benzín", .transport, day: 4), expense("Jídlo", .food, day: 5), expense("Výplata", .other, .income, day: 6)
        ]
        func titles(_ category: ExpenseCategory, _ query: String = "", _ kind: ExpenseKind = .expense) -> [String] {
            ExpenseTitleSuggestion.suggestions(from: history, kind: kind, category: category, query: query).map(\.title)
        }
        #expect(titles(.food) == ["lidl", "Kavárna"])
        #expect(titles(.other) == ["lidl", "Benzín", "Kavárna"])
        #expect(titles(.food, "kava") == ["Kavárna"])
        #expect(titles(.food, "Kavárna").isEmpty)
        #expect(titles(.other, "", .income) == ["Výplata"])
    }

    @Test func dayStripKeepsTimeAndContainsSelection() throws {
        let calendar = ExpenseDays.calendar
        let now = Date()
        let old = try #require(calendar.date(byAdding: .year, value: -2, to: now))
        for date in [now, old] {
            #expect(ExpenseDays.strip(around: date, now: now).contains(calendar.startOfDay(for: date)))
        }
        let noon = try #require(calendar.date(bySettingHour: 12, minute: 40, second: 0, of: now))
        let moved = ExpenseDays.move(noon, to: calendar.startOfDay(for: old))
        #expect(calendar.isDate(moved, inSameDayAs: old))
        #expect(calendar.component(.hour, from: moved) == 12)
        #expect(calendar.component(.minute, from: moved) == 40)
    }

    /// Pás se při změně šířky nesmí posunout vedle vybraného dne.
    /// Na šířku navíc zasahuje pod okraj u kamery a hlášená poloha s ním musí počítat.
    @MainActor
    @Test(arguments: [0, 3, 60, 74], [0, 62])
    func carouselKeepsSelectionWhenWidthChanges(selected: Int, inset: Int) async throws {
        let pitch: CGFloat = 50
        var moved: CGFloat?
        let carousel = SnapCarousel(ids: Array(0..<75), centered: .constant(selected), pitch: pitch) { moved = $0 } item: { Text("\($0)") }
        let host = UIHostingController(rootView: carousel)
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let root = UIViewController()
        window.rootViewController = root
        root.addChild(host)
        root.view.addSubview(host.view)
        host.didMove(toParent: root)
        window.isHidden = false
        defer { window.isHidden = true }

        func layout(_ width: CGFloat, inset: CGFloat = 0) {
            host.additionalSafeAreaInsets = UIEdgeInsets(top: 0, left: inset, bottom: 0, right: inset)
            // Pod okrajem displeje, ať se počítá jen okraj zadaný tady.
            host.view.frame = CGRect(x: 0, y: 300, width: width, height: 64)
            host.view.layoutIfNeeded()
        }

        // Úzké okno vystřídá správné hned, bez čekání. Pak otočení displeje tam a zpět.
        layout(168)
        for (width, inset) in [(370, 0), (800, CGFloat(inset)), (370, 0)] as [(CGFloat, CGFloat)] {
            layout(width, inset: inset)
            try await Task.sleep(for: .milliseconds(250))
            let scroll = try #require(Self.scrollView(in: host.view))
            let offset = scroll.contentOffset.x + scroll.adjustedContentInset.left
            // Displej na šířku přidá ještě vlastní okraj.
            #expect(scroll.adjustedContentInset.left >= inset)
            #expect(abs(offset - CGFloat(selected) * pitch) < 1, "šířka \(width), posun \(offset)")
            #expect(abs(try #require(moved) - CGFloat(selected)) < 0.02, "šířka \(width), hlášeno \(moved ?? -1)")
        }
    }

    @MainActor
    private static func scrollView(in view: UIView) -> UIScrollView? {
        (view as? UIScrollView) ?? view.subviews.lazy.compactMap(scrollView).first
    }

    @Test func carouselOffersEveryCategoryOnce() {
        let order = ExpenseCategoryCarousel.order
        #expect(order.count == ExpenseCategory.allCases.count)
        #expect(Set(order) == Set(ExpenseCategory.allCases))
    }
}
