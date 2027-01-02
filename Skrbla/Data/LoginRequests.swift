//
//  LoginRequests.swift
//  Skrbla
//
//  Přihlášení na web nebo do dalšího telefonu, které čeká na potvrzení tady.
//

import UserNotifications

struct LoginRequest: Decodable, Equatable, Identifiable {
    var id: String
    /// Odkud žádost přišla, třeba „Safari na Macu“.
    var device: String
    /// `web`, nebo `app`.
    var target: String
    /// Tenhle prohlížeč už telefon jednou pustil.
    var known: Bool
    /// Ten, kdo žádá, zadal správné heslo.
    var afterPassword: Bool
    /// Jedno z čísel svítí na webu. Které, telefon neví.
    var choices: [Int]
    var expiresIn: Int
}

/// Co žádosti potřebují od serveru a od telefonu. Testy si dosadí vlastní.
struct LoginRequestDesk {
    var load: @MainActor () async throws -> LoginRequest?
    /// Bez čísla žádost zamítne.
    var answer: @MainActor (_ id: String, _ number: Int?) async throws -> Void
    var isOwner: @MainActor () async -> Bool
    var clearNotifications: @MainActor () -> Void
}

extension LoginRequestDesk {
    static let live = LoginRequestDesk(
        load: {
            struct Body: Decodable { var request: LoginRequest? }
            guard ServerSession.shared.user != nil else { return nil }
            let body: Body = try await ServerSession.shared.send("GET", "login-requests")
            return body.request
        },
        answer: { id, number in
            let _: ServerSession.Empty = if let number {
                try await ServerSession.shared.send("POST", "login-requests/\(id)/approve", body: ["number": number])
            } else {
                try await ServerSession.shared.send("POST", "login-requests/\(id)/deny")
            }
        },
        isOwner: { await OwnerCheck.shared.confirm() },
        clearNotifications: {
            let center = UNUserNotificationCenter.current()
            center.getDeliveredNotifications { delivered in
                let ids = delivered.filter { LoginRequests.isLogin($0.request.content.userInfo) }.map(\.request.identifier)
                center.removeDeliveredNotifications(withIdentifiers: ids)
            }
        }
    )
}

@MainActor @Observable
final class LoginRequests {
    static let shared = LoginRequests(desk: .live)

    /// Žádost platí dvě minuty.
    nonisolated static let lifetime: TimeInterval = 120

    enum Stage: Equatable {
        case asking, sending, approved
        /// Vybrané číslo na webu nesvítí, server žádost zamítl.
        case wrong
        case denied
        /// Žádost mezitím vypršela, nebo ji web zrušil.
        case late
    }

    private(set) var request: LoginRequest?
    private(set) var stage = Stage.asking
    private(set) var expiresAt = Date.distantPast
    /// Odpověď se nepodařilo odeslat, jde to zkusit znovu.
    private(set) var failure: String?
    /// Žádost čeká shrnutá v liště nad taby.
    private(set) var isMinimized = false
    /// Taby zrovna něco zakrývá, shrnutá žádost by nebyla vidět.
    @ObservationIgnored var isBarCovered = false

    @ObservationIgnored private let desk: LoginRequestDesk
    /// Mění se odhlášením, pozdní odpovědi serveru se pak zahodí.
    @ObservationIgnored private var epoch = 0

    init(desk: LoginRequestDesk) { self.desk = desk }

    /// Zeptá se serveru, jestli někdo čeká. `true` = je co ukázat.
    @discardableResult
    func refresh() async -> Bool {
        // Rozdělaná odpověď zůstane, dokud ji člověk nezavře.
        guard stage == .asking else { return true }
        let started = epoch
        guard let answer = try? await Loaded(request: desk.load()), started == epoch, stage == .asking else { return request != nil }
        if answer.request?.id != request?.id {
            failure = nil
            isMinimized = false
        }
        request = answer.request
        expiresAt = .now + TimeInterval(answer.request?.expiresIn ?? 0)
        return request != nil
    }

    /// Ať jde poznat „nikdo nečeká“ od výpadku sítě.
    private struct Loaded { var request: LoginRequest? }

