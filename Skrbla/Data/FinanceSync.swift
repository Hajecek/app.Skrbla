//
//  FinanceSync.swift
//  Skrbla
//
//  Posílá změny z `FinanceStore` na server a přebírá stav účtu z ostatních zařízení.
//  Host nemá na serveru účet, jeho data zůstávají v telefonu.
//

import Combine
import Network
import UIKit

@MainActor
final class FinanceSync: ObservableObject {
    static let shared = FinanceSync(store: .shared) { body in
        try await ServerSession.shared.send("POST", "sync", body: body)
    } account: {
        ServerSession.shared.user?.id
    } peek: {
        let answer: FinanceStamp = try await ServerSession.shared.send("GET", "sync")
        return answer.stamp
    }

    /// Kolik změn jde v jednom požadavku, server jich vezme nejvýš 500.
    static let batchSize = 200
    /// Jak často se otevřená aplikace ptá na změny z webu a z jiných telefonů. Web se ptá stejně často.
    nonisolated static let watchInterval = Duration.seconds(3)
    /// Bez spojení se ptá čím dál řidčeji, po návratu ale změny nesmí čekat dlouho.
    nonisolated static let slowestWatch = Duration.seconds(15)

    @Published private(set) var isRunning = false
    /// Proč se poslední pokus nepovedl.
    @Published private(set) var failure: String?

    private let store: FinanceStore
    private let send: ([String: Any]) async throws -> FinanceSyncResponse
    private let account: () -> String?
    private let peek: () async throws -> String?
    /// Otisk účtu při poslední synchronizaci a komu patří. Starší server ho neposílá.
    private var seen: (owner: String, stamp: String)?
    private var running: (owner: String, task: Task<Void, Never>)?
    private var retry: Task<Void, Never>?
    private var subscriptions: Set<AnyCancellable> = []
    private let network = NWPathMonitor()

    init(
        store: FinanceStore,
        send: @escaping ([String: Any]) async throws -> FinanceSyncResponse,
        account: @escaping () -> String?,
        peek: @escaping () async throws -> String? = { nil }
    ) {
        self.store = store
        self.send = send
        self.account = account
        self.peek = peek
    }

    /// Od teď se synchronizuje samo: po změně, otevření účtu, přihlášení a obnovení připojení.
    func start() {
        guard subscriptions.isEmpty else { return }
        store.changes
            .debounce(for: .milliseconds(500), scheduler: DispatchQueue.main)
            .sink { [weak self] in self?.syncSoon() }
            .store(in: &subscriptions)
        store.openings.merge(with: ServerSession.shared.$user.dropFirst().map { _ in })
            .sink { [weak self] in self?.syncSoon() }
            .store(in: &subscriptions)
        network.pathUpdateHandler = { path in
            guard path.status == .satisfied else { return }
            Task { @MainActor [weak self] in self?.syncSoon() }
        }
        network.start(queue: .main)
        syncSoon()
    }

    func syncSoon() {
        Task { await sync() }
    }

    /// Dokud je aplikace vidět, změny z webu se v ní ukážou samy. Skončí se zrušením úlohy, která ji spustila.
    func watch(every interval: Duration = watchInterval) async {
        var pause = interval
        while !Task.isCancelled {
            try? await Task.sleep(for: pause)
            guard !Task.isCancelled else { return }
            pause = await catchUp() ? interval : min(pause * 2, max(interval, Self.slowestWatch))
        }
    }

    /// Zeptá se jen na otisk účtu a celý stav si vezme, až když je jiný. `false` = server neodpověděl.
    @discardableResult
    func catchUp() async -> Bool {
        guard isAvailable, running == nil, let seen, seen.owner == store.owner else { return true }
        do {
            let stamp = try await peek()
            // Prázdný otisk server pošle, když ho neumí spočítat.
            guard let stamp, !stamp.isEmpty, stamp != self.seen?.stamp, store.owner == seen.owner else { return true }
            await sync()
            return failure == nil
        } catch {
            return error is CancellationError
        }
    }

    /// Odchod do pozadí: systém nechá neodeslané změny doběhnout.
    func finishInBackground() {
        guard store.pendingCount > 0, isAvailable else { return }
        let app = UIApplication.shared
        var task = UIBackgroundTaskIdentifier.invalid
        let end = {
            guard task != .invalid else { return }
            app.endBackgroundTask(task)
            task = .invalid
        }
        task = app.beginBackgroundTask(withName: "finance-sync") { end() }
        Task {
            await sync()
            end()
        }
    }

    /// Otevřená data patří účtu, který je právě přihlášený k serveru.
    private var isAvailable: Bool {
        LocalUser.isServerOwner(store.owner) && store.owner == account()
    }

    /// Souběžná volání čekají na společný běh. Ten pošle i to, co přibylo během něj.
    func sync() async {
        while let running {
            await running.task.value
            if running.owner == store.owner { return }
        }
        guard isAvailable, let owner = store.owner else { return }
        retry?.cancel()
        isRunning = true
        let task = Task {
            await run(owner)
            running = nil
            isRunning = false
        }
        running = (owner, task)
        await task.value
    }

    /// Drobné odložené z právě přidaného výdaje. Výdaj se hned pošle a rozhodne server, spoření mohl mezitím někdo
    /// na webu vypnout nebo změnit. Bez odpovědi platí poslední známé nastavení.
    func deposit(for id: UUID, within limit: Duration = .seconds(3)) async -> PocketDeposit? {
        guard store.addedID == id else { return nil }
        await withCheckedContinuation { continuation in
            var waiting: CheckedContinuation<Void, Never>? = continuation
            func finish() {
                waiting?.resume()
                waiting = nil
            }
            Task {
                await sync()
                finish()
            }
            Task {
                try? await Task.sleep(for: limit)
                finish()
            }
        }
        return store.takeDeposit(for: id)
    }

    private func run(_ owner: String) async {
        do {
            while true {
                // Účet se mohl mezi dávkami změnit.
                guard store.owner == owner, isAvailable else { return }
                let batch = store.journal.batch(Self.batchSize)
                let more = store.pendingCount > batch.count
                let response = try await send(store.syncBody(batch, more: more))
                guard store.owner == owner else { return }
                store.apply(response, sent: batch)
                if let stamp = response.stamp, !stamp.isEmpty { seen = (owner, stamp) }
                if store.pendingCount == 0 { break }
            }
            failure = nil
        } catch is CancellationError {
            return
        } catch {
            guard store.owner == owner else { return }
            failure = error.localizedDescription
            scheduleRetry()
        }
    }

    /// Spojení je, ale server zrovna selhal.
    private func scheduleRetry() {
        retry = Task { [weak self] in
            try? await Task.sleep(for: .seconds(60))
            guard !Task.isCancelled else { return }
            self?.syncSoon()
        }
    }
}
