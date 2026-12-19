//
//  TabMenuView.swift
//  Skrbla
//

import SwiftUI

enum AppTab: Hashable {
    case home
    case history
    case subscriptions
    case add
}

private struct OpenAddSheetKey: EnvironmentKey {
    static let defaultValue: (() -> Void)? = nil
}

private struct SelectAppTabKey: EnvironmentKey {
    static let defaultValue: ((AppTab) -> Void)? = nil
}

extension EnvironmentValues {
    var openAddSheet: (() -> Void)? {
        get { self[OpenAddSheetKey.self] }
        set { self[OpenAddSheetKey.self] = newValue }
    }

    var selectAppTab: ((AppTab) -> Void)? {
        get { self[SelectAppTabKey.self] }
        set { self[SelectAppTabKey.self] = newValue }
    }
}

struct TabMenuView: View {
    @State private var selectedTab: AppTab = .home
    @State private var lastContentTab: AppTab = .home
    @State private var addSession = 0

    var body: some View {
        TabView(selection: $selectedTab) {
            Tab("Domů", systemImage: "house", value: .home) {
                HomeView()
            }

            Tab("Historie", systemImage: "clock", value: .history) {
                HistoryView()
            }

            Tab("Předplatné", systemImage: "repeat", value: .subscriptions) {
                SubscriptionView()
            }

            Tab("Přidat", systemImage: "plus", value: .add, role: .search) {
                ManualExpenseFlowView(isPresented: closeAdd)
                    .id(addSession)
            }
        }
        .tint(SkrblaTheme.limeDeep)
        .tabBarMinimizeBehavior(.onScrollDown)
        .environment(\.openAddSheet, { selectedTab = .add })
        .environment(\.selectAppTab, { tab in
            selectedTab = tab
        })
        .onChange(of: selectedTab) { oldValue, newValue in
            if newValue == .add, oldValue != .add {
                addSession += 1
            } else if newValue != .add {
                lastContentTab = newValue
            }
        }
    }

    private var closeAdd: Binding<Bool> {
        Binding(
            get: { selectedTab == .add },
            set: { isShown in
                if !isShown {
                    selectedTab = lastContentTab
                }
            }
        )
    }
}

#Preview {
    TabMenuView()
        .environmentObject(AuthState())
        .environmentObject(FinanceStore.shared)
}
