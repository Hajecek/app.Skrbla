//
//  TabMenuView.swift
//  Skrbla
//

import SwiftUI

enum AppTab: Hashable {
    case home
    case history
    case add
    case messages
    case profile

    var title: String {
        switch self {
        case .home: return "Domů"
        case .history: return "Historie"
        case .add: return "Přidat"
        case .messages: return "Zprávy"
        case .profile: return "Profil"
        }
    }

    var systemImage: String {
        switch self {
        case .home: return "house"
        case .history: return "clock"
        case .add: return "plus"
        case .messages: return "bubble.left.and.bubble.right"
        case .profile: return "person"
        }
    }
}

private struct OpenAddSheetKey: EnvironmentKey {
    static let defaultValue: ((ExpenseKind) -> Void)? = nil
}

private struct SelectAppTabKey: EnvironmentKey {
    static let defaultValue: ((AppTab) -> Void)? = nil
}

private struct PendingAddKey: EnvironmentKey {
    static let defaultValue: Binding<Bool> = .constant(false)
}

extension EnvironmentValues {
    /// Vyplnění rozpočtu vyžádané mimo aplikaci.
    @Entry var pendingBudget: Binding<Bool> = .constant(false)

    /// Přidání vyžádané mimo aplikaci.
    var pendingAdd: Binding<Bool> {
        get { self[PendingAddKey.self] }
        set { self[PendingAddKey.self] = newValue }
    }

    var openAddSheet: ((ExpenseKind) -> Void)? {
        get { self[OpenAddSheetKey.self] }
        set { self[OpenAddSheetKey.self] = newValue }
    }

    var selectAppTab: ((AppTab) -> Void)? {
        get { self[SelectAppTabKey.self] }
        set { self[SelectAppTabKey.self] = newValue }
    }
}

