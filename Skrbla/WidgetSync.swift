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
    init(expenses: [Expense], monthlyBudget: Double, webPlan: WebPlan? = nil, now: Date = Date()) {
        let calendar = AnalyticsPeriod.calendar
        let today = calendar.startOfDay(for: now)
        let monday = AnalyticsPeriod.containing(now, span: .week).start
        // Starší záznamy tenhle týden ani další dny neovlivní.
        let monthStart = AnalyticsPeriod.containing(monday, span: .month).start
        let current = expenses.filter { $0.date >= monthStart }
        // Před prvním záznamem není co hodnotit.
        let first = min(expenses.map(\.date).min().map(calendar.startOfDay) ?? today, today)

        let past = calendar.dateComponents([.day], from: max(monday, first), to: today).day ?? 0
        let starts = (-past...Self.dayCount).compactMap { calendar.date(byAdding: .day, value: $0, to: today) }
        if let plan = webPlan.map({ PlanOutlook($0, expenses: expenses, now: now) }) {
            self.init(
                monthlyBudget: plan.awaitsPayday ? 0 : plan.total,
                days: starts.dropLast().map { start in
                    Day(
                        start: start, spent: plan.spent(on: start), limit: plan.limit(on: start),
                        monthSpent: plan.periodSpent(on: start), awaitsPayday: plan.awaitsPayday(on: start)
                    )
                },
                end: starts.last ?? today
            )
            return
        }
        self.init(
            monthlyBudget: monthlyBudget,
            days: zip(starts, starts.dropFirst()).map { start, end in
                // Limit minulého dne vychází jen z toho, co se do té doby utratilo.
                let known = start < today ? current.filter { $0.date < end } : current
                let finance = DashboardFinance(
                    expenses: known, activeSubscriptions: [], monthlyBudget: monthlyBudget,
                    monthSpent: FinanceStore.monthSpent(known, at: start), now: start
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
            ? WidgetSummary(expenses: store.expenses, monthlyBudget: store.monthlyBudget, webPlan: store.plan)
            : nil
        guard summary != WidgetSummary.load() else { return }
        WidgetSummary.save(summary)
        WidgetCenter.shared.reloadTimelines(ofKind: WidgetSummary.widgetKind)
    }
}
