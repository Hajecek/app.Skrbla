//
//  AppDelegate.swift
//  Skrbla
//
//  Push jako Provikart: FCM token se bere až PO reálném APNS tokenu.
//

import FirebaseAuth
import FirebaseCore
import FirebaseMessaging
import SwiftUI
import UserNotifications

/// Jestli oznámení povolil systém. Dokud se nikdo nezeptal, chybí.
private let notificationsEnabledKey = "Skrbla.notificationsEnabled"
private let notificationsWantedKey = "settings.notifications.general"
/// Token dosloužil, ale Firebase ho ještě nezrušila.
private let tokenRetiredKey = "Skrbla.notificationsTokenRetired"
private let loggedInKey = "Skrbla.isLoggedIn"

/// Co oznámení potřebují od telefonu a od Firebase. Testy si dosadí vlastní.
struct PushDesk {
    /// Povolil je systém? `nil` = ještě se neptal.
    var isAllowed: @MainActor () async -> Bool?
    var ask: @MainActor () async -> Bool
    /// Přihlásí telefon k oznámením. Token přijde později do `AppDelegate`.
    var signOn: @MainActor () -> Void
    var signOff: @MainActor () -> Void
    /// Zneplatní token, podle kterého telefon zná server. `false` = Firebase se o tom nedozvěděla.
    var dropToken: @MainActor (_ done: @escaping @MainActor (Bool) -> Void) -> Void
    /// Uklidí oznámení, která už v telefonu leží. Zprávu o odhlášení na dálku umí nechat.
    var clearDelivered: @MainActor (_ keepsSignOut: Bool) async -> Void
}

extension PushDesk {
    /// Skutečný telefon.
    static let live = PushDesk(
        isAllowed: {
            switch await UNUserNotificationCenter.current().notificationSettings().authorizationStatus {
            case .authorized, .provisional, .ephemeral: true
            case .denied: false
            default: nil
            }
        },
        ask: { (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge, .sound])) ?? false },
        signOn: { UIApplication.shared.registerForRemoteNotifications() },
        signOff: { UIApplication.shared.unregisterForRemoteNotifications() },
        dropToken: { done in
            guard FirebaseApp.app() != nil else { return done(true) }
            Messaging.messaging().deleteToken { error in
                Task { @MainActor in done(PushDesk.isTokenGone(after: error)) }
            }
        },
        clearDelivered: { keepsSignOut in
            let center = UNUserNotificationCenter.current()
            let old = await center.deliveredNotifications()
                .filter { !keepsSignOut || !AuthState.isSignOut($0.request.content.userInfo) }
            center.removeDeliveredNotifications(withIdentifiers: old.map(\.request.identifier))
        }
    )

    /// Vlastní chybu hlásí Firebase, když není co rušit. Každá jiná znamená, že se k ní požadavek nedostal.
    static func isTokenGone(after error: Error?) -> Bool { error == nil || error is MessagingError }
}

class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate, MessagingDelegate, ObservableObject {
    /// Jak dopadlo přepnutí oznámení. `blocked` = zakázal je systém a vrátit se dají jen v jeho nastavení.
    enum NotificationAnswer { case on, off, blocked }

    @Published private(set) var fcmToken: String?
    /// Co ukazuje přepínač v Nastavení: uživatel oznámení chce a systém je povolil.
    @Published private(set) var areNotificationsOn = false

    private let desk: PushDesk
    private let defaults: UserDefaults
    private var lastPrintedToken: String?
    private var hasRealAPNSToken = false

    init(desk: PushDesk, defaults: UserDefaults) {
        self.desk = desk
        self.defaults = defaults
        super.init()
        areNotificationsOn = wantsNotifications && wasAllowed
    }

