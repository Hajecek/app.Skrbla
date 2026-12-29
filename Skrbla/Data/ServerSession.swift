//
//  ServerSession.swift
//  Skrbla
//
//  Účet na serveru Skrbly: přihlášení, tokeny v Keychainu a volání API.
//

import Combine
import Foundation
import Security
import UIKit

struct ServerUser: Codable, Equatable {
    var id: String
    var email: String
    var username: String
    var firstName: String
    var lastName: String?
    var avatarUrl: String?

    var displayName: String {
        let name = [firstName, lastName ?? ""].filter { !$0.isEmpty }.joined(separator: " ")
        return name.isEmpty ? username : name
    }
}

struct ServerError: LocalizedError, Equatable {
    /// 0 = server neodpověděl.
    var status: Int
    var code: String
    var message: String

    var errorDescription: String? { message }

    static let offline = ServerError(status: 0, code: "offline", message: "Server teď neodpovídá. Zkontroluj připojení a zkus to znovu.")
    static let signedOut = ServerError(status: 401, code: "signed_out", message: "Přihlášení vypršelo. Přihlas se znovu.")
}

/// Heslo sedí, ale účet si přihlášení potvrzuje v telefonu, kde už Skrbla je.
struct PhoneApproval: Error, Decodable, Equatable, Identifiable {
    var id: String
    /// Žádost patří jen tomu, kdo ho zná.
    var secret: String
    /// Číslo, které má člověk ve starém telefonu vybrat.
    var number: Int
    /// Je Skrbla ještě v nějakém telefonu přihlášená?
    var hasPhone: Bool
}

/// Soubor ve formuláři.
struct ServerUpload: Sendable {
    enum Source: Sendable {
        case data(Data)
        case file(URL)
    }

    var name: String
    var filename: String
    var type: String
    var source: Source
}

enum ServerConfig {
    /// Telefon i simulátor používají ostrý server. V DEBUG jde adresu přepsat argumentem
    /// `-Skrbla.apiURL http://localhost/skrbla/api/v1`.
    static var baseURL: URL {
        #if DEBUG
        if let custom = UserDefaults.standard.string(forKey: "Skrbla.apiURL"), let url = URL(string: custom) { return url }
        #endif
        return URL(string: "https://skrbla.cz/api/v1")!
    }

    /// Web Skrbly, API leží v jeho složce `api/v1`.
    static var siteURL: URL { baseURL.deletingLastPathComponent().deletingLastPathComponent() }

    /// Stránka webu do prohlížeče. Adresu složenou relativně iOS neotevře, musí být celá.
    static func page(_ path: String) -> URL? { URL(string: path, relativeTo: siteURL)?.absoluteURL }
}

@MainActor
final class ServerSession: ObservableObject {
    static let shared = ServerSession()

    private struct Stored: Codable {
        var user: ServerUser
        var accessToken: String
        var refreshToken: String
    }

    private struct ErrorBody: Decodable {
        struct Detail: Decodable {
            var code: String
            var message: String
            var approval: PhoneApproval?
        }
        var error: Detail
    }

    struct Empty: Decodable {}

    @Published private(set) var user: ServerUser?
    private var stored: Stored? {
        didSet {
            vault.save(stored.flatMap { try? JSONEncoder().encode($0) })
            isUnreadable = false
            if user != stored?.user { user = stored?.user }
        }
    }
    private let vault: SessionVault
    /// Uložené přihlášení se nepodařilo přečíst. Neznamená to, že tam není.
    private var isUnreadable = false
    /// Souběžné požadavky čekají na jedno obnovení, starý token platí jen jednou.
    private var refreshing: Task<Stored, Error>?
    private var registeredPush: String?
    private let http: URLSession
    /// Přílohy: na pomalé síti smí být delší ticho.
    private let mediaHTTP: URLSession

    init(vault: SessionVault = .keychain, configuration: URLSessionConfiguration = .ephemeral, defaults: UserDefaults = .standard) {
        self.vault = vault
        configuration.timeoutIntervalForRequest = 15
        http = URLSession(configuration: configuration)
        configuration.timeoutIntervalForRequest = 60
        mediaHTTP = URLSession(configuration: configuration)
        let saved = vault.load()
        isUnreadable = saved == .unreadable
        if defaults.bool(forKey: "Skrbla.isLoggedIn") {
            if case .login(let data) = saved { stored = try? JSONDecoder().decode(Stored.self, from: data) }
            user = stored?.user
        } else if !isUnreadable {
            // Keychain přežije smazání aplikace, přihlášení v ní ne. Co nejde přečíst, se ale maže omylem:
            // než se telefon po zapnutí poprvé odemkne, tváří se odhlášeně i nastavení.
            vault.save(nil)
        }
    }