struct TabMenuView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.pendingAdd) private var pendingAdd
    @Environment(\.pendingBudget) private var pendingBudget
    @Environment(\.launchCoverShown) private var launchCoverShown
    @State private var selectedTab: AppTab = .home
    @State private var addingKind: ExpenseKind?
    /// 0 = přidání je schované v plusku, 1 = zakrývá celý displej.
    @State private var addProgress: CGFloat = 0
    @State private var isAddClosing = false
    @State private var addClosedAt = Date.distantPast
    /// Každé otevření začíná s prázdným formulářem, i když předchozí okno ještě dojíždí.
    @State private var addSession = UUID()
    /// Přidání už zakrývá celý displej.
    @State private var isAddSettled = false
    @State private var plusOrigin = PlusOrigin()
    @State private var openedExpense: Expense?
    @State private var splitting: Expense?
    /// Panel splitu zakrývá aplikaci pod sebou.
    @State private var isSplitCovering = false
    @State private var overlay: HomeOverlay?
    /// Drží se i během zavírání, kdy už je `overlay` prázdný.
    @State private var isSearchBackdrop = false
    @State private var isSearchFieldActive = false
    @State private var screen = ScreenMetrics()
    @EnvironmentObject private var authState: AuthState
    @EnvironmentObject private var financeStore: FinanceStore
    @State private var expenseSwipe = ExpenseSwipeState()
    /// Poslední smazání nebo skrytí, dokud jde vrátit.
    @State private var undo: ExpenseUndo?
    /// Každá změna má vlastní lištu i odpočet, i u stejné transakce.
    @State private var undoID = UUID()
    @State private var isTabBarCollapsed = false
    @State private var chatStore = ChatStore.shared
    @State private var loginRequests = LoginRequests.shared
    @State private var messagesStackID = 0
    @State private var messagesPath: [ChatPerson] = []
    @State private var isShowingSubscriptions = false
    @State private var isShowingBudget = false
    /// Až do úplného zavření panelu, klávesnice mizí spolu s ním.
    @State private var isBudgetCovering = false
    @Environment(\.scenePhase) private var scenePhase

    // Rozdělené, jinak to překladač nestihne zkontrolovat.
    var body: some View {
        decorated(withActions(stack))
    }

    private func withActions(_ content: some View) -> some View {
        content
            .environment(\.openAddSheet, openAdd)
            .environment(\.selectAppTab, { selectedTab = $0 })
            .environment(\.openSubscriptions, { isShowingSubscriptions = true })
            .environment(\.openExpense, { openedExpense = $0 })
            .environment(\.openSplit, openSplit)
            .environment(\.deleteExpense, deleteExpense)
            .environment(\.setExpenseHiddenFromHome, setHiddenFromHome)
            .environment(\.expenseSwipe, expenseSwipe)
            .sensoryFeedback(.success, trigger: undoID)
            // Z ovládacího prvku i živé aktivity se jde rovnou do přidání, ale až po odemčení.
            .onChange(of: pendingAdd.wrappedValue && !launchCoverShown, initial: true) { _, isReady in
                guard isReady else { return }
                pendingAdd.wrappedValue = false
                openedExpense = nil
                closeSplit()
                isShowingSubscriptions = false
                isShowingBudget = false
                openAdd(.expense)
            }
            // Z prázdného políčka ve widgetu. Rozepsané přidání pod panelem zůstane.
            // Odkaz dorazí ještě před zamčením a to by panel zavřelo, proto se čeká i na aktivní scénu.
            .onChange(of: pendingBudget.wrappedValue && !launchCoverShown && scenePhase == .active, initial: true) { _, isReady in
                guard isReady else { return }
                pendingBudget.wrappedValue = false
                openedExpense = nil
                closeSplit()
                isShowingSubscriptions = false
                isShowingBudget = true
                isBudgetCovering = true
            }
            // Klepnutí na oznámení o zprávě, také až po odemčení.
            .onChange(of: chatStore.pendingPerson != nil && !launchCoverShown, initial: true) { _, isReady in
                guard isReady, let person = chatStore.pendingPerson else { return }
                chatStore.pendingPerson = nil
                guard chatStore.visiblePersonID != person.id else { return }
                openedExpense = nil
                closeSplit()
                isShowingSubscriptions = false
                isShowingBudget = false
                overlay = nil
                closeAdd()
                // Obrazovky překryté jinou se nepřekreslují, záložka se proto postaví znovu.
                messagesPath = [person]
                messagesStackID += 1
                selectedTab = .messages
            }
            // Zamčená aplikace se jako aktivní nehlásí.
            .task(id: scenePhase == .active && !launchCoverShown) {
                guard scenePhase == .active, !launchCoverShown else { return }
                while !Task.isCancelled {
                    await chatStore.reportActive()
                    // Co se mezitím změnilo na webu, třeba vypnuté spoření, se ukáže i bez zavření aplikace.
                    FinanceSync.shared.syncSoon()
                    try? await Task.sleep(for: .seconds(30))
                }
            }
            .task(id: scenePhase == .active && !launchCoverShown) {
                guard scenePhase == .active, !launchCoverShown else { return }
                await FinanceSync.shared.watch()
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .background { chatStore.reportAway() }
            }
    }

    private var stack: some View {
        ZStack {
            tabs
                .modifier(OverlayBackdrop(
                    progress: overlay == nil ? 0 : 1,
                    tint: colorScheme == .dark ? Color(hex: 0x151217) : SkrblaTheme.background(colorScheme),
                    fadesFirst: isSearchBackdrop
                ))
                .animation(.homeOverlay, value: overlay)
                .blur(radius: isSplitCovering ? 3 : 0)
                .allowsHitTesting(overlay == nil && !isSplitCovering)
                .accessibilityHidden(isSplitCovering)

            // Samostatná vrstva: v překryvu `TabView` by klepnutí propadlo do seznamu pod ní.
            undoToast
                .frame(maxHeight: .infinity, alignment: .bottom)
                .zIndex(0.8)

            LoginRequestFallbackBar()
                .animation(.barDocking, value: loginRequests.isMinimized)
                .frame(maxHeight: .infinity, alignment: .bottom)
                .zIndex(0.4)

            if overlay == .assistant, !reduceMotion {
                AssistantHaze(height: screen.size.height)
                    .ignoresSafeArea()
                    .transition(.identity)
                    .zIndex(0.5)
            }

            if let overlay {
                overlayView(overlay)
                    .accessibilityAddTraits(.isModal)
                    .transition(overlayTransition(overlay).inertOnExit())
                    .blur(radius: isSplitCovering ? 3 : 0)
                    .zIndex(1)
                    .id(overlay)
            }

            // Také ne sheet: panel se po odeslání mění v lištu nad aplikací.
            if let splitting {
                SplitPanel(expense: splitting) { covers in
                    withAnimation(.easeOut(duration: 0.3)) { isSplitCovering = covers }
                } onClosed: {
                    closeSplit()
                }
                .transition(.identity)
                .zIndex(1.2)
                .id(splitting.id)
            }

            // Záměrně ne fullScreenCover: ten by překryl zámek aplikace.
            Color.black
                .opacity(0.35 * addProgress)
                .ignoresSafeArea()
                .allowsHitTesting(false)
                .zIndex(1.5)

            // Obal je pořád přes celý displej a bezpečnou oblast obsahu vrací ručně:
            // zmenšené okno by o ni jinak přišlo a s ní i o pozadí u horního a dolního okraje.
            ZStack {
                if let addingKind {
                    ManualExpenseFlowView(kind: addingKind, isSettled: isAddSettled, isPresented: isAdding)
                        .safeAreaPadding(plusOrigin.safeArea)
                        // Na šířku je obsah vyšší než displej, okno se ale musí držet displeje.
                        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
                        .accessibilityAddTraits(.isModal)
                        .modifier(PlusReveal(progress: addProgress, origin: plusOrigin, onlyFades: reduceMotion))
                        .allowsHitTesting(!isAddClosing)
                        .transition(.identity)
                        .id(addSession)
                }
            }
            // Klávesnice panelu s rozpočtem by rozepsané přidání pod ním vysunula pod hodiny.
            .ignoresSafeArea(isBudgetCovering ? .all : .container)
            // Po otočení je plus jinde a okraje jsou jiné.
            .onChange(of: screen) {
                if addingKind != nil { plusOrigin = .current(icon: Self.addIcon) }
            }
            .task(id: addSession) {
                guard addingKind != nil else { return }
                // Obrazovka se nejdřív postaví schovaná v plusku, jinak by se začátek pohybu zasekl.
                await PlusReveal.waitForSteadyFrames()
                guard !Task.isCancelled, !isAddClosing else { return }
                withAnimation(.plusOpen) { addProgress = 1 }
                try? await Task.sleep(for: .seconds(Animation.plusOpenDuration))
                if !Task.isCancelled, !isAddClosing { isAddSettled = true }
            }
            .zIndex(2)
        }
    }

    private func decorated(_ content: some View) -> some View {
        content
        .environment(\.openHomeOverlay, {
            isSearchBackdrop = $0 == .search
            overlay = $0
        })
        .environment(\.isSearchFieldActive, $isSearchFieldActive)
        .environment(\.setTabBarCollapsed, { if isTabBarCollapsed != $0 { isTabBarCollapsed = $0 } })
        // Nativní panel leží nad zámkem aplikace, proto má obsah `hiddenWhenLocked()`.
        .sheet(item: $openedExpense) { ExpenseDetailView(expense: $0) }
        .sheet(isPresented: $isShowingSubscriptions) { SubscriptionView().hiddenWhenLocked() }
        .sheet(isPresented: $isShowingBudget, onDismiss: { isBudgetCovering = false }) {
            NavigationStack { SettingsView(isForBudget: true) }.hiddenWhenLocked()
        }
        .onChange(of: selectedTab) { isTabBarCollapsed = false }
        .onChange(of: isTabBarCovered, initial: true) { _, isCovered in loginRequests.isBarCovered = isCovered }
        .animation(.homeOverlay, value: overlay)
        .background {
            Color.clear
                .ignoresSafeArea()
                .onGeometryChange(for: ScreenMetrics.self) { proxy in
                    // `size` okraje bezpečné oblasti nezahrnuje.
                    let insets = proxy.safeAreaInsets
                    return ScreenMetrics(
                        size: CGSize(width: proxy.size.width, height: proxy.size.height + insets.top + insets.bottom),
                        safeTop: insets.top
                    )
                } action: { screen = $0 }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: addSession)
        // Vstup do SAI je cítit v ruce, ať se otevře stažením nebo z nabídky.
        .sensoryFeedback(.impact(weight: .heavy, intensity: 0.9), trigger: overlay) { _, new in new == .assistant }
    }

    /// Přes taby něco leží, takže by nebyla vidět ani lišta nad nimi.
    private var isTabBarCovered: Bool {
        overlay != nil || addingKind != nil || splitting != nil || chatStore.visiblePersonID != nil
            || openedExpense != nil || isShowingSubscriptions || isShowingBudget
    }

    // MARK: - Split

    private func openSplit(_ expense: Expense) {
        guard splitting == nil, expense.canSplit else { return }
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        splitting = expense
    }

    private func closeSplit() {
        splitting = nil
        isSplitCovering = false
    }

    // MARK: - Smazání a skrytí

    @ViewBuilder
    private var undoToast: some View {
        if let undo, overlay == nil {
            ExpenseUndoToast(undo: undo, onUndo: performUndo)
                .padding(.horizontal, 20)
                // Těsně nad spodní lištou, i když je zrovna v plné velikosti.
                .padding(.bottom, loginRequests.isMinimized ? 58 + LoginRequestFallbackBar.height + 8 : 58)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .id(undoID)
                .task {
                    try? await Task.sleep(for: .seconds(5))
                    guard !Task.isCancelled else { return }
                    withAnimation(.smooth(duration: 0.3)) { self.undo = nil }
                }
        }
    }

    private func show(_ newUndo: ExpenseUndo) {
        undo = newUndo
        undoID = UUID()
    }

    private func deleteExpense(_ expense: Expense) {
        guard let index = financeStore.expenses.firstIndex(where: { $0.id == expense.id }) else { return }
        withAnimation(.smooth(duration: 0.35)) {
            financeStore.deleteExpense(id: expense.id)
            show(.deleted(expense, index: index))
        }
    }

    private func setHiddenFromHome(_ expense: Expense, _ isHidden: Bool) {
        withAnimation(.smooth(duration: 0.35)) {
            financeStore.setHiddenFromHome(isHidden, id: expense.id)
            if isHidden {
                show(.hiddenFromHome(expense))
            } else if case .hiddenFromHome(let hidden) = undo, hidden.id == expense.id {
                undo = nil
            }
        }
    }

    private func performUndo() {
        guard let undo else { return }
        withAnimation(.smooth(duration: 0.35)) {
            switch undo {
            case .deleted(let expense, let index):
                financeStore.restoreExpense(expense, at: index)
            case .hiddenFromHome(let expense):
                financeStore.setHiddenFromHome(false, id: expense.id)
            }
            self.undo = nil
        }
    }

    private func overlayTransition(_ overlay: HomeOverlay) -> AnyTransition {
        guard !reduceMotion else { return .opacity }
        switch overlay {
        case .profile: return .overlayZoom(screen: screen, source: .avatar(authState.currentUser))
        case .analytics: return .overlayZoom(screen: screen, source: .analytics(screen: screen))
        case .search: return .searchReveal
        case .assistant: return .assistant(screen: screen)
        }
    }

    private var isAdding: Binding<Bool> {
        Binding(
            get: { addingKind != nil },
            set: { if !$0 { closeAdd() } }
        )
    }

    private func openAdd(_ kind: ExpenseKind) {
        // Dokud je zavírané okno ještě velké, přeskočilo by zpátky do pluska.
        guard addingKind == nil || (isAddClosing && Date().timeIntervalSince(addClosedAt) > 0.35) else { return }
        plusOrigin = PlusOrigin.current(icon: Self.addIcon)
        isAddClosing = false
        addingKind = kind
        addSession = UUID()
    }

    private func closeAdd() {
        guard addingKind != nil, !isAddClosing else { return }
        // Klávesnice odjíždí zároveň s oknem, ne až po něm.
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        isAddSettled = false
        isAddClosing = true
        addClosedAt = Date()
        let session = addSession
        withAnimation(.plusClose, completionCriteria: .removed) {
            addProgress = 0
        } completion: {
            // Mezitím mohlo začít nové přidání.
            guard isAddClosing, session == addSession else { return }
            addingKind = nil
            isAddClosing = false
        }
    }

    /// Plus je položka lišty, ale nikam nepřepíná: rovnou otevře přidání.
    private var tabSelection: Binding<AppTab> {
        Binding(
            get: { selectedTab },
            set: { tab in
                if tab == .add {
                    openAdd(.expense)
                } else {
                    selectedTab = tab
                }
            }
        )
    }

    private var tabs: some View {
        TabView(selection: tabSelection) {
            Tab(value: AppTab.home) {
                HomeView()
                    .background(TabBarCompactor(isCompact: isTabBarCollapsed))
            } label: { Label(AppTab.home.title, systemImage: AppTab.home.systemImage) }

            Tab(value: AppTab.history) {
                NavigationStack { TransactionsView(isTab: true) }
            } label: { Label(AppTab.history.title, systemImage: AppTab.history.systemImage) }

            Tab(value: AppTab.add) {
                Color.clear
            } label: {
                Image(uiImage: Self.addIcon)
                    .accessibilityLabel(AppTab.add.title)
            }

            Tab(value: AppTab.messages) {
                NavigationStack(path: $messagesPath) { MessagesView(path: $messagesPath) }
                    .id(messagesStackID)
            } label: { Label(AppTab.messages.title, systemImage: AppTab.messages.systemImage) }
            .badge(chatStore.unread + chatStore.requestCount)

            Tab(value: AppTab.profile) {
                NavigationStack { ProfileView() }
            } label: { Label(AppTab.profile.title, systemImage: AppTab.profile.systemImage) }
        }
        .modifier(LoginRequestAccessory())
        .tint(colorScheme == .dark ? .white : SkrblaTheme.ink)
        // Zmenšená systémová lišta by plus schovala.
        .tabBarMinimizeBehavior(.never)
    }

    /// Plus vykreslené jako obrázek: symbol by si systémová lišta přebarvila.
    private static let addIcon: UIImage = {
        let size = PlusButton.size
        let bounds = CGRect(origin: .zero, size: size)

        return UIGraphicsImageRenderer(size: size).image { context in
            let cg = context.cgContext
            UIBezierPath(roundedRect: bounds, cornerRadius: size.height / 2).addClip()
            let colors = PlusButton.gradient.map { UIColor($0) }
            if let gradient = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(),
                colors: colors.map(\.cgColor) as CFArray,
                locations: [0, 1]
            ) {
                cg.drawLinearGradient(
                    gradient, start: .zero, end: CGPoint(x: size.width * 0.6, y: size.height), options: [.drawsAfterEndLocation]
                )
            }

            let arm = PlusButton.arm
            let plus = UIBezierPath()
            plus.move(to: CGPoint(x: bounds.midX - arm, y: bounds.midY))
            plus.addLine(to: CGPoint(x: bounds.midX + arm, y: bounds.midY))
            plus.move(to: CGPoint(x: bounds.midX, y: bounds.midY - arm))
            plus.addLine(to: CGPoint(x: bounds.midX, y: bounds.midY + arm))
            plus.lineWidth = PlusButton.lineWidth
            plus.lineCapStyle = .round
            UIColor(SkrblaTheme.ink).setStroke()
            plus.stroke()
        }
        .withRenderingMode(.alwaysOriginal)
    }()

    private func overlayView(_ overlay: HomeOverlay) -> some View {
        NavigationStack {
            Group {
                switch overlay {
                case .profile:
                    ProfileView(onClose: closeOverlay)
                case .analytics:
                    AnalyticsView(onClose: closeOverlay)
                case .search:
                    SearchView(onClose: closeOverlay)
                case .assistant:
                    AssistantView(onClose: closeOverlay)
                }
            }
            .toolbarVisibility(.hidden, for: .navigationBar)
            .containerBackground(.clear, for: .navigation)
        }
        .background(alignment: .top) {
            if overlay == .assistant { AssistantBackground(screen: screen) }
        }
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, closeOverlay)
    }

    private func closeOverlay() {
        overlay = nil
    }
}

#Preview {
    TabMenuView()
        .environmentObject(AuthState())
        .environmentObject(FinanceStore.shared)
}