    override convenience init() { self.init(desk: .live, defaults: .standard) }

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        guard Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") != nil else {
            return true
        }

        FirebaseConfiguration.shared.setLoggerLevel(.min)
        FirebaseApp.configure()

        Messaging.messaging().delegate = self
        UNUserNotificationCenter.current().delegate = self

        Task { await refreshNotifications() }

        return true
    }

    func application(
        _ app: UIApplication,
        open url: URL,
        options: [UIApplication.OpenURLOptionsKey: Any] = [:]
    ) -> Bool {
        guard FirebaseApp.app() != nil else { return false }
        return Auth.auth().canHandle(url)
    }

    // MARK: - Komu oznámení chodí

    /// Přepínač „Obecná oznámení“. Kdo na něj nesáhl, oznámení chce.
    private(set) var wantsNotifications: Bool {
        get { defaults.object(forKey: notificationsWantedKey) as? Bool ?? true }
        set { defaults.set(newValue, forKey: notificationsWantedKey) }
    }

    /// Oznámení patří účtu. Po odhlášení by na telefon dál chodila z toho starého.
    private var hasRecipient: Bool { wantsNotifications && defaults.bool(forKey: loggedInKey) }

    /// Co systém odpověděl naposledy. Přepínač může být napřed, dokud je přes něj systémové okno.
    private var wasAllowed: Bool { defaults.bool(forKey: notificationsEnabledKey) }

    private var isTokenRetired: Bool {
        get { defaults.bool(forKey: tokenRetiredKey) }
        set { defaults.set(newValue, forKey: tokenRetiredKey) }
    }

    /// Srovná přihlášení telefonu s účtem, s přepínačem a s povolením v systému. Na nic se neptá.
    func refreshNotifications() async {
        apply(isAllowed: await desk.isAllowed())
    }

    /// Odhlášení, přihlášení i výměna účtu. Zprávy předchozího účtu nemají v telefonu co dělat
    /// a jeho token končí hned, jinak by se ještě stihl poslat serveru pod tím novým.
    @discardableResult
    func accountChanged() -> Task<Void, Never> {
        retireToken()
        // Proč je telefon odhlášený, má zůstat k přečtení do dalšího přihlášení.
        let keepsSignOut = !defaults.bool(forKey: loggedInKey)
        return Task {
            await desk.clearDelivered(keepsSignOut)
            await refreshNotifications()
        }
    }

    /// Bez signálu starý token nezanikne. Po návratu do aplikace se zruší znovu.
    func retryTokenDrop() {
        if isTokenRetired { settle() }
    }

    /// Přepnutí v Nastavení a souhlas v úvodu. Zapnutí se zeptá systému, vypnutí telefon odhlásí.
    @discardableResult
    func setNotifications(_ isOn: Bool) async -> NotificationAnswer {
        if isOn != wantsNotifications {
            wantsNotifications = isOn
            retireToken()
        }
        // Přepínač zůstane, kam ho prst dal, i když je přes něj ještě systémové okno.
        areNotificationsOn = isOn
        guard isOn else {
            settle()
            return .off
        }
        let isBlocked = await desk.isAllowed() == false
        apply(isAllowed: await desk.ask())
        return areNotificationsOn ? .on : isBlocked ? .blocked : .off
    }

    private func apply(isAllowed: Bool?) {
        if let isAllowed { defaults.set(isAllowed, forKey: notificationsEnabledKey) }
        areNotificationsOn = wantsNotifications && isAllowed == true
        settle()
    }

    /// Token končí s každým přepnutím i s každým účtem. Server by na něj posílal dál a Firebase by ho
    /// příště vrátila z paměti, i kdyby už nikam nevedl nebo ho server znal u někoho jiného.
    private func retireToken() {
        isTokenRetired = true
        fcmToken = nil
    }

    /// Přihlásí telefon k oznámením, nebo ho odhlásí. Dokud starý token platí, zůstane odhlášený,
    /// jinak by novému účtu chodila i oznámení toho předchozího.
    private func settle() {
        guard isTokenRetired else {
            if !hasRecipient { desk.signOff() } else if wasAllowed { desk.signOn() }
            return
        }
        desk.signOff()
        desk.dropToken { [weak self] isDropped in
            guard let self, isDropped, isTokenRetired else { return }
            isTokenRetired = false
            settle()
        }
    }

    private var takesToken: Bool { hasRecipient && !isTokenRetired }

    /// Token od Firebase. Po vypnutí ani po odhlášení se nebere, i kdyby byl zrovna na cestě.
    func receive(_ token: String?) {
        guard takesToken else { return }
        fcmToken = token
        printTokenOnce(token)
    }

    // MARK: - Doručování

    func application(
        _ application: UIApplication,
        didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
    ) {
        // Vypnuto nebo odhlášeno dřív, než telefon stačil odpovědět.
        guard takesToken else { return }
        // Stejně jako Provikart – nejdřív APNS, teprve pak FCM token.
        Messaging.messaging().apnsToken = deviceToken
        hasRealAPNSToken = true
        lastPrintedToken = nil

        // Po navázání APNS vždy znovu načti FCM token (ten dřívější bez APNS push nedoručí).
        Messaging.messaging().token { [weak self] token, error in
            DispatchQueue.main.async {
                guard error == nil, let self, self.takesToken else { return }
                self.receive(token)
                self.subscribeToAllUsers()
            }
        }
    }

    func application(
        _ application: UIApplication,
        didFailToRegisterForRemoteNotificationsWithError error: Error
    ) {
        hasRealAPNSToken = false
    }

    func subscribeToAllUsers() {
        Messaging.messaging().subscribe(toTopic: "all_users") { _ in }
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        let userInfo = notification.request.content.userInfo
        NotificationCenter.default.post(
            name: Notification.Name("didReceiveRemoteNotification"),
            object: nil,
            userInfo: userInfo as? [String: Any]
        )
        if LoginRequests.isLogin(userInfo) {
            Task { @MainActor in
                // Žádost se rovnou otevře, oznámení zbývá jen pro případ, že ji server nevydal.
                completionHandler(await LoginRequests.shared.refresh() ? [] : [.banner, .list, .sound])
            }
            return
        }
        if let person = ChatStore.person(from: userInfo) {
            Task { @MainActor in
                // Zpráva v otevřeném chatu se ukáže sama.
                let isOpen = ChatStore.shared.visiblePersonID == person.id
                completionHandler(isOpen ? [] : [.banner, .list, .sound, .badge])
                await ChatStore.shared.refreshCounts()
            }
            return
        }
        completionHandler([.banner, .list, .sound, .badge])
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let userInfo = response.notification.request.content.userInfo
        NotificationCenter.default.post(
            name: Notification.Name("didReceiveRemoteNotification"),
            object: nil,
            userInfo: userInfo as? [String: Any]
        )
        if let person = ChatStore.person(from: userInfo) {
            Task { @MainActor in ChatStore.shared.pendingPerson = person }
        }
        if LoginRequests.isLogin(userInfo) {
            Task {
                await LoginRequests.shared.refresh()
                // Kdo klepne na oznámení, chce odpovědět, i když žádost předtím shrnul.
                LoginRequests.shared.restore()
            }
        }
        completionHandler()
    }

    func application(
        _ application: UIApplication,
        didReceiveRemoteNotification userInfo: [AnyHashable: Any],
        fetchCompletionHandler completionHandler: @escaping (UIBackgroundFetchResult) -> Void
    ) {
        NotificationCenter.default.post(
            name: Notification.Name("didReceiveRemoteNotification"),
            object: nil,
            userInfo: userInfo as? [String: Any]
        )
        if AuthState.isSignOut(userInfo) {
            Task { @MainActor in
                guard await AuthState.shared.leaveIfSignedOut() else { return completionHandler(.noData) }
                // Na pozadí nemusí být žádná obrazovka, která by si odhlášení všimla.
                WidgetSync.shared.start(store: .shared, isSignedIn: false)
                await LiveActivityManager.shared.signOut()
                await accountChanged().value
                completionHandler(.newData)
            }
            return
        }
        if ChatStore.person(from: userInfo) != nil {
            Task { @MainActor in
                // Dotaz na server pisateli potvrdí doručení, i když je aplikace na pozadí.
                await ChatStore.shared.refreshCounts()
                completionHandler(.newData)
            }
            return
        }
        completionHandler(.newData)
    }

    func messaging(_ messaging: Messaging, didReceiveRegistrationToken fcmToken: String?) {
        // Nevypsat token bez APNS – ten z Firebase Console nedoručí notifikaci.
        guard hasRealAPNSToken, Messaging.messaging().apnsToken != nil else { return }
        DispatchQueue.main.async { self.receive(fcmToken) }
    }

    private func printTokenOnce(_ token: String?) {
        guard let token, !token.isEmpty, token != lastPrintedToken else { return }
        lastPrintedToken = token
        print(token)
    }
}
