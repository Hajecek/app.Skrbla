//
//  SkrblaApp.swift
//  Skrbla
//

import FirebaseAuth
import FirebaseCore
import SwiftUI

private let appearanceModeKey = "settings.appearance.mode"

@main
struct SkrblaApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @StateObject private var authState = AuthState.shared
    @StateObject private var sessionUnlock = SessionUnlockState()
    @ObservedObject private var serverSession = ServerSession.shared
    @State private var loginRequests = LoginRequests.shared
    @State private var ownerCheck = OwnerCheck.shared
    @AppStorage(appearanceModeKey) private var appearanceModeRaw: String = "system"
    /// Úvod s maskotem už proběhl.
    @State private var launchFinished = false
    /// LaunchView zůstává i po odemčení, dokud se nerozplyne.
    @State private var showsCover = true
    /// Každé zamčení dostane novou obrazovku, aby nezdědila stav té rozplynuté.
    @State private var coverID = 0
    /// Uvítací obrazovka zůstává i po přihlášení, dokud se maskoti nedoradují.
    @State private var showsWelcome = false
    /// Úvod už nastoupil a obsah se pod ním může postavit.
    @State private var buildsContent = false
    @State private var backgroundedAt: Date?
    /// Aplikace už byla od posledního odemčení aktivní. Face ID ji nechá inactive ještě
    /// chvíli po ověření a kryt by jinak problikl přes právě odemčený obsah.
    @State private var wasActiveSinceUnlock = false
    /// Přidání vyžádané z ovládacího prvku nebo živé aktivity, čeká na odemčení.
    @State private var pendingAdd = false
    /// Vyplnění rozpočtu vyžádané z widgetu, také čeká na odemčení.
    @State private var pendingBudget = false
    @Environment(\.scenePhase) private var scenePhase

    /// Po kolika sekundách na pozadí se aplikace zamkne.
    private let lockDelay: TimeInterval = 5

    /// Zámek chrání až hotový účet. Přihlášení a onboarding nic soukromého neukazují.
    private var isLocked: Bool {
        authState.isLoggedIn && authState.hasSeenIntro && sessionUnlock.needsVerification
    }

    /// Přes všechno ostatní je ještě zámek nebo startovací obrazovka.
    private var isCovered: Bool { isLocked || showsCover }

    /// Zakrývá se už při vytažení do přepínače aplikací, kdy je scéna teprve inactive.
    /// Zámek a úvod obsah kryjí samy a výzva Face ID nad nimi také přepíná na inactive.
    private var needsPrivacyCover: Bool {
        guard authState.isLoggedIn, authState.hasSeenIntro, !isLocked, !showsCover else { return false }
        return scenePhase == .background || (scenePhase == .inactive && wasActiveSinceUnlock && !ownerCheck.isRunning)
    }

    /// Server účet odhlásil. Pod zámkem to počká, odemčení na přihlášení naváže samo.
    private var leavesAccount: Bool { authState.hasLostSession && !isCovered }

    /// Někdo se přihlašuje a čeká, až ho tenhle telefon pustí.
    private var showsLoginRequest: Bool {
        authState.isLoggedIn && authState.hasSeenIntro && !showsWelcome && !isCovered
            && loginRequests.request != nil && !loginRequests.isMinimized
    }

    private var preferredColorScheme: ColorScheme? {
        switch appearanceModeRaw {
        case "light": return .light
        case "dark": return .dark
        default: return nil
        }
    }

    /// Domovská obrazovka se po úvodu odkryje stejně jako po odemčení. Kdo ale cestou aplikaci opustil
    /// a už se neověřil, narazí nejdřív na zámek.
    private func finishOnboarding() {
        authState.finishIntro()
        // Další účet má svůj úvod a obsah se pod ním zase staví, až nastoupí.
        buildsContent = false
        // O oznámení si řekl úvod, tady už se jen přihlásí zařízení, které je má povolené.
        Task { await appDelegate.refreshNotifications() }
    }

    /// Obsah a přes něj úvod. Pro obsah je to jen další kryt jako zámek: čeká pod ním hotový,
    /// ať po posledním ťuknutí není na co čekat, a do odkrytí se nijak neprojeví.
    @ViewBuilder
    private var account: some View {
        if authState.hasSeenIntro || buildsContent {
            ContentView()
                .id(authState.accountSwitches)
                .environment(\.sessionUnlocked, sessionUnlock.isUnlocked && authState.hasSeenIntro)
                .environment(\.launchCoverShown, isCovered || !authState.hasSeenIntro)
                .accessibilityHidden(!authState.hasSeenIntro)
        }
        if !authState.hasSeenIntro {
            OnboardingView(onSettled: { buildsContent = true }, onFinish: finishOnboarding)
                .zIndex(1)
        }
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                // Obsah se chystá už pod úvodní obrazovkou, ať je po odemčení hned hotový.
                // Po přihlášení ale až po oslavě na uvítací obrazovce, stavba obsahu by ji zasekla.
                if !authState.isLoggedIn || showsWelcome {
                    Color.clear
                } else {
                    account
                }

                if !authState.isLoggedIn || showsWelcome {
                    WelcomeView { showsWelcome = false }
                        .onAppear { showsWelcome = true }
                        .transition(.opacity.animation(.easeInOut(duration: 0.4)))
                        .zIndex(2)
                }

                if isCovered {
                    LaunchView(locked: isLocked, coldStart: !launchFinished) { [coverID] in
                        // Odemknout smí jen obrazovka, která patří k poslednímu zamčení.
                        guard coverID == self.coverID else { return }
                        showsCover = true
                        launchFinished = true
                        wasActiveSinceUnlock = UIApplication.shared.applicationState == .active
                        if isLocked { ownerCheck.passed() }
                        authState.leaveLostAccount()
                        if authState.isLoggedIn { sessionUnlock.unlock() }
                    } onHidden: { [coverID] in
                        if coverID == self.coverID { showsCover = false }
                    }
                    .id(coverID)
                    // Rozplyne se sama, zamknout se musí okamžitě.
                    .transition(.identity)
                    .zIndex(3)
                }
            }
            .preferredColorScheme(preferredColorScheme)
            .animation(.easeInOut(duration: 0.25), value: authState.isLoggedIn)
            .animation(.easeInOut(duration: 0.25), value: authState.hasSeenIntro)
            .onOpenURL { url in
                if url == SkrblaLink.add {
                    pendingAdd = true
                    return
                }
                if url == SkrblaLink.budget {
                    pendingBudget = true
                    return
                }
                guard FirebaseApp.app() != nil else { return }
                _ = Auth.auth().canHandle(url)
            }
            .environmentObject(authState)
            .environmentObject(appDelegate)
            .environmentObject(sessionUnlock)
            .environmentObject(FinanceStore.shared)
            .environment(\.sessionUnlocked, sessionUnlock.isUnlocked)
            .environment(\.launchCoverShown, isCovered)
            .environment(\.pendingAdd, $pendingAdd)
            .environment(\.pendingBudget, $pendingBudget)
            .onAppear {
                if !authState.isLoggedIn { sessionUnlock.lock(needsVerification: false) }
                LiveActivityManager.shared.start(store: .shared, isSignedIn: authState.showsFinance)
                FinanceSync.shared.start()
            }
            .onChange(of: authState.isLoggedIn) { _, isLoggedIn in
                if isLoggedIn {
                    // Kdo se právě přihlásil, nemusí se hned ověřovat znovu.
                    sessionUnlock.unlock()
                } else {
                    sessionUnlock.lock(needsVerification: false)
                }
            }
            .onChange(of: needsPrivacyCover) { _, isNeeded in
                PrivacyCover.shared.setVisible(isNeeded)
            }
            .onChange(of: leavesAccount) { _, leaves in
                if leaves { authState.leaveLostAccount() }
            }
            .onChange(of: showsLoginRequest) { _, isShown in
                LoginRequestWindow.shared.setVisible(isShown, animated: !isCovered)
            }
            // Čas běží, i když žádost čeká shrnutá v liště nad taby.
            .task(id: loginRequests.expiresAt) {
                guard loginRequests.request != nil else { return }
                try? await Task.sleep(for: .seconds(max(0, loginRequests.expiresAt.timeIntervalSinceNow)))
                if !Task.isCancelled { loginRequests.expire() }
            }
            .onChange(of: scenePhase) { _, newPhase in
                switch newPhase {
                case .background:
                    backgroundedAt = Date()
                    LiveActivityManager.shared.appMovedToBackground()
                    FinanceSync.shared.finishInBackground()
                case .inactive, .active:
                    // Při návratu jde scéna přes inactive, zamknout se má dřív, než je obsah vidět.
                    if let at = backgroundedAt, Date().timeIntervalSince(at) >= lockDelay {
                        backgroundedAt = nil
                        coverID += 1
                        ownerCheck.forget()
                        sessionUnlock.lock(needsVerification: authState.isLoggedIn)
                    }
                    if newPhase == .active {
                        backgroundedAt = nil
                        wasActiveSinceUnlock = true
                        FinanceSync.shared.syncSoon()
                        appDelegate.retryTokenDrop()
                        Task { await loginRequests.refresh() }
                    }
                default:
                    break
                }
            }
            .onChange(of: authState.currentUser?.owner) { appDelegate.accountChanged() }
            .task(id: [appDelegate.fcmToken, serverSession.user?.id]) {
                await serverSession.registerPush(appDelegate.fcmToken)
            }
            .onReceive(AddExpenseIntent.requests) { isRequested in
                guard isRequested else { return }
                pendingAdd = true
                AddExpenseIntent.requests.send(false)
            }
            .onChange(of: authState.showsFinance, initial: true) { _, showsFinance in
                LiveActivityManager.shared.setSignedIn(showsFinance)
                WidgetSync.shared.start(store: .shared, isSignedIn: showsFinance)
            }
        }
    }
}
