//
//  HistoryView.swift
//  Skrbla
//

import SwiftUI

struct HistoryView: View {
    @EnvironmentObject private var authState: AuthState
    @EnvironmentObject private var financeStore: FinanceStore
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.openExpense) private var openExpense
    @State private var selectedCategory: ExpenseCategory?
    @State private var searchText = ""

    private var filteredGroups: [(date: Date, items: [Expense])] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return financeStore.expensesGroupedByDay().compactMap { group in
            let items = group.items.filter { expense in
                let categoryOK = selectedCategory == nil || expense.category == selectedCategory
                let searchOK = query.isEmpty
                    || expense.title.lowercased().contains(query)
                    || expense.note.lowercased().contains(query)
                return categoryOK && searchOK
            }
            guard !items.isEmpty else { return nil }
            return (date: group.date, items: items)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Tento měsíc")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(SkrblaTheme.muted)
                        Text(SkrblaTheme.formatCurrency(financeStore.thisMonthSpent))
                            .font(.system(size: 34, weight: .bold))
                            .foregroundStyle(SkrblaTheme.text(colorScheme))
                        Text("\(financeStore.thisMonthExpenses.count) záznamů")
                            .font(.footnote)
                            .foregroundStyle(SkrblaTheme.muted)
                    }
                    .padding(.vertical, 6)
                    .listRowBackground(SkrblaTheme.surface(colorScheme))
                }

                if filteredGroups.isEmpty {
                    ContentUnavailableView(
                        "Žádná historie",
                        systemImage: "clock",
                        description: Text(selectedCategory == nil ? "Zatím tu nejsou žádné výdaje." : "V téhle kategorii nic není.")
                    )
                    .listRowBackground(Color.clear)
                } else {
                    ForEach(filteredGroups, id: \.date) { group in
                        Section(SkrblaTheme.formatDayHeader(group.date)) {
                            ForEach(group.items) { expense in
                                Button {
                                    openExpense?(expense)
                                } label: {
                                    ExpenseRowView(expense: expense)
                                }
                                .foregroundStyle(.primary)
                                .listRowBackground(SkrblaTheme.surface(colorScheme))
                            }
                            .onDelete { offsets in
                                financeStore.deleteExpenses(at: offsets, in: group.items)
                            }
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .collapsesTabBar()
            .background(SkrblaTheme.background(colorScheme).ignoresSafeArea())
            .navigationTitle("Historie")
            .navigationBarTitleDisplayMode(.large)
            .searchable(text: $searchText, prompt: "Hledat výdaj")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button("Všechny kategorie") { selectedCategory = nil }
                        Divider()
                        ForEach(ExpenseCategory.allCases) { category in
                            Button {
                                selectedCategory = category
                            } label: {
                                Label(category.rawValue, systemImage: category.systemImage)
                            }
                        }
                    } label: {
                        Image(systemName: selectedCategory == nil ? "line.3.horizontal.decrease" : "line.3.horizontal.decrease.circle.fill")
                    }
                    .accessibilityLabel("Filtrovat kategorii")
                }
            }
        }
    }
}

#Preview {
    HistoryView()
        .environmentObject(AuthState())
        .environmentObject(FinanceStore.shared)
}
