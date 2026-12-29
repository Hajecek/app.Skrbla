//
//  SettingsView.swift
//  Skrbla
//

import SwiftUI

private enum AppearanceMode: String, CaseIterable, Identifiable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return "Systém"
        case .light: return "Světlý"
        case .dark: return "Tmavý"
        }
    }
}

struct SettingsView: View {
    /// Panel otevřený jen kvůli rozpočtu: začne v jeho poli a po uložení se zavře.
    var isForBudget = false

    @EnvironmentObject private var financeStore: FinanceStore
    @ObservedObject private var financeSync = FinanceSync.shared
    @ObservedObject private var serverSession = ServerSession.shared
    @EnvironmentObject private var appDelegate: AppDelegate
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("settings.appearance.mode") private var appearanceRaw: String = AppearanceMode.system.rawValue
    @AppStorage(LiveActivityManager.enabledKey) private var liveActivity = true
    @AppStorage(LiveActivityManager.hidesAmountsKey) private var liveActivityHidesAmounts = false
    @State private var budgetText = ""
    @FocusState private var isBudgetFocused: Bool
    @State private var showClearConfirm = false
    @State private var isShowingIntro = false
    /// Oznámení zakázal systém, přepínač je sám nezapne.
    @State private var areNotificationsBlocked = false

    private var appearance: AppearanceMode {
        AppearanceMode(rawValue: appearanceRaw) ?? .system
    }

