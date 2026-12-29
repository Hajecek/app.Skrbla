//
//  ExpenseDetailView.swift
//  Skrbla
//
//  Detail transakce jako panel zdola: barevné záhlaví podle kategorie, akce a karty s údaji.
//

import SwiftUI

struct ExpenseDetailView: View {
    @EnvironmentObject private var financeStore: FinanceStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    /// Poslední známá podoba; drží obsah i během zavírání po smazání.
    @State private var snapshot: Expense
    @State private var panel: Panel?
    @State private var isConfirmingDelete = false
    @State private var scrollOffset: CGFloat = 0
    @State private var showsAllItems = false

    private enum Panel: String, Identifiable {
        case category, edit, related, receipt
        var id: String { rawValue }
    }

    init(expense: Expense) {
        _snapshot = State(initialValue: expense)
    }

    private var expense: Expense {
        financeStore.expenses.first { $0.id == snapshot.id } ?? snapshot
    }

    /// Transakce se stejným názvem a typem včetně téhle.
    private var related: [Expense] {
        financeStore.expenses
            .filter { $0.kind == expense.kind && $0.title.caseInsensitiveCompare(expense.title) == .orderedSame }
            .sorted { $0.date > $1.date }
    }

    private var items: [ExpenseItem] { expense.kind == .expense ? expense.items ?? [] : [] }

