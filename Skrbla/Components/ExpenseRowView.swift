//
//  ExpenseRowView.swift
//  Skrbla
//

import SwiftUI

/// Řádek transakce pro domovskou obrazovku, Historii i vyhledávání.
struct ExpenseRowView: View {
    let expense: Expense
    var isAmountHidden = false
    /// Pořadí, ve kterém se částka po odemčení dopočítá. Bez něj stojí hned.
    var unlockOrder: Int?

    @Environment(\.colorScheme) private var colorScheme

    static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "cs_CZ")
        formatter.dateFormat = "d. M. yyyy, H:mm"
        return formatter
    }()

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            IconCircle(systemImage: expense.category.systemImage, color: expense.category.color)
                .overlay(alignment: .bottomTrailing) {
                    badge
                        .padding(2)
                        .background(SkrblaTheme.surface(colorScheme), in: Circle())
                        .offset(x: 5, y: 5)
                }
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 1) {
                Text(expense.title)
                    .font(.body.weight(.medium))
                    .lineLimit(2)
                Text(Self.dateFormatter.string(from: expense.date))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(expense.split?.summary ?? (expense.note.isEmpty ? expense.category.rawValue : expense.note))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            amount
                .font(.body)
                .foregroundStyle(SkrblaTheme.amount(expense.kind, colorScheme))
                .lineLimit(1)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var badge: some View {
        if let split = expense.split, !split.isOver {
            SplitBadge(split: split)
        } else {
            Image(systemName: expense.kind == .income ? "arrow.down.left" : "arrow.right")
                .font(.system(size: 8, weight: .bold))
                .foregroundStyle(.black)
                .frame(width: 16, height: 16)
                .background(.white, in: Circle())
        }
    }

    @ViewBuilder
    private var amount: some View {
        if isAmountHidden {
            Text("••••")
        } else if let unlockOrder {
            // Místo drží konečná částka, ať se při počítání nepřelamuje název.
            Text(SkrblaTheme.formatSignedAmount(expense))
                .hidden()
                .overlay(alignment: .trailing) {
                    UnlockCounter(value: expense.amount, order: unlockOrder) { value in
                        // Haléře se ukážou až na konci, jinak by řádek poskakoval.
                        Text(expense.kind.signedPrefix
                            + SkrblaTheme.formatCurrency(value == expense.amount ? value : value.rounded()))
                            .fixedSize()
                    }
                }
        } else {
            Text(SkrblaTheme.formatSignedAmount(expense))
        }
    }
}

/// Řádek se při stisku podbarví.
struct ExpenseRowPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(.primary.opacity(configuration.isPressed ? 0.12 : 0))
                    .padding(4)
            }
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}
