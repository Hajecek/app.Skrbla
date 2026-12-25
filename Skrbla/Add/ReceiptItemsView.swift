//
//  ReceiptItemsView.swift
//  Skrbla
//
//  Kontrola a oprava položek z účtenky.
//

import SwiftUI

struct ReceiptItemsView: View {
    /// Částka, na kterou mají položky vyjít.
    let expected: Double?
    let expectedTitle: String
    let isLegible: Bool
    let newCategory: ExpenseCategory
    let doneTitle: String
    let onDone: ([ExpenseItem]) -> Void
    let onRescan: () -> Void
    let onClose: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var drafts: [ReceiptDraft]
    @State private var opened: UUID?
    @FocusState private var focus: Field?

    private enum Field: Hashable {
        case name(UUID), amount(UUID)
    }

    init(
        items: [ExpenseItem], expected: Double?, expectedTitle: String, isLegible: Bool, newCategory: ExpenseCategory, doneTitle: String,
        onDone: @escaping ([ExpenseItem]) -> Void, onRescan: @escaping () -> Void, onClose: @escaping () -> Void
    ) {
        self.expected = expected
        self.expectedTitle = expectedTitle
        self.isLegible = isLegible
        self.newCategory = newCategory
        self.doneTitle = doneTitle
        self.onDone = onDone
        self.onRescan = onRescan
        self.onClose = onClose
        _drafts = State(initialValue: items.map(ReceiptDraft.init))
    }

    private var items: [ExpenseItem] { drafts.compactMap(\.item) }
    private var isComplete: Bool { drafts.allSatisfy { $0.isBlank || $0.item != nil } }