    /// Telefon žádné přihlášení k serveru nemá. Buď ho server ukončil, nebo se do telefonu nedostalo ze zálohy.
    var isSignedOut: Bool { stored == nil && !isUnreadable }

    /// Zeptá se serveru, jestli přihlášení ještě platí. Když ho server odmítne, změní se `isSignedOut`.
    func verify() async {
        let _: Empty? = try? await send("GET", "login-requests")
    }

    // MARK: - Účet

    @discardableResult
    func logIn(email: String, password: String) async throws -> ServerUser {
        try await authenticate("auth/login", ["email": email, "password": password])
    }

    /// Pustil nás už starý telefon? `nil` = ještě neodpověděl.
    func finishLogIn(_ approval: PhoneApproval) async throws -> ServerUser? {
        struct Progress: Decodable { var status: String? }
        let data = try await perform("POST", "auth/login/approval", query: [:], body: [
            "id": approval.id, "secret": approval.secret, "device_id": Self.deviceID
        ], token: nil)
        if try Self.decode(Progress.self, data).status == "pending" { return nil }
        return try open(data)
    }

    func recover(_ approval: PhoneApproval, code: String) async throws -> ServerUser {
        try await authenticate("auth/login/recover", ["id": approval.id, "secret": approval.secret, "code": code])
    }

    @discardableResult
    func register(firstName: String, lastName: String, email: String, password: String) async throws -> ServerUser {
        try await authenticate("auth/register", [
            "first_name": firstName, "last_name": lastName, "email": email, "password": password
        ])
    }

    @discardableResult
    func logIn(apple identity: AppleIdentity) async throws -> ServerUser {
        try await authenticate("auth/apple", [
            "id_token": identity.token, "nonce": identity.nonce,
            "first_name": identity.givenName, "last_name": identity.familyName
        ])
    }

    @discardableResult
    func logIn(google ticket: GoogleTicket) async throws -> ServerUser {
        try await authenticate("auth/google", ["ticket": ticket.ticket, "verifier": ticket.verifier])
    }

    func logOut() {
        let old = stored
        let renewal = refreshing
        end()
        guard let old else { return }
        // Nejlepší snaha: server zruší token a přestane na tohle zařízení posílat pushe. Kdyby se to
        // nedozvěděl, od oznámení se telefon odhlásí i sám (`AppDelegate.accountChanged`).
        Task {
            _ = try? await Self.renewing(old.accessToken) { token in
                try await perform("POST", "auth/logout", query: [:], body: nil, token: token)
            } renew: {
                // Obnovení, které už běželo, starý token spotřebovalo.
                if let renewal { return try await renewal.value.accessToken }
                return try await renew(old).accessToken
            }
        }
    }

    private func end() {
        stored = nil
        registeredPush = nil
        resetStores()
        ChatMediaCache.clear()
    }

    /// Co patří účtu a není v `FinanceStore`.
    private func resetStores() {
        ChatStore.shared.reset()
        LoginRequests.shared.reset()
        LoginProtection.shared.reset()
    }

    /// Nahraje profilovou fotku, bez dat ji smaže.
    func setAvatar(_ jpeg: Data?) async throws {
        struct Body: Decodable { var user: ServerUser }
        let body: Body
        if let jpeg {
            body = try await upload("me/avatar", files: [
                ServerUpload(name: "avatar", filename: "avatar.jpg", type: "image/jpeg", source: .data(jpeg))
            ])
        } else {
            body = try await send("DELETE", "me/avatar")
        }
        if stored?.user.id == body.user.id { stored?.user = body.user }
    }

    private func authenticate(_ path: String, _ fields: [String: String]) async throws -> ServerUser {
        var body: [String: Any] = fields
        body["device_id"] = Self.deviceID
        return try open(await perform("POST", path, query: [:], body: body, token: nil))
    }

    private func open(_ data: Data) throws -> ServerUser {
        let result = try decodeAuth(data)
        resetStores()
        registeredPush = nil
        stored = result
        return result.user
    }

    private struct AuthBody: Decodable {
        var user: ServerUser
        var accessToken: String
        var refreshToken: String
    }

    private func decodeAuth(_ data: Data) throws -> Stored {
        let body = try Self.decode(AuthBody.self, data)
        return Stored(user: body.user, accessToken: body.accessToken, refreshToken: body.refreshToken)
    }

    // MARK: - Push

    /// Spáruje FCM token s přihlášeným účtem.
    func registerPush(_ token: String?) async {
        guard let token, !token.isEmpty, let user, registeredPush != token else { return }
        var environment = "production"
        #if DEBUG
        environment = "development"
        #endif
        let result: Empty? = try? await send("POST", "devices/fcm-token", body: [
            "token": token, "device_uuid": Self.deviceID, "platform": "ios", "environment": environment
        ])
        if result != nil, self.user?.id == user.id { registeredPush = token }
    }