    private var showsCompactTitle: Bool { scrollOffset > 120 }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                hero
                actions
                    .padding(.top, 8)
                    .padding(.bottom, 4)
                if let split = expense.split { splitCard(split) }
                if !items.isEmpty { itemsCard }
                if !expense.note.isEmpty { noteCard }
                accountCard
                analyticsCard
            }
            .padding(.top, 24)
            .padding(.bottom, 24)
        }
        .onScrollGeometryChange(for: CGFloat.self) { geometry in
            geometry.contentOffset.y + geometry.contentInsets.top
        } action: { _, offset in
            scrollOffset = offset
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
        .safeAreaBar(edge: .top) { header }
        .background { backdrop }
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
        .presentationBackground(PanelStyle.background(colorScheme))
        .hiddenWhenLocked()
        .sheet(item: $panel) { panel in
            Group {
                switch panel {
                case .category:
                    CategoryPanel(selection: expense.category, onSelect: setCategory)
                case .edit:
                    ExpenseEditView(expense: expense)
                case .related:
                    RelatedExpensesPanel(title: expense.title, expenses: related) { snapshot = $0 }
                case .receipt:
                    // Rozdělený výdaj má v `amount` jen můj podíl, účtenka je na celou částku.
                    ReceiptScanView(
                        items: items, expected: expense.split?.total ?? expense.amount, takesReceiptTotal: false, doneTitle: "Uložit položky"
                    ) { items, _ in
                        setItems(items)
                        self.panel = nil
                    } onClose: {
                        self.panel = nil
                    }
                }
            }
            .presentationDragIndicator(.hidden)
            .presentationBackground(PanelStyle.background(colorScheme))
            .hiddenWhenLocked()
        }
        .alert("Smazat transakci?", isPresented: $isConfirmingDelete) {
            Button("Smazat", role: .destructive) {
                snapshot = expense
                financeStore.deleteExpense(id: snapshot.id)
                dismiss()
            }
            Button("Zrušit", role: .cancel) {}
        }
    }

    // MARK: - Záhlaví

    private var header: some View {
        HStack {
            GlassIconButton(systemImage: "xmark", label: "Zavřít") { dismiss() }
            Spacer()
            Menu {
                Button("Upravit", systemImage: "pencil") { panel = .edit }
                ShareLink(item: shareText) { Label("Sdílet", systemImage: "square.and.arrow.up") }
                Divider()
                Button("Smazat", systemImage: "trash", role: .destructive) { isConfirmingDelete = true }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 18, weight: .semibold))
                    .frame(width: 44, height: 44)
                    .glassEffect(.regular.interactive(), in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Další možnosti")
        }
        .overlay {
            Text(expense.title)
                .font(.body.weight(.medium))
                .lineLimit(1)
                .padding(.horizontal, 56)
                .blur(radius: showsCompactTitle ? 0 : 8)
                .opacity(showsCompactTitle ? 1 : 0)
                .animation(.smooth(duration: 0.25), value: showsCompactTitle)
                .accessibilityHidden(!showsCompactTitle)
        }
        .padding(.horizontal, 16)
        .padding(.top, 16)
    }

    private var hero: some View {
        VStack(spacing: 0) {
            Image(systemName: expense.category.systemImage)
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 72, height: 72)
                .background(expense.category.color, in: Circle())
                .overlay(alignment: .bottomTrailing) {
                    Group {
                        if let split = expense.split, !split.isOver {
                            SplitBadge(split: split, size: 24)
                        } else {
                            Image(systemName: expense.kind == .income ? "arrow.down.left" : "arrow.right")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(.black)
                                .frame(width: 24, height: 24)
                                .background(.white, in: Circle())
                        }
                    }
                    .offset(x: 4, y: 4)
                }
                .accessibilityHidden(true)

            Text(expense.title)
                .font(.body.weight(.medium))
                .multilineTextAlignment(.center)
                .padding(.top, 16)

            Text(signedAmount(expense.amount))
                .font(.system(size: 44, weight: .bold))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .contentTransition(.numericText())
                .padding(.top, 6)

            Text(ExpenseRowView.dateFormatter.string(from: expense.date))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .padding(.top, 8)
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity)
        .opacity(1 - min(1, max(0, scrollOffset / 170)))
        .accessibilityElement(children: .combine)
    }

    /// Záře v barvě kategorie, která při scrollování zhasne.
    private var backdrop: some View {
        CategoryGlow(color: expense.category.color)
        .opacity(1 - min(1, max(0, scrollOffset / 200)))
        .animation(.smooth, value: expense.category)
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    // MARK: - Akce

    private var actions: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Button { panel = .edit } label: {
                    pill("Upravit", "pencil", isProminent: true)
                }
                if expense.kind == .expense, items.isEmpty {
                    Button { panel = .receipt } label: {
                        pill("Účtenka", "doc.text.viewfinder")
                    }
                }
                Button(action: repeatExpense) {
                    pill("Zadat znovu", "arrow.clockwise")
                }
                ShareLink(item: shareText) {
                    pill("Sdílet", "square.and.arrow.up")
                }
            }
            .buttonStyle(SkrblaPressStyle())
            .padding(.horizontal, 16)
        }
        .scrollClipDisabled()
    }

    private func pill(_ title: String, _ systemImage: String, isProminent: Bool = false) -> some View {
        HStack(spacing: 10) {
            Image(systemName: systemImage)
                .font(.system(size: 15, weight: .semibold))
            Text(title)
                .font(.subheadline.weight(.medium))
        }
        .foregroundStyle(isProminent ? AnyShapeStyle(.background) : AnyShapeStyle(.primary))
        .padding(.horizontal, 16)
        .frame(height: 40)
        .background(isProminent ? AnyShapeStyle(.primary) : AnyShapeStyle(.primary.opacity(0.1)), in: Capsule())
        .contentShape(Capsule())
    }

    // MARK: - Karty

    private func splitCard(_ split: ExpenseSplit) -> some View {
        VStack(spacing: 0) {
            row(split.owner == nil ? "Původní částka" : "Celá částka") {
                Text(SkrblaTheme.formatCurrency(split.total))
            }
            if let owner = split.owner {
                row("Rozdělil/a") { Text(owner.name) }
            }
            ForEach(split.shares) { share in
                HStack(spacing: 12) {
                    PersonAvatar(person: share.person, size: 32)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(share.person.name).fontWeight(.medium).lineLimit(1)
                        Text(share.state.title)
                            .font(.footnote)
                            .foregroundStyle(share.state == .accepted ? AnyShapeStyle(SkrblaTheme.positive(colorScheme)) : AnyShapeStyle(.secondary))
                    }
                    Spacer(minLength: 0)
                    Text(SkrblaTheme.formatCurrency(share.amount))
                        .foregroundStyle(share.state == .declined || share.state == .cancelled ? .secondary : .primary)
                }
                .font(.subheadline)
                .frame(minHeight: 52)
                .accessibilityElement(children: .combine)
            }
        }
        .panelCard()
    }

    private var itemsCard: some View {
        let limit = 5
        // Jediný skrytý řádek by zabral stejně místa jako tlačítko.
        let shown = showsAllItems || items.count <= limit + 1 ? items : Array(items.prefix(limit))
        return VStack(spacing: 0) {
            row("Účtenka · \(ExpenseItem.countText(items.count))") {
                Button { panel = .receipt } label: { link("Upravit", "pencil") }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Upravit položky")
            }
            ForEach(Array(shown.enumerated()), id: \.offset) { _, item in
                Divider()
                ReceiptItemRow(
                    name: item.name, detail: item.quantityText, category: item.category,
                    amount: SkrblaTheme.formatCurrency(item.total)
                )
            }
            if shown.count < items.count {
                Divider()
                Button {
                    withAnimation(.smooth(duration: 0.25)) { showsAllItems = true }
                } label: {
                    Text("Zobrazit všech \(items.count)")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(PanelStyle.link(colorScheme))
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .panelCard()
    }

    private var noteCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Poznámka").foregroundStyle(.secondary)
            Text(expense.note)
        }
        .font(.subheadline)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 8)
        .panelCard()
    }

    private var accountCard: some View {
        VStack(spacing: 0) {
            row(expense.kind == .income ? "Příjemce" : "Platba z") {
                Text("Hlavní · CZK")
            }
            row("Potvrzení") {
                ShareLink(item: shareText) { link("Sdílet", "square.and.arrow.up") }
                    .buttonStyle(.plain)
            }
        }
        .panelCard()
    }

    private func relatedTitle(count: Int) -> String {
        switch count {
        case 2: "Zobrazit obě transakce"
        case 3, 4: "Zobrazit všechny \(count) transakce"
        default: "Zobrazit všech \(count) transakcí"
        }
    }

    private var analyticsCard: some View {
        let related = related
        return VStack(spacing: 0) {
            Toggle(isOn: isExcluded) {
                Text("Vyloučit z analýzy").foregroundStyle(.secondary)
            }
            // Systémový přepínač přesahuje svůj rámeček o 2 body.
            .padding(.trailing, 2)
            .frame(minHeight: 48)

            Button { panel = .category } label: {
                row("Kategorie") { link(expense.category.rawValue, expense.category.systemImage) }
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if related.count > 1 {
                row(expense.kind == .income ? "Přijato od \(expense.title)" : "Zaplaceno u \(expense.title)") {
                    Text(SkrblaTheme.formatCurrency(related.reduce(0) { $0 + $1.amount }))
                }
                Button { panel = .related } label: {
                    HStack {
                        Text(relatedTitle(count: related.count))
                            .fontWeight(.medium)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    .frame(minHeight: 48)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .font(.subheadline)
        .panelCard()
    }

    private func row(_ title: String, @ViewBuilder value: () -> some View) -> some View {
        HStack(spacing: 12) {
            Text(title)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Spacer(minLength: 0)
            value()
                .lineLimit(1)
                .layoutPriority(1)
        }
        .font(.subheadline)
        .frame(minHeight: 48)
    }

    private func link(_ title: String, _ systemImage: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: systemImage)
                .font(.system(size: 14, weight: .semibold))
            Text(title)
                .fontWeight(.medium)
        }
        .foregroundStyle(PanelStyle.link(colorScheme))
        .contentShape(Rectangle())
    }

    // MARK: - Změny

    private var isExcluded: Binding<Bool> {
        Binding(
            get: { expense.isExcludedFromAnalytics },
            set: { newValue in
                var updated = expense
                updated.isExcludedFromAnalytics = newValue
                financeStore.updateExpense(updated)
            }
        )
    }

    private func setCategory(_ category: ExpenseCategory) {
        var updated = expense
        updated.category = category
        financeStore.updateExpense(updated)
    }

    private func setItems(_ items: [ExpenseItem]) {
        var updated = expense
        updated.items = items
        financeStore.updateExpense(updated)
    }

    /// Založí stejnou transakci s dnešním datem a rovnou ji ukáže.
    private func repeatExpense() {
        var copy = expense
        copy.id = UUID()
        copy.date = Date()
        // Nová platba ještě rozdělená není.
        copy.split = nil
        // Účtenka patří k původnímu nákupu.
        copy.items = []
        financeStore.addExpense(copy)
        Task { SaveWave.play(await FinanceSync.shared.deposit(for: copy.id)) }
        withAnimation(.smooth) { snapshot = copy }
    }

    private func signedAmount(_ value: Double) -> String {
        (expense.kind == .income ? "+" : "-") + SkrblaTheme.formatCurrency(value)
    }

    private var shareText: String {
        [
            expense.title,
            signedAmount(expense.amount),
            ExpenseRowView.dateFormatter.string(from: expense.date),
            expense.category.rawValue,
            expense.note
        ]
        .filter { !$0.isEmpty }
        .joined(separator: "\n")
    }
}

// MARK: - Další panely

private struct PanelScaffold<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text(title)
                    .font(.system(size: 32, weight: .bold))
                    .accessibilityAddTraits(.isHeader)
                content
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
        .safeAreaBar(edge: .top) {
            GlassIconButton(systemImage: "xmark", label: "Zavřít") { dismiss() }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.top, 16)
        }
    }
}

