//
//  TabMenuView.swift
//  Skrbla
//

import SwiftUI

enum AppTab: Hashable {
    case home
    case history
    case add
    case subscriptions
    case profile

    var title: String {
        switch self {
        case .home: return "Domů"
        case .history: return "Historie"
        case .add: return "Přidat"
        case .subscriptions: return "Předplatné"
        case .profile: return "Profil"
        }
    }

    var systemImage: String {
        switch self {
        case .home: return "house"
        case .history: return "clock"
        case .add: return "plus"
        case .subscriptions: return "repeat"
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

extension EnvironmentValues {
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
    @State private var selectedTab: AppTab = .home
    @State private var addingKind: ExpenseKind?
    @State private var openedExpense: Expense?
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

    // Rozdělené, jinak to překladač nestihne zkontrolovat.
    var body: some View {
        decorated(withActions(stack))
    }

    private func withActions(_ content: some View) -> some View {
        content
            .environment(\.openAddSheet, { addingKind = $0 })
            .environment(\.selectAppTab, { selectedTab = $0 })
            .environment(\.openExpense, { openedExpense = $0 })
            .environment(\.deleteExpense, deleteExpense)
            .environment(\.setExpenseHiddenFromHome, setHiddenFromHome)
            .environment(\.expenseSwipe, expenseSwipe)
            .sensoryFeedback(.success, trigger: undoID)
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
                .allowsHitTesting(overlay == nil)

            // Samostatná vrstva: v překryvu `TabView` by klepnutí propadlo do seznamu pod ní.
            undoToast
                .frame(maxHeight: .infinity, alignment: .bottom)
                .zIndex(0.8)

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
                    .zIndex(1)
                    .id(overlay)
            }

            // Záměrně ne fullScreenCover: ten by překryl zámek aplikace i PrivacyScreen.
            if let addingKind {
                ManualExpenseFlowView(kind: addingKind, isPresented: isAdding)
                    .accessibilityAddTraits(.isModal)
                    .transition((reduceMotion ? AnyTransition.opacity : .plusReveal).inertOnExit())
                    .zIndex(2)
            }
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
        .onChange(of: selectedTab) { isTabBarCollapsed = false }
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
        .animation(.smooth(duration: addingKind == nil ? 0.42 : 0.55), value: addingKind)
        .sensoryFeedback(.impact(weight: .light), trigger: addingKind) { _, new in new != nil }
        // Vstup do SAI je cítit v ruce, ať se otevře stažením nebo z nabídky.
        .sensoryFeedback(.impact(weight: .heavy, intensity: 0.9), trigger: overlay) { _, new in new == .assistant }
    }

    // MARK: - Smazání a skrytí

    @ViewBuilder
    private var undoToast: some View {
        if let undo, overlay == nil {
            ExpenseUndoToast(undo: undo, onUndo: performUndo)
                .padding(.horizontal, 20)
                // Těsně nad spodní lištou, i když je zrovna v plné velikosti.
                .padding(.bottom, 58)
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
            set: { if !$0 { addingKind = nil } }
        )
    }

    /// Plus je položka lišty, ale nikam nepřepíná: rovnou otevře přidání.
    private var tabSelection: Binding<AppTab> {
        Binding(
            get: { selectedTab },
            set: { tab in
                if tab == .add {
                    addingKind = .expense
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

            Tab(value: AppTab.subscriptions) {
                SubscriptionView()
            } label: { Label(AppTab.subscriptions.title, systemImage: AppTab.subscriptions.systemImage) }

            Tab(value: AppTab.profile) {
                NavigationStack { ProfileView() }
            } label: { Label(AppTab.profile.title, systemImage: AppTab.profile.systemImage) }
        }
        .tint(colorScheme == .dark ? .white : SkrblaTheme.ink)
        // Zmenšená systémová lišta by plus schovala.
        .tabBarMinimizeBehavior(.never)
    }

    /// Plus vykreslené jako obrázek: symbol by si systémová lišta přebarvila.
    private static let addIcon: UIImage = {
        let size = CGSize(width: 58, height: 42)
        let bounds = CGRect(origin: .zero, size: size)

        return UIGraphicsImageRenderer(size: size).image { context in
            let cg = context.cgContext
            UIBezierPath(roundedRect: bounds, cornerRadius: size.height / 2).addClip()
            let colors = [UIColor(red: 0.90, green: 1.0, blue: 0.42, alpha: 1), UIColor(SkrblaTheme.lime)]
            if let gradient = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(),
                colors: colors.map(\.cgColor) as CFArray,
                locations: [0, 1]
            ) {
                cg.drawLinearGradient(
                    gradient, start: .zero, end: CGPoint(x: size.width * 0.6, y: size.height), options: [.drawsAfterEndLocation]
                )
            }

            let arm: CGFloat = 8.5
            let plus = UIBezierPath()
            plus.move(to: CGPoint(x: bounds.midX - arm, y: bounds.midY))
            plus.addLine(to: CGPoint(x: bounds.midX + arm, y: bounds.midY))
            plus.move(to: CGPoint(x: bounds.midX, y: bounds.midY - arm))
            plus.addLine(to: CGPoint(x: bounds.midX, y: bounds.midY + arm))
            plus.lineWidth = 2.8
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
