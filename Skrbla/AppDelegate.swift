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

private let onboardingCompletedKey = "Skrbla.hasCompletedOnboarding"
/// Jestli oznámení povolil systém. Dokud se nikdo nezeptal, chybí.
private let notificationsEnabledKey = "Skrbla.notificationsEnabled"
private let notificationsWantedKey = "settings.notifications.general"

/// Co oznámení potřebují od telefonu a od Firebase. Testy si dosadí vlastní.
struct PushDesk {
    /// Povolil je systém? `nil` = ještě se neptal.
    var isAllowed: @MainActor () async -> Bool?
    var ask: @MainActor () async -> Bool
    /// Přihlásí telefon k oznámením. Token přijde později do `AppDelegate`.
    var signOn: @MainActor () -> Void
    var signOff: @MainActor () -> Void
    /// Zneplatní token, podle kterého telefon zná server.
    var dropToken: @MainActor () -> Void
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
        dropToken: {
            guard FirebaseApp.app() != nil else { return }
            Messaging.messaging().deleteToken { _ in }
        }
    )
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
        areNotificationsOn = wantsNotifications && defaults.bool(forKey: notificationsEnabledKey)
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

        if defaults.bool(forKey: onboardingCompletedKey) {
            Task { await refreshNotifications() }
        }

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

    // MARK: - Přepínač oznámení

    /// Přepínač „Obecná oznámení“. Kdo na něj nesáhl, oznámení chce.
    private(set) var wantsNotifications: Bool {
        get { defaults.object(forKey: notificationsWantedKey) as? Bool ?? true }
        set { defaults.set(newValue, forKey: notificationsWantedKey) }
    }

    /// Srovná přihlášení telefonu s přepínačem a s povolením v systému. Na nic se neptá.
    func refreshNotifications() async {
        apply(isAllowed: await desk.isAllowed())
    }

    /// Přepnutí v Nastavení a souhlas v úvodu. Zapnutí se zeptá systému, vypnutí telefon odhlásí.
    @discardableResult
    func setNotifications(_ isOn: Bool) async -> NotificationAnswer {
        if isOn != wantsNotifications {
            wantsNotifications = isOn
            // Starý token končí při každém přepnutí. Po vypnutí by na něj server posílal dál a po zapnutí
            // by ho Firebase vrátila z paměti, i kdyby už nikam nevedl.
            desk.dropToken()
            fcmToken = nil
        }
        // Přepínač zůstane, kam ho prst dal, i když je přes něj ještě systémové okno.
        areNotificationsOn = isOn
        guard isOn else {
            desk.signOff()
            return .off
        }
        let isBlocked = await desk.isAllowed() == false
        apply(isAllowed: await desk.ask())
        return areNotificationsOn ? .on : isBlocked ? .blocked : .off
    }

    private func apply(isAllowed: Bool?) {
        if let isAllowed { defaults.set(isAllowed, forKey: notificationsEnabledKey) }
        areNotificationsOn = wantsNotifications && isAllowed == true
        if areNotificationsOn { desk.signOn() } else if !wantsNotifications { desk.signOff() }
    }

    /// Token od Firebase. Po vypnutí se nebere, i kdyby byl zrovna na cestě.
    func receive(_ token: String?) {
        guard wantsNotifications else { return }
        fcmToken = token
        printTokenOnce(token)
    }

    // MARK: - Doručování

    func application(
        _ application: UIApplication,
        didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
    ) {
        // Vypnuto dřív, než telefon stačil odpovědět.
        guard wantsNotifications else { return }
        // Stejně jako Provikart – nejdřív APNS, teprve pak FCM token.
        Messaging.messaging().apnsToken = deviceToken
        hasRealAPNSToken = true
        lastPrintedToken = nil

        // Po navázání APNS vždy znovu načti FCM token (ten dřívější bez APNS push nedoručí).
        Messaging.messaging().token { [weak self] token, error in
            DispatchQueue.main.async {
                guard error == nil, let self, self.wantsNotifications else { return }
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