    private static var deviceID: String {
        let key = "Skrbla.deviceID"
        if let id = UserDefaults.standard.string(forKey: key) { return id }
        let id = UUID().uuidString.lowercased()
        UserDefaults.standard.set(id, forKey: key)
        return id
    }

    // MARK: - Volání

    /// Požadavek pod přihlášeným účtem. Vypršelý token jednou obnoví.
    func send<T: Decodable>(
        _ method: String, _ path: String, query: [String: String] = [:], body: [String: Any]? = nil
    ) async throws -> T {
        let data = try await authorized { token in
            try await perform(method, path, query: query, body: body, token: token)
        }
        return try Self.decode(T.self, data)
    }

    /// Odešle formulář se soubory. `progress` dostává podíl 0 až 1.
    func upload<T: Decodable>(
        _ path: String, fields: [String: String] = [:], files: [ServerUpload], progress: (@Sendable (Double) -> Void)? = nil
    ) async throws -> T {
        let boundary = "skrbla-\(UUID().uuidString)"
        let form = try await Task.detached { try Self.writeForm(fields: fields, files: files, boundary: boundary) }.value
        defer { try? FileManager.default.removeItem(at: form) }
        let data = try await authorized { token in
            var request = Self.request("POST", path, token: token)
            request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
            return try await Self.respond {
                try await mediaHTTP.upload(for: request, fromFile: form, delegate: progress.map(UploadProgress.init))
            }
        }
        return try Self.decode(T.self, data)
    }

