//
//  ExpenseEditView.swift
//  Skrbla
//

import SwiftUI

/// Úprava transakce otevřená z jejího detailu.
struct ExpenseEditView: View {
    @EnvironmentObject private var financeStore: FinanceStore
    @Environment(\.dismiss) private var dismiss
    @State var expense: Expense
    @State private var amountText = ""

    private var canSave: Bool {
        let titleOK = !expense.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return titleOK && parsedAmount != nil
    }

    private var parsedAmount: Double? {
        let normalized = amountText
            .replacingOccurrences(of: "\u{00A0}", with: "")
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: ",", with: ".")
        guard let value = Double(normalized), value.isFinite, value > 0 else { return nil }
        return value
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Typ", selection: $expense.kind) {
                        ForEach(ExpenseKind.allCases) { kind in
                            Text(kind.rawValue).tag(kind)
                        }
                    }
                    .pickerStyle(.segmented)

                    TextField("Částka", text: $amountText)
                        .keyboardType(.decimalPad)
                        .font(.title2.weight(.bold))
                } header: {
                    Text("Částka")
                } footer: {
                    Text(expense.kind == .income ? "Příjem navyšuje zůstatek." : "Výdaj se odečítá z rozpočtu.")
                }

                Section("Detaily") {
                    TextField("Název", text: $expense.title)
                    TextField("Poznámka", text: $expense.note)
                    Picker("Kategorie", selection: $expense.category) {
                        ForEach(ExpenseCategory.allCases) { item in
                            Text(item.rawValue).tag(item)
                        }
                    }
                    DatePicker("Datum", selection: $expense.date)
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Upravit")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Zavřít", systemImage: "xmark") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Uložit", systemImage: "checkmark", action: save)
                        .disabled(!canSave)
                }
            }
        }
        .onAppear { amountText = formatAmountForEditing(expense.amount) }
    }

    private func save() {
        guard let amount = parsedAmount else { return }
        expense.amount = amount
        expense.title = expense.title.trimmingCharacters(in: .whitespacesAndNewlines)
        expense.note = expense.note.trimmingCharacters(in: .whitespacesAndNewlines)
        // Během úprav mohl někdo potvrdit svůj podíl.
        expense.split = financeStore.expenses.first { $0.id == expense.id }?.split
        financeStore.updateExpense(expense)
        dismiss()
    }

    private func formatAmountForEditing(_ value: Double) -> String {
        if value.truncatingRemainder(dividingBy: 1) == 0 {
            return String(format: "%.0f", value)
        }
        return String(format: "%.2f", value).replacingOccurrences(of: ".", with: ",")
    }
}
