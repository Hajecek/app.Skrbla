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
    @FocusState private var isAmountFocused: Bool

    private var parsedAmount: Double? {
        let normalized = amountText
            .replacingOccurrences(of: "\u{00A0}", with: "")
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: ",", with: ".")
        guard let value = Double(normalized), value.isFinite, value > 0 else { return nil }
        return value
    }

    var body: some View {
        ExpenseForm(
            kind: $expense.kind,
            title: $expense.title,
            note: $expense.note,
            category: $expense.category,
            date: $expense.date,
            saveTitle: "Uložit změny",
            savedMessage: "Změny jsou uložené",
            canSave: parsedAmount != nil,
            onSave: save,
            onClose: { dismiss() }
        ) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                TextField("Částka", text: $amountText, prompt: Text("0"))
                    .keyboardType(.decimalPad)
                    .focused($isAmountFocused)
                    .font(amountText.count > 7 ? .system(size: 40, weight: .bold) : ExpenseAmountStyle.large)
                    .fixedSize()
                Text("Kč")
                    .font(ExpenseAmountStyle.small)
                    .accessibilityHidden(true)
            }
        }
        .onAppear { amountText = formatAmount(expense.amount, grouped: true) }
        .onChange(of: isAmountFocused) {
            // Mezery mezi tisíci by při psaní překážely.
            if let amount = parsedAmount { amountText = formatAmount(amount, grouped: !isAmountFocused) }
        }
    }

    private func save() -> Expense? {
        guard let amount = parsedAmount else { return nil }
        isAmountFocused = false
        expense.amount = amount
        expense.title = expense.category.title(from: expense.title)
        expense.note = expense.note.trimmingCharacters(in: .whitespacesAndNewlines)
        // Během úprav mohl někdo potvrdit svůj podíl nebo dorazit položky z jiného telefonu.
        if let current = financeStore.expenses.first(where: { $0.id == expense.id }) {
            expense.split = current.split
            expense.items = current.items
        }
        financeStore.updateExpense(expense)
        return expense
    }

    private func formatAmount(_ value: Double, grouped: Bool) -> String {
        let parts = SkrblaTheme.splitAmount(value)
        let text = parts.whole + (parts.fraction == ",00" ? "" : parts.fraction)
        return grouped ? text : text.replacingOccurrences(of: "\u{00A0}", with: "")
    }
}
