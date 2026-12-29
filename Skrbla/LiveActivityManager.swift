//
//  LiveActivityManager.swift
//  Skrbla
//
//  Živá aktivita s denním limitem. Začne prvním výdajem dne a drží se dat z `FinanceStore`.
//

import ActivityKit
import Combine
import UIKit

extension DailyLimitAttributes.ContentState {
    /// Nil, když není nastavený rozpočet nebo se dnes ještě neutrácelo.
    @MainActor
    init?(finance: DashboardFinance, hidesAmounts: Bool) {
        let entries = finance.todayCounted
        guard let limit = finance.todayLimit, let last = entries.max(by: { $0.date < $1.date }) else { return nil }

        var totals: [ExpenseCategory: Double] = [:]
        for entry in entries {
            totals[entry.category, default: 0] += entry.amount
        }

        self.init(
            limit: limit,
            spent: finance.todaySpent,
            slices: ExpenseCategory.allCases.compactMap { category in
                totals[category].map { Slice(category: category, amount: $0) }
            },
            // Celý obsah aktivity se musí vejít do 4 kB.
            lastTitle: String(last.title.prefix(60)),
            lastAmount: last.amount,
            lastCategory: last.category,
            hidesAmounts: hidesAmounts,
            isBroke: finance.monthSpent >= finance.monthlyBudget
        )
    }
}

@MainActor
final class LiveActivityManager {
    static let shared = LiveActivityManager()

    static let enabledKey = "settings.liveActivity.enabled"
    static let hidesAmountsKey = "settings.liveActivity.hidesAmounts"

    /// Systém aktivitu po 8 hodinách ukončí. Další výdaj ji proto po téhle době založí znovu.
    private static let renewAfter: TimeInterval = 4 * 3600

    private var store: FinanceStore?
    private var subscription: AnyCancellable?
    private var isSignedIn = false
    private var knownEntries: Set<UUID> = []
    private var knownOwner: String?
    /// Změna čeká, až uživatel odejde z aplikace. Dřív aktivitu nevidí a o animaci by přišel.
    private var pending: DailyLimitAttributes.ContentState?
    /// Rozehraná scénka maskota. Novější stav ji musí zrušit, jinak by ho přepsala starým.
    private var reaction: Task<Void, Never>?

    private init() {}

    private var activity: Activity<DailyLimitAttributes>? {
        Activity<DailyLimitAttributes>.activities.first {
            $0.activityState == .active || $0.activityState == .stale
        }
    }

    private var isEnabled: Bool {
        UserDefaults.standard.object(forKey: Self.enabledKey) as? Bool ?? true
    }