private struct CategoryPanel: View {
    let selection: ExpenseCategory
    let onSelect: (ExpenseCategory) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        PanelScaffold(title: "Kategorie") {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 24) {
                ForEach(ExpenseCategory.allCases) { category in
                    Button {
                        onSelect(category)
                        dismiss()
                    } label: {
                        item(category)
                    }
                    .buttonStyle(SkrblaPressStyle())
                    .accessibilityLabel(category.rawValue)
                    .accessibilityAddTraits(category == selection ? .isSelected : [])
                }
            }
            .padding(.vertical, 20)
            .background(PanelStyle.card(colorScheme), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
    }

    private func item(_ category: ExpenseCategory) -> some View {
        VStack(spacing: 10) {
            Image(systemName: category.systemImage)
                .font(.system(size: 23, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 56, height: 56)
                .background(category.color, in: Circle())
                .overlay(alignment: .bottomTrailing) {
                    if category == selection {
                        Image(systemName: "checkmark")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.black)
                            .frame(width: 20, height: 20)
                            .background(.white, in: Circle())
                            .padding(2)
                            .background(PanelStyle.card(colorScheme), in: Circle())
                            .offset(x: 4, y: 4)
                    }
                }
            Text(category.rawValue)
                .font(.footnote.weight(.medium))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
    }
}

private struct RelatedExpensesPanel: View {
    let title: String
    let expenses: [Expense]
    let onSelect: (Expense) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        PanelScaffold(title: title) {
            LazyVStack(spacing: 0) {
                ForEach(expenses) { expense in
                    Button {
                        onSelect(expense)
                        dismiss()
                    } label: {
                        ExpenseRowView(expense: expense)
                            .padding(16)
                    }
                    .buttonStyle(ExpenseRowPressStyle())
                }
            }
            .background(PanelStyle.card(colorScheme), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
    }
}

// MARK: - Vzhled

/// Barevná záře kategorie v horní části detailu i jeho náhledu po podržení.
struct CategoryGlow: View {
    let color: Color
    var radius: CGFloat = 330
    var centerX: CGFloat = 0.6

    var body: some View {
        RadialGradient(
            stops: [
                .init(color: color.mix(with: .white, by: 0.45).opacity(0.5), location: 0),
                .init(color: color.opacity(0.32), location: 0.45),
                .init(color: color.opacity(0), location: 1)
            ],
            center: UnitPoint(x: centerX, y: 0),
            startRadius: 0,
            endRadius: radius
        )
    }
}

enum PanelStyle {
    static func background(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: 0x141414) : SkrblaTheme.background(scheme)
    }

    static func card(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: 0x1C1C1C) : .white
    }

    static func link(_ scheme: ColorScheme) -> Color {
        Color(hex: scheme == .dark ? 0x6E9BFF : 0x2F62D9)
    }
}

private struct PanelCard: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 16)
            .padding(.vertical, 6)
            .background(PanelStyle.card(colorScheme), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .padding(.horizontal, 16)
    }
}

extension View {
    func panelCard() -> some View { modifier(PanelCard()) }
}
