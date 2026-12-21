//
//  WidgetSync.swift
//  Skrbla
//
//  Drží souhrn pro widget na ploše podle dat z `FinanceStore`.
//

import Combine
import Foundation
import WidgetKit

extension WidgetSummary {
    /// Na kolik dní dopředu widget vystačí bez otevření aplikace.
    static let dayCount = 31

    @MainActor
    init(expenses: [Expense], monthlyBudget: Double, now: Date = Date()) {
        let calendar = AnalyticsPeriod.calendar
        let today = calendar.startOfDay(for: now)
        // Starší záznamy dnešek ani další dny neovlivní.
        let monthStart = AnalyticsPeriod.containing(now, span: .month).start
        let current = expenses.filter { $0.date >= monthStart }

        let starts = (0...Self.dayCount).compactMap { calendar.date(byAdding: .day, value: $0, to: today) }
        self.init(
            monthlyBudget: monthlyBudget,
            days: starts.dropLast().map { start in
                let finance = DashboardFinance(
                    expenses: current, activeSubscriptions: [], monthlyBudget: monthlyBudget,
                    monthSpent: FinanceStore.monthSpent(current, at: start), now: start
                )
                return Day(
                    start: start, spent: finance.todaySpent,
                    limit: finance.todayLimit, monthSpent: finance.monthSpent
                )
            },
            end: starts.last ?? today
        )
    }
}

@MainActor
final class WidgetSync {
    static let shared = WidgetSync()

    private var isSignedIn = false
    private var subscription: AnyCancellable?

    private init() {}

    /// Po odhlášení widget žádná čísla neukazuje.
    func start(store: FinanceStore, isSignedIn: Bool) {
        self.isSignedIn = isSignedIn
        if subscription == nil {
            let newDay = NotificationCenter.default.publisher(for: .NSCalendarDayChanged).map { _ in }
            subscription = store.objectWillChange.map { _ in }
                .merge(with: newDay)
                // `objectWillChange` přijde ještě před změnou.
                .receive(on: DispatchQueue.main)
                .sink { [weak self, weak store] _ in
                    guard let self, let store else { return }
                    sync(store)
                }
        }
        sync(store)
    }

    private func sync(_ store: FinanceStore) {
        let summary = isSignedIn
            ? WidgetSummary(expenses: store.expenses, monthlyBudget: store.monthlyBudget)
            : nil
        guard summary != WidgetSummary.load() else { return }
        WidgetSummary.save(summary)
        WidgetCenter.shared.reloadTimelines(ofKind: WidgetSummary.widgetKind)
    }
}