    /// Kladné = položek je víc než částka.
    private var difference: Double {
        guard let expected, !drafts.isEmpty else { return 0 }
        return ReceiptAmount.rounded(ReceiptAmount.sum(items) - expected)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                summary
                if !drafts.isEmpty { list }
                HStack(spacing: 8) {
                    ReceiptButton(title: "Přidat položku", systemImage: "plus", isProminent: false, action: add)
                    ReceiptButton(title: "Vyfotit znovu", systemImage: "camera", isProminent: false, action: onRescan)
                }
                .font(.subheadline)
                .padding(.horizontal, 16)
            }
            .padding(.vertical, 16)
        }
        .scrollDismissesKeyboard(.interactively)
        .scrollEdgeEffectStyle(.soft, for: .vertical)
        .safeAreaBar(edge: .top) { ReceiptHeader(title: "Položky", onClose: onClose) }
        .safeAreaBar(edge: .bottom) {
            HStack(spacing: 8) {
                ReceiptButton(title: doneTitle, isEnabled: isComplete) {
                    focus = nil
                    onDone(items)
                }
                // Číselná klávesnice nemá Enter.
                if focus != nil {
                    GlassIconButton(systemImage: "keyboard.chevron.compact.down", label: "Schovat klávesnici") { focus = nil }
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 16)
        }
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 0) {
            line("Součet položek", ReceiptAmount.sum(items))
            if let expected { line(expectedTitle, expected) }
            if !isLegible, !drafts.isEmpty {
                note("Fotka je špatně čitelná a některé ceny můžou být špatně. Projdi je, nebo účtenku vyfoť znovu.")
            }
            if drafts.isEmpty {
                note("Bez položek. Přidej je ručně, nebo pokračuj bez nich.")
            } else if difference != 0 {
                note("Součet položek je o \(SkrblaTheme.formatCurrency(abs(difference))) \(difference > 0 ? "vyšší" : "nižší"). Zkontroluj ceny.")
            }
        }
        .panelCard()
    }

    private func line(_ title: String, _ amount: Double) -> some View {
        HStack {
            Text(title).foregroundStyle(.secondary)
            Spacer()
            Text(SkrblaTheme.formatCurrency(amount)).fontWeight(.semibold)
        }
        .font(.subheadline)
        .frame(minHeight: 44)
        .accessibilityElement(children: .combine)
    }

    private func note(_ text: String) -> some View {
        Label(text, systemImage: "exclamationmark.triangle.fill")
            .font(.footnote)
            .foregroundStyle(colorScheme == .dark ? SkrblaTheme.mustard : Color(hex: 0x8A6410))
            .padding(.vertical, 8)
    }

    private var list: some View {
        VStack(spacing: 0) {
            ForEach($drafts) { $draft in
                if draft.id != drafts.first?.id { Divider() }
                if opened == draft.id { editor($draft) } else { row(draft) }
            }
        }
        .panelCard()
    }

    private func row(_ draft: ReceiptDraft) -> some View {
        Button {
            withAnimation(.smooth(duration: 0.25)) { opened = draft.id }
        } label: {
            ReceiptItemRow(
                name: draft.name.isEmpty ? "Bez názvu" : draft.name,
                detail: draft.item?.quantityText,
                category: draft.category,
                amount: draft.item.map { SkrblaTheme.formatCurrency($0.total) } ?? "Doplň"
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Upraví položku")
    }

    private func editor(_ draft: Binding<ReceiptDraft>) -> some View {
        let id = draft.wrappedValue.id
        return VStack(spacing: 12) {
            HStack(spacing: 12) {
                TextField("Název", text: draft.name)
                    .focused($focus, equals: .name(id))
                    .submitLabel(.next)
                    .onSubmit { focus = .amount(id) }
                TextField("Cena", text: draft.amount)
                    // Desetinná klávesnice nemá minus pro slevy.
                    .keyboardType(.numbersAndPunctuation)
                    .multilineTextAlignment(.trailing)
                    .focused($focus, equals: .amount(id))
                    .submitLabel(.done)
                    .frame(width: 88)
                Text("Kč").foregroundStyle(.secondary).accessibilityHidden(true)
            }
            .fontWeight(.medium)
            HStack {
                Menu {
                    Picker("Kategorie", selection: draft.category) {
                        ForEach(ExpenseCategory.allCases) { Label($0.rawValue, systemImage: $0.systemImage).tag($0) }
                    }
                } label: {
                    Label(draft.wrappedValue.category.rawValue, systemImage: draft.wrappedValue.category.systemImage)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                Spacer()
                Button(role: .destructive) { remove(id) } label: {
                    Label("Smazat", systemImage: "trash")
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                Button {
                    focus = nil
                    withAnimation(.smooth(duration: 0.25)) { opened = nil }
                } label: {
                    Text("Hotovo")
                        .fontWeight(.semibold)
                        .frame(minHeight: 44)
                        .padding(.leading, 12)
                        .contentShape(Rectangle())
                }
            }
            .foregroundStyle(PanelStyle.link(colorScheme))
        }
        .font(.subheadline)
        .padding(.top, 14)
        .padding(.bottom, 4)
    }

    private func add() {
        let draft = ReceiptDraft(category: newCategory)
        withAnimation(.smooth(duration: 0.25)) {
            drafts.append(draft)
            opened = draft.id
        }
        focus = .name(draft.id)
    }

    private func remove(_ id: UUID) {
        focus = nil
        withAnimation(.smooth(duration: 0.25)) {
            opened = nil
            drafts.removeAll { $0.id == id }
        }
    }
}

/// Řádek účtenky na kontrole i v detailu výdaje.
struct ReceiptItemRow: View {
    let name: String
    let detail: String?
    let category: ExpenseCategory
    let amount: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: category.systemImage)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(category.color, in: Circle())
                .accessibilityLabel(category.rawValue)
            VStack(alignment: .leading, spacing: 1) {
                Text(name).fontWeight(.medium).lineLimit(2)
                if let detail { Text(detail).font(.footnote).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 0)
            Text(amount).lineLimit(1).layoutPriority(1)
        }
        .font(.subheadline)
        .frame(minHeight: 52)
        .accessibilityElement(children: .combine)
    }
}