    /// Číslo z webu. Pustit dovnitř smí jen majitel telefonu a jen z obrazovky, kterou vidí.
    func choose(_ number: Int) async {
        guard stage == .asking, !isMinimized, let request, request.choices.contains(number) else { return }
        stage = .sending
        let started = epoch
        guard await desk.isOwner() else {
            if started == epoch { stage = .asking }
            return
        }
        await send(request, number: number, started: started)
    }

    /// „To nejsem já“. Na zamítnutí se nikdo ověřovat nemusí.
    func deny() async {
        guard stage == .asking, !isMinimized, let request else { return }
        stage = .sending
        await send(request, number: nil, started: epoch)
    }

    private func send(_ request: LoginRequest, number: Int?, started: Int) async {
        guard started == epoch else { return }
        failure = nil
        let result: Stage
        var problem: String?
        do {
            try await desk.answer(request.id, number)
            result = number == nil ? .denied : .approved
        } catch let error as ServerError where error.code == "wrong_number" {
            result = .wrong
        } catch let error as ServerError where error.code == "approval_expired" {
            result = .late
        } catch {
            result = .asking
            problem = error.localizedDescription
        }
        guard started == epoch else { return }
        stage = result
        failure = problem
        if result != .asking { desk.clearNotifications() }
    }

    func expire() {
        guard stage == .asking, request != nil else { return }
        stage = .late
        desk.clearNotifications()
    }

    /// Shrnout jde jen žádost, na kterou ještě nikdo neodpověděl.
    func minimize() {
        guard stage == .asking, request != nil else { return }
        isMinimized = true
    }

    func restore() { isMinimized = false }

    /// Zavře vyřízenou žádost. Mohla mezitím přijít další.
    func close() async {
        guard stage != .sending else { return }
        clear()
        await refresh()
    }

    func reset() {
        epoch += 1
        clear()
    }

    private func clear() {
        request = nil
        stage = .asking
        failure = nil
        isMinimized = false
    }

    nonisolated static func isLogin(_ userInfo: [AnyHashable: Any]) -> Bool { userInfo["type"] as? String == "login" }
}

// MARK: - Potvrzování po hesle

/// Přepínač v Nastavení: heslo samo nestačí, přihlášení ještě pustí tenhle telefon.
@MainActor @Observable
final class LoginProtection {
    static let shared = LoginProtection()

    enum Change { case on, off, newCode }

    /// Účet má heslo a server to umí.
    private(set) var isAvailable = false
    private(set) var isOn = false
    private(set) var isBusy = false
    /// Záchranný kód se ukáže jednou, hned po zapnutí.
    var recoveryCode: String?
    var failure: String?

    /// Vrací nový záchranný kód, po vypnutí nic.
    @ObservationIgnored private let send: (_ method: String, _ body: [String: String]) async throws -> String?
    @ObservationIgnored private let isOwner: () async -> Bool
    @ObservationIgnored private var epoch = 0

    init(
        send: @escaping (_ method: String, _ body: [String: String]) async throws -> String? = { method, body in
            struct Answer: Decodable { var recoveryCode: String? }
            let answer: Answer = try await ServerSession.shared.send(method, "me/login-approval", body: body)
            return answer.recoveryCode
        },
        isOwner: @escaping () async -> Bool = { await OwnerCheck.shared.confirm() }
    ) {
        self.send = send
        self.isOwner = isOwner
    }

    func load() async {
        struct State: Decodable { var available: Bool, enabled: Bool }
        let started = epoch
        guard ServerSession.shared.user != nil,
              let state: State = try? await ServerSession.shared.send("GET", "me/login-approval"),
              started == epoch, !isBusy else { return }
        isAvailable = state.available
        isOn = state.enabled
    }

    /// Zapne a vypne potvrzování. Nový záchranný kód znamená konec toho starého. Heslo kontroluje server.
    func apply(_ change: Change, password: String) async {
        guard !isBusy else { return }
        guard !password.isEmpty else { return failure = "Bez hesla to nepůjde." }
        isBusy = true
        defer { isBusy = false }
        let started = epoch
        guard await isOwner() else { return }
        do {
            let code = try await send(change == .off ? "DELETE" : "POST", ["password": password])
            guard started == epoch else { return }
            isOn = code != nil
            recoveryCode = code
        } catch {
            if started == epoch { failure = error.localizedDescription }
        }
    }

    func reset() {
        epoch += 1
        isAvailable = false
        isOn = false
        recoveryCode = nil
        failure = nil
    }
}