    func start(store: FinanceStore, isSignedIn: Bool) {
        guard subscription == nil else { return }
        self.store = store
        self.isSignedIn = isSignedIn
        knownEntries = Set(DashboardFinance(store: store).todayCounted.map(\.id))
        knownOwner = store.owner
        let newDay = NotificationCenter.default.publisher(for: .NSCalendarDayChanged).map { _ in }
        subscription = store.objectWillChange.map { _ in }
            .merge(with: newDay)
            // `objectWillChange` přijde ještě před změnou.
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.sync() }
        sync()
    }

    func setSignedIn(_ isSignedIn: Bool) {
        self.isSignedIn = isSignedIn
        sync()
    }

    /// Odhlášení na pozadí. Počká, až aktivita zmizí, systém aplikaci hned potom uspí.
    func signOut() async {
        isSignedIn = false
        pending = nil
        reaction?.cancel()
        for activity in Activity<DailyLimitAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

    /// Po změně v nastavení. Zapnutí aktivitu ukáže hned, pokud už se dnes utrácelo.
    func settingsChanged(startsNow: Bool = false) {
        sync(startsNow: startsNow)
        // Skrytí částek nečeká na odchod z aplikace, jinak by částka na okamžik probleskla.
        if let state = pending, let activity, state.hidesAmounts != activity.content.state.hidesAmounts {
            pending = nil
            reaction?.cancel()
            Task { await activity.update(Self.content(state, day: activity.attributes.day)) }
        }
    }

    private func sync(startsNow: Bool = false) {
        guard let store else { return }
        let finance = DashboardFinance(store: store)
        let entries = Set(finance.todayCounted.map(\.id))
        // Po výměně účtu se jen ukážou jeho starší výdaje, nic nového nepřibylo.
        let hasNewEntry = store.owner == knownOwner && !entries.isSubset(of: knownEntries)
        knownEntries = entries
        knownOwner = store.owner

        let hidesAmounts = UserDefaults.standard.bool(forKey: Self.hidesAmountsKey)
        guard isSignedIn, isEnabled,
              let state = DailyLimitAttributes.ContentState(finance: finance, hidesAmounts: hidesAmounts)
        else {
            endAll()
            return
        }

        let day = AnalyticsPeriod.calendar.startOfDay(for: finance.now)
        let current = activity
        let isToday = current?.attributes.day == day
        if let current, isToday {
            let isOld = finance.now.timeIntervalSince(current.attributes.startedAt) > Self.renewAfter
            if isOld, hasNewEntry {
                request(current.content.state, day: day)
            }
            pending = state
        } else if hasNewEntry || startsNow {
            request(state.emptied, day: day)
            pending = state
        } else {
            // Aktivitu z minulého dne, nebo tu, kterou uživatel zavřel, samotné otevření aplikace nevrací.
            endAll()
        }
    }

    private func request(_ state: DailyLimitAttributes.ContentState, day: Date) {
        endAll()
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        do {
            _ = try Activity.request(
                attributes: DailyLimitAttributes(day: day, startedAt: Date()),
                content: Self.content(state, day: day)
            )
        } catch {
            print("Živou aktivitu se nepodařilo spustit: \(error)")
        }
    }

    /// Pošle poslední změnu ve chvíli, kdy je aktivita vidět, aby se čísla a pruh pohnuly před očima.
    func appMovedToBackground() {
        guard let state = pending, let activity else { return }
        pending = nil
        let shown = activity.content.state
        guard state != shown.posed(0) else { return }
        reaction?.cancel()

        let application = UIApplication.shared
        var task = UIBackgroundTaskIdentifier.invalid
        let finish = {
            guard task != .invalid else { return }
            application.endBackgroundTask(task)
            task = .invalid
        }
        task = application.beginBackgroundTask(expirationHandler: finish)

        reaction = Task {
            defer { finish() }
            for (index, pose) in DailyLimitAttributes.ContentState.reaction.enumerated() {
                // Dynamic Island se musí nejdřív objevit, další pózy čekají na konec té předchozí.
                try? await Task.sleep(for: .seconds(index == 0 ? 0.9 : 1.1))
                guard !Task.isCancelled else { return }
                await activity.update(
                    Self.content(state.posed(pose), day: activity.attributes.day),
                    alertConfiguration: index == 0 ? Self.alert(from: shown, to: state) : nil
                )
            }
        }
    }

    /// Upozorní jen jednou, ve chvíli překročení.
    static func alert(
        from old: DailyLimitAttributes.ContentState, to new: DailyLimitAttributes.ContentState
    ) -> AlertConfiguration? {
        guard new.isOver, !old.isOver else { return nil }
        return AlertConfiguration(
            title: "Denní limit je vyčerpaný",
            body: "Dnešní výdaje jsou přes limit.",
            sound: .default
        )
    }

    private static func content(
        _ state: DailyLimitAttributes.ContentState, day: Date
    ) -> ActivityContent<DailyLimitAttributes.ContentState> {
        ActivityContent(state: state, staleDate: AnalyticsPeriod.calendar.date(byAdding: .day, value: 1, to: day))
    }

    private func endAll() {
        pending = nil
        reaction?.cancel()
        for activity in Activity<DailyLimitAttributes>.activities {
            Task { await activity.end(nil, dismissalPolicy: .immediate) }
        }
    }
}
