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
    }

    /// Kolik změn jde v jednom požadavku, server jich vezme nejvýš 500.
    static let batchSize = 200

    @Published private(set) var isRunning = false
    /// Proč se poslední pokus nepovedl.
    @Published private(set) var failure: String?

    private let store: FinanceStore
    private let send: ([String: Any]) async throws -> FinanceSyncResponse
    private let account: () -> String?
    private var running: (owner: String, task: Task<Void, Never>)?
    private var retry: Task<Void, Never>?
    private var subscriptions: Set<AnyCancellable> = []
    private let network = NWPathMonitor()

    init(
        store: FinanceStore,
        send: @escaping ([String: Any]) async throws -> FinanceSyncResponse,
        account: @escaping () -> String?
    ) {
        self.store = store
        self.send = send
        self.account = account
    }

    /// Od teď se synchronizuje samo: po změně, otevření účtu, přihlášení a obnovení připojení.
    func start() {
        guard subscriptions.isEmpty else { return }
        store.changes
            .debounce(for: .seconds(2), scheduler: DispatchQueue.main)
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