    private var appVersion: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "—"
        return "Verze \(version) (\(build))"
    }

    var body: some View {
        ScrollViewReader { scroll in
            form
                .task {
                    guard isForBudget else { return }
                    // Dokud řádek není na displeji, neexistuje a kurzor by se neměl kam dát.
                    scroll.scrollTo(Self.budgetRow, anchor: .center)
                    try? await Task.sleep(for: .milliseconds(400))
                    isBudgetFocused = true
                }
        }
        .toolbar {
            if isForBudget {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Zavřít", systemImage: "xmark") { dismiss() }
                }
            }
        }
    }

    private static let budgetRow = "budget"

    private var form: some View {
        Form {
            Section {
                Picker(
                    selection: Binding(
                        get: { appearance },
                        set: { appearanceRaw = $0.rawValue }
                    )
                ) {
                    ForEach(AppearanceMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                } label: {
                    Label("Režim vzhledu", systemImage: "circle.lefthalf.filled")
                }
            } header: {
                Text("Vzhled")
            }

            Section {
                Toggle(isOn: Binding(
                    get: { appDelegate.areNotificationsOn },
                    set: { isOn in
                        Task { areNotificationsBlocked = await appDelegate.setNotifications(isOn) == .blocked }
                    }
                )) {
                    Label("Obecná oznámení", systemImage: "bell")
                }

                if appDelegate.areNotificationsOn {
                    Button {
                        Task { await appDelegate.refreshNotifications() }
                    } label: {
                        Label("Obnovit FCM token", systemImage: "arrow.clockwise")
                    }
                }

                if let token = appDelegate.fcmToken {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("FCM token")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(token)
                            .font(.system(.caption2, design: .monospaced))
                            .textSelection(.enabled)
                        Button {
                            UIPasteboard.general.string = token
                            UINotificationFeedbackGenerator().notificationOccurred(.success)
                        } label: {
                            Label("Zkopírovat token", systemImage: "doc.on.doc")
                        }
                    }
                } else {
                    Text("Token zatím není – povol notifikace a spusť appku na reálném iPhonu.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Oznámení")
            } footer: {
                Text("Push funguje s reálným APNS tokenem (fyzické zařízení). Token zkopíruj do Firebase Console → Messaging → Send test message.")
            }

            if isOnServer { LoginProtectionSection() }

            Section {
                Toggle(isOn: $liveActivity) {
                    Label("Denní limit", systemImage: "gauge.with.needle")
                }
                .onChange(of: liveActivity) { _, isOn in
                    LiveActivityManager.shared.settingsChanged(startsNow: isOn)
                }
                Toggle(isOn: $liveActivityHidesAmounts) {
                    Label("Skrýt částky", systemImage: "eye.slash")
                }
                .disabled(!liveActivity)
                .onChange(of: liveActivityHidesAmounts) {
                    LiveActivityManager.shared.settingsChanged()
                }
            } header: {
                Text("Živé aktivity")
            } footer: {
                Text("Po prvním výdaji dne ukáže na zamčené obrazovce a v Dynamic Islandu, kolik z denního limitu zbývá. Potřebuje nastavený rozpočet. Se skrytými částkami uvidíš jen procenta.")
            }

            if financeStore.plan == nil { budgetSection } else { planSection }

            Section {
                LabeledContent("Uložení", value: storageStatus)
                Button(isOnServer ? "Vymazat data z účtu" : "Vymazat data z telefonu", role: .destructive) {
                    showClearConfirm = true
                }
            } header: {
                Text("Data")
            } footer: {
                Text(isOnServer
                    ? "Výdaje, předplatná a rozpočet jsou uložené u tvého účtu. Po přihlášení je uvidíš i na jiném telefonu."
                    : "Výdaje, předplatná a rozpočet jsou jen v tomhle telefonu. Do účtu se uloží, až se přihlásíš.")
            }

            #if DEBUG
            Section {
                Button("Naplnit testovacími daty") {
                    financeStore.fillWithTestData()
                    testDataChanged()
                }
                Button("Smazat testovací data", role: .destructive) {
                    financeStore.removeTestData()
                    testDataChanged()
                }
                .disabled(testDataCount == 0)
                LabeledContent("Testovacích záznamů", value: "\(testDataCount)")
            } header: {
                Text("Vývoj")
            } footer: {
                Text("Vlastní záznamy zůstanou. Další naplnění nahradí předchozí testovací sadu. V ostré verzi tahle sekce není.")
            }
            #endif

            Section {
                LabeledContent("Aplikace", value: "Skrbla")
                LabeledContent("", value: appVersion)
                Button("Přehrát úvod znovu") { isShowingIntro = true }
            } header: {
                Text("O aplikaci")
            }
        }
        .fullScreenCover(isPresented: $isShowingIntro, onDismiss: showBudget) {
            OnboardingView(isReplay: true, onFinish: { isShowingIntro = false }).hiddenWhenLocked()
        }
        .navigationTitle("Nastavení")
        .navigationBarTitleDisplayMode(.large)
        .tint(SkrblaTheme.limeDeep)
        .scrollContentBackground(.hidden)
        .background(SkrblaTheme.background(colorScheme).ignoresSafeArea())
        .onAppear(perform: showBudget)
        .task { await LoginProtection.shared.load() }
        .task(id: scenePhase) {
            // Povolení se mohlo změnit v nastavení telefonu. Dotaz sem sám nevyskočí, řekne si o něj až přepínač.
            if scenePhase == .active, !isForBudget { await appDelegate.refreshNotifications() }
        }
        .alert("Oznámení nejsou povolená", isPresented: $areNotificationsBlocked) {
            Button("Otevřít Nastavení") {
                if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
            }
            Button("Zrušit", role: .cancel) {}
        } message: {
            Text("O nových zprávách a účtech se dozvíš, až Skrble povolíš oznámení.")
        }
        .alert(isOnServer ? "Vymazat data ze všech zařízení?" : "Vymazat data z telefonu?", isPresented: $showClearConfirm) {
            Button(isOnServer ? "Vymazat všude" : "Vymazat", role: .destructive) {
                financeStore.clearAllData()
            }
            Button("Zrušit", role: .cancel) {}
        } message: {
            Text(isOnServer
                ? "Všechny výdaje, příjmy, předplatná i rozpočet zmizí z tohoto telefonu, ze serveru, z webu i ze všech ostatních zařízení. Týká se to i předplatných zadaných na webu. Pohyby stažené z banky zůstanou. Nejde to vrátit."
                : "Výdaje, předplatná a rozpočet zmizí z tohoto telefonu. Nejde to vrátit.")
        }
    }

    private var budgetSection: some View {
        Section {
            TextField("Měsíční rozpočet (Kč)", text: $budgetText)
                .keyboardType(.decimalPad)
                .focused($isBudgetFocused)
                .id(Self.budgetRow)
            Button("Uložit rozpočet") {
                let normalized = budgetText.replacingOccurrences(of: ",", with: ".")
                if let value = Double(normalized), value > 0 {
                    financeStore.monthlyBudget = value
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                    if isForBudget { dismiss() }
                }
            }
        } header: {
            Text("Rozpočet")
        }
    }

    /// S plánem z webu není v aplikaci co vyplňovat, rozpočet z něj vychází sám.
    private var planSection: some View {
        let finance = DashboardFinance(store: financeStore)
        let page = finance.awaitsPayday ? "dashboard" : "user/onboarding?znovu=1"
        return Section {
            if let daily = finance.safeDaily {
                LabeledContent("Na den", value: SkrblaTheme.formatCurrency(daily))
                LabeledContent(
                    finance.remainingBudget < 0 ? "\(finance.deadline.sentenceStart) chybí" : "\(finance.deadline.sentenceStart) zbývá",
                    value: SkrblaTheme.formatCurrency(abs(finance.remainingBudget))
                )
            }
            Button(finance.awaitsPayday ? "Potvrdit výplatu na webu" : "Upravit plán na webu") {
                if let url = ServerConfig.page(page) { openURL(url) }
            }
            .id(Self.budgetRow)
        } header: {
            Text("Rozpočet")
        } footer: {
            Text(finance.awaitsPayday
                ? "Přišla výplata? Potvrď ji a řeknu ti, kolik můžeš do další utratit."
                : "Počítám podle plánu z webu. Platby a spoření už jsou pryč, tohle je čistě na život.")
        }
    }

    /// Rozpočet se dá změnit i v přehraném úvodu.
    private func showBudget() {
        budgetText = String(format: "%.0f", financeStore.monthlyBudget)
        // Nula by se do nového čísla připletla.
        if isForBudget, financeStore.monthlyBudget == 0 { budgetText = "" }
    }

    private var isOnServer: Bool { LocalUser.isServerOwner(financeStore.owner) }

    private var storageStatus: String {
        guard isOnServer else { return "Jen v telefonu" }
        if serverSession.user?.id != financeStore.owner { return "Přihlas se znovu" }
        if financeSync.isRunning { return "Ukládám…" }
        let count = financeStore.pendingCount
        if count > 0 { return "Čeká na odeslání: \(count)" }
        if financeSync.failure != nil { return "Server neodpovídá" }
        let refused = financeStore.journal.refused.count
        if refused > 0 { return "Server nepřijal: \(refused)" }
        return "V účtu"
    }

    #if DEBUG
    private var testDataCount: Int {
        financeStore.expenses.count { TestData.isTest($0.id) }
            + financeStore.subscriptions.count { TestData.isTest($0.id) }
    }

    private func testDataChanged() {
        showBudget()
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
    #endif
}

#Preview {
    NavigationStack {
        SettingsView()
    }
    .environmentObject(FinanceStore.shared)
    .environmentObject(AppDelegate())
}