    /// Stáhne soubor do `target`.
    func download(_ path: String, query: [String: String], to target: URL) async throws {
        let data = try await authorized { token in
            let request = Self.request("GET", path, query: query, token: token)
            return try await Self.respond { try await mediaHTTP.data(for: request) }
        }
        try FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: target, options: .atomic)
    }

    private func authorized(_ call: (_ token: String) async throws -> Data) async throws -> Data {
        guard let session = stored else { throw ServerError.signedOut }
        return try await Self.renewing(session.accessToken, call: call) {
            try await refresh(replacing: session)
            guard let renewed = stored, renewed.user.id == session.user.id else { throw ServerError.signedOut }
            return renewed.accessToken
        }
    }

    /// Zavolá server a po vypršelém přihlášení to jednou zkusí znovu s čerstvým.
    static func renewing<Answer>(
        _ token: String, call: (_ token: String) async throws -> Answer, renew: () async throws -> String
    ) async throws -> Answer {
        do {
            return try await call(token)
        } catch let error as ServerError where error.status == 401 {
            return try await call(renew())
        }
    }

    /// Formulář jde na disk, video by v paměti zabralo desítky MB.
    nonisolated private static func writeForm(fields: [String: String], files: [ServerUpload], boundary: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "upload-\(UUID().uuidString)")
        FileManager.default.createFile(atPath: url.path, contents: nil)
        let handle = try FileHandle(forWritingTo: url)
        defer { try? handle.close() }
        for (name, value) in fields {
            try handle.write(contentsOf: Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n".utf8))
        }
        for file in files {
            try handle.write(contentsOf: Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(file.name)\"; filename=\"\(file.filename)\"\r\nContent-Type: \(file.type)\r\n\r\n".utf8))
            switch file.source {
            case .data(let data): try handle.write(contentsOf: data)
            case .file(let source): try handle.write(contentsOf: Data(contentsOf: source, options: .mappedIfSafe))
            }
            try handle.write(contentsOf: Data("\r\n".utf8))
        }
        try handle.write(contentsOf: Data("--\(boundary)--\r\n".utf8))
        return url
    }

    private final class UploadProgress: NSObject, URLSessionTaskDelegate {
        let report: @Sendable (Double) -> Void

        init(_ report: @escaping @Sendable (Double) -> Void) { self.report = report }

        func urlSession(_ session: URLSession, task: URLSessionTask, didSendBodyData bytesSent: Int64, totalBytesSent: Int64, totalBytesExpectedToSend: Int64) {
            if totalBytesExpectedToSend > 0 { report(Double(totalBytesSent) / Double(totalBytesExpectedToSend)) }
        }
    }

    private func refresh(replacing old: Stored) async throws {
        // Obnovil ho už jiný požadavek.
        guard stored?.accessToken == old.accessToken else { return }
        if let refreshing { return _ = try await refreshing.value }
        let task = Task { @MainActor in
            // Zavřít aplikaci uprostřed výměny znamená přijít o odpověď s novým přihlášením.
            let release = Self.stayAwake()
            defer {
                refreshing = nil
                release()
            }
            do {
                let renewed = try await renew(old)
                // Mezitím se uživatel mohl odhlásit.
                if stored?.accessToken == old.accessToken { stored = renewed }
                return renewed
            } catch let error as ServerError where error.code == "invalid_refresh" {
                // Jen tohle řekne server Skrbly. Jiná 401 může být třeba z Wi-Fi v hotelu.
                if stored?.accessToken == old.accessToken { end() }
                throw ServerError.signedOut
            }
        }
        refreshing = task
        _ = try await task.value
    }

    /// Systém nechá aplikaci i na pozadí doběhnout. Vrací, čím se to ukončí.
    private static func stayAwake() -> () -> Void {
        let app = UIApplication.shared
        var task = UIBackgroundTaskIdentifier.invalid
        let end = {
            guard task != .invalid else { return }
            app.endBackgroundTask(task)
            task = .invalid
        }
        task = app.beginBackgroundTask(withName: "session-refresh") { end() }
        return end
    }

    private func renew(_ old: Stored) async throws -> Stored {
        try decodeAuth(await perform("POST", "auth/refresh", query: [:], body: ["refresh_token": old.refreshToken], token: nil))
    }

    private func perform(
        _ method: String, _ path: String, query: [String: String], body: [String: Any]?, token: String?
    ) async throws -> Data {
        var request = Self.request(method, path, query: query, token: token)
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        return try await Self.respond { try await http.data(for: request) }
    }

    private static func request(_ method: String, _ path: String, query: [String: String] = [:], token: String?) -> URLRequest {
        var url = ServerConfig.baseURL.appending(path: path)
        if !query.isEmpty {
            url.append(queryItems: query.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) })
        }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        return request
    }

    /// Čím se telefon představuje, třeba „Skrbla/0.1.0 (iPhone19,2; iOS 27.2)“. Na webu je podle toho v profilu
    /// vidět, kde všude je účet přihlášený. Posílá se jen model, v názvu telefonu bývá jméno člověka.
    private static let userAgent: String = {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
        #if targetEnvironment(simulator)
        let model = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] ?? "iPhone"
        #else
        var system = utsname()
        uname(&system)
        let model = withUnsafeBytes(of: &system.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        #endif
        return "Skrbla/\(version) (\(model); iOS \(UIDevice.current.systemVersion))"
    }()

    /// Vrátí tělo úspěšné odpovědi, všechno ostatní je `ServerError`.
    private static func respond(_ call: () async throws -> (Data, URLResponse)) async throws -> Data {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await call()
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as URLError where error.code == .cancelled {
            throw CancellationError()
        } catch {
            throw ServerError.offline
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            if let detail = try? decode(ErrorBody.self, data).error {
                if let approval = detail.approval { throw approval }
                throw ServerError(status: status, code: detail.code, message: detail.message)
            }
            throw ServerError(status: status, code: "http_\(status)", message: "Server vrátil chybu. Zkus to za chvíli.")
        }
        return data
    }

    nonisolated static func decode<T: Decodable>(_ type: T.Type, _ data: Data) throws -> T {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        decoder.dateDecodingStrategy = .iso8601
        do {
            return try decoder.decode(type, from: data)
        } catch {
            throw ServerError(status: 0, code: "bad_response", message: "Server poslal nečekanou odpověď.")
        }
    }
}

/// Kde přihlášení přečká vypnutí aplikace. Testy si dosadí vlastní.
struct SessionVault {
    enum Content: Equatable { case login(Data), nothing, unreadable }

    var load: () -> Content
    var save: (Data?) -> Void

    static let keychain = SessionVault(load: Keychain.load, save: Keychain.save)
}

/// Jediná položka: přihlášení k serveru. Nezálohuje se na jiná zařízení.
private enum Keychain {
    private static var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "com.hajecek.Skrbla.session",
         kSecAttrAccount as String: "server"]
    }

    static func load() -> SessionVault.Content {
        var result: CFTypeRef?
        let request = query.merging([kSecReturnData as String: true]) { $1 }
        switch SecItemCopyMatching(request as CFDictionary, &result) {
        case errSecSuccess: return (result as? Data).map { .login($0) } ?? .nothing
        case errSecItemNotFound: return .nothing
        default: return .unreadable
        }
    }

    static func save(_ data: Data?) {
        guard let data else {
            SecItemDelete(query as CFDictionary)
            return
        }
        let value: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        // Přepíše se na místě. Kdyby se smazalo a založilo znovu, mohla by aplikace skončit mezi tím.
        if SecItemUpdate(query as CFDictionary, value as CFDictionary) == errSecItemNotFound {
            SecItemAdd(query.merging(value) { $1 } as CFDictionary, nil)
        }
    }
}
