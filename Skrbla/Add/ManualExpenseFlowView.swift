//
//  ManualExpenseFlowView.swift
//  Skrbla
//

import SwiftUI

struct ManualExpenseFlowView: View {
    /// Typ z tlačítka; v detailech jde přepnout.
    @State var kind: ExpenseKind
    /// Tmavý režim platí pro celé okno aplikace, zapnout se smí, až když pod přidáním není nic vidět.
    let isSettled: Bool
    @Binding var isPresented: Bool
    @EnvironmentObject private var financeStore: FinanceStore

    @State private var step: Step = .amount
    @State private var amount: Decimal = 0
    @State private var title = ""
    @State private var note = ""
    @State private var category: ExpenseCategory = .other
    @State private var date = Date()

    private enum Step {
        case amount
        case details
    }

    var body: some View {
        ZStack {
            // Při prolnutí kroků nesmí prosvítat domovská obrazovka.
            Color.black.ignoresSafeArea()

            switch step {
            case .amount:
                ManualAddView(
                    kind: kind,
                    initialAmount: amount,
                    onContinue: { value in
                        amount = value
                        show(.details)
                    },
                    onClose: { isPresented = false }
                )

            case .details:
                details
            }
        }
        // Oba kroky jsou tmavé, aby se displej mezi nimi nerozsvítil.
        .environment(\.colorScheme, .dark)
        .preferredColorScheme(isSettled ? .dark : nil)
    }

    private var details: some View {
        ExpenseForm(
            kind: $kind,
            title: $title,
            note: $note,
            category: $category,
            date: $date,
            saveTitle: kind == .income ? "Uložit příjem" : "Uložit výdaj",
            savedMessage: kind == .income ? "Příjem je zapsaný" : "Výdaj je zapsaný",
            canSave: amount > 0,
            onSave: save,
            onClose: { isPresented = false }
        ) {
            Button { show(.amount) } label: {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("\(Text(amountParts.whole).font(ExpenseAmountStyle.large))\(Text(amountParts.fraction + "\u{00A0}Kč").font(ExpenseAmountStyle.small))")
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                    Image(systemName: "pencil")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(SkrblaPressStyle())
            .accessibilityLabel("Upravit částku, \(amountParts.whole)\(amountParts.fraction) Kč")
        }
    }

    /// Haléře jen tehdy, když nějaké jsou.
    private var amountParts: (whole: String, fraction: String) {
        let parts = SkrblaTheme.splitAmount(NSDecimalNumber(decimal: amount).doubleValue)
        return (parts.whole, parts.fraction == ",00" ? "" : parts.fraction)
    }

    private func show(_ step: Step) {
        withAnimation(.easeInOut(duration: 0.25)) { self.step = step }
    }

    private func save() -> Expense? {
        let expense = Expense(
            title: category.title(from: title),
            amount: NSDecimalNumber(decimal: amount).doubleValue,
            note: note.trimmingCharacters(in: .whitespacesAndNewlines),
            category: category,
            kind: kind,
            date: date
        )
        financeStore.addExpense(expense)
        return expense
    }
}
