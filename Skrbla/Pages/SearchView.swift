//
//  SearchView.swift
//  Skrbla
//

import SwiftUI

struct SearchView: View {
    let onClose: () -> Void

    @EnvironmentObject private var financeStore: FinanceStore
    @Environment(\.openHomeOverlay) private var openHomeOverlay
    @Environment(\.openExpense) private var openExpense
    @Environment(\.selectAppTab) private var selectAppTab
    @Environment(\.openSubscriptions) private var openSubscriptions
    @Environment(\.searchRevealProgress) private var reveal
    @Environment(\.isSearchFieldActive) private var isFieldActive
    @State private var text = ""
    @FocusState private var isFocused: Bool

    private var query: String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var results: [Expense] {
        financeStore.expenses
            .filter {
                $0.title.localizedStandardContains(query)
                    || $0.note.localizedStandardContains(query)
                    || $0.category.rawValue.localizedStandardContains(query)
            }
            .sorted { $0.date > $1.date }
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            Group {
                if query.isEmpty {
                    shortcuts
                } else if results.isEmpty {
                    ContentUnavailableView.search(text: query)
                        .padding(.top, 60)
                } else {
                    resultsCard
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .opacity(reveal)
        }
        .scrollDismissesKeyboard(.interactively)
        .scrollEdgeEffectStyle(.soft, for: .top)
        .safeAreaBar(edge: .top) { searchBar }
        .onAppear { isFocused = true }
        .onChange(of: isFieldVisible) { _, visible in setFieldActive(visible) }
        .onDisappear { setFieldActive(false) }
    }

    private var isFieldVisible: Bool { reveal > 0.02 }

    private func setFieldActive(_ active: Bool) {
        withTransaction(\.disablesAnimations, true) { isFieldActive.wrappedValue = active }
    }

    private var searchBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 19, weight: .semibold))
            TextField("", text: $text)
                .font(.subheadline)
                .focused($isFocused)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .accessibilityLabel("Vyhledat")
                .background(alignment: .leading) { placeholder }
        }
        .padding(.horizontal, 13)
        .frame(height: HomeHeader.height)
        .glassEffect(.regular, in: Capsule())
        // Pole začíná přesně na místě pole z domovské hlavičky a roztáhne se přes ni.
        .padding(.leading, lerp(HomeHeader.searchLeading, HomeHeader.margin))
        .padding(.trailing, HomeHeader.searchTrailing)
        .opacity(isFieldVisible ? 1 : 0)
        .overlay(alignment: .trailing) {
            GlassIconButton(systemImage: "xmark", label: "Zavřít", action: onClose)
                .blur(radius: 6 * (1 - reveal))
                .opacity(reveal)
                .padding(.trailing, HomeHeader.margin)
        }
    }

    /// První slovo je stejné jako v domovské hlavičce, zbytek se prolne.
    @ViewBuilder
    private var placeholder: some View {
        if text.isEmpty {
            HStack(spacing: 4) {
                Text("Vyhledat")
                    .fixedSize()
                    .foregroundStyle(.primary.opacity(1 - 0.4 * reveal))
                Text("obchod, poznámku, kategorii…")
                    .foregroundStyle(.secondary)
                    .opacity(reveal)
            }
            .font(.subheadline)
            .lineLimit(1)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    private func lerp(_ start: CGFloat, _ end: CGFloat) -> CGFloat {
        start + (end - start) * reveal
    }

    private var shortcuts: some View {
        HStack(alignment: .top, spacing: 0) {
            shortcut("Historie", "clock") { go(to: .history) }
            shortcut("Předplatné", "repeat") {
                onClose()
                openSubscriptions?()
            }
            shortcut("Analýzy", "chart.pie.fill") { openHomeOverlay?(.analytics) }
            shortcut("Profil", "person.fill") { go(to: .profile) }
        }
        .padding(.vertical, 16)
        .homeCard(translucent: true)
    }

    private func go(to tab: AppTab) {
        onClose()
        selectAppTab?(tab)
    }

    private func shortcut(_ title: String, _ systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: systemImage)
                    .font(.system(size: 22, weight: .semibold))
                    .frame(width: 60, height: 60)
                    .background(.primary.opacity(0.1), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                Text(title)
                    .font(.caption.weight(.medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(.primary)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(SkrblaPressStyle())
    }

    private var resultsCard: some View {
        LazyVStack(spacing: 0) {
            ForEach(results) { expense in
                Button {
                    openExpense?(expense)
                } label: {
                    ExpenseRowView(expense: expense)
                        .padding(16)
                }
                .buttonStyle(ExpenseRowPressStyle())
            }
        }
        .homeCard(translucent: true)
    }
}
