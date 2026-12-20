//
//  DashboardCatalogView.swift
//  Skrbla
//
//  Nabídka widgetů a nastavení jednoho z nich. Náhledy kreslí skutečný widget
//  nad daty uživatele.
//

import SwiftUI

struct DashboardCatalogView: View {
    let finance: DashboardFinance
    let isHidden: Bool
    let onAdd: (DashboardWidget) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 32) {
                    ForEach(DashboardWidgetKind.allCases) { kind in
                        DashboardCatalogEntry(kind: kind, finance: finance, isHidden: isHidden) { widget in
                            onAdd(widget)
                            dismiss()
                        }
                    }
                }
                .padding(16)
            }
            .background(SkrblaTheme.background(colorScheme).ignoresSafeArea())
            .navigationTitle("Přidat widget")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Zavřít", systemImage: "xmark") { dismiss() }
                }
            }
        }
        .tint(colorScheme == .dark ? .white : SkrblaTheme.ink)
        .hiddenWhenLocked()
    }
}

private struct DashboardCatalogEntry: View {
    let kind: DashboardWidgetKind
    let finance: DashboardFinance
    let isHidden: Bool
    let onAdd: (DashboardWidget) -> Void

    @State private var size: DashboardWidgetSize

    init(
        kind: DashboardWidgetKind, finance: DashboardFinance, isHidden: Bool, onAdd: @escaping (DashboardWidget) -> Void
    ) {
        self.kind = kind
        self.finance = finance
        self.isHidden = isHidden
        self.onAdd = onAdd
        _size = State(initialValue: DashboardWidget(kind: kind).size)
    }

    var body: some View {
        let widget = DashboardWidget(kind: kind, size: size)

        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(kind.title)
                        .font(.title3.weight(.bold))
                        .accessibilityAddTraits(.isHeader)
                    Text(kind.detail)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Button {
                    onAdd(widget)
                } label: {
                    Text("Přidat")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(SkrblaTheme.ink)
                        .padding(.horizontal, 16)
                        .frame(height: 40)
                        .background(SkrblaTheme.lime, in: Capsule())
                }
                .buttonStyle(SkrblaPressStyle())
                .accessibilityLabel("Přidat \(kind.title)")
            }

            DashboardWidgetPreview(widget: widget, finance: finance, isHidden: isHidden)

            if kind.sizes.count > 1 {
                DashboardSizePicker(sizes: kind.sizes, size: $size)
            } else {
                Text("Velikost: \(kind.sizes[0].title)")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct DashboardSizePicker: View {
    let sizes: [DashboardWidgetSize]
    @Binding var size: DashboardWidgetSize

    var body: some View {
        Picker("Velikost", selection: $size.animation(.smooth(duration: 0.3))) {
            ForEach(sizes) { Text($0.title).tag($0) }
        }
        .pickerStyle(.segmented)
    }
}

private struct DashboardWidgetPreview: View {
    let widget: DashboardWidget
    let finance: DashboardFinance
    let isHidden: Bool

    var body: some View {
        DashboardWidgetView(widget: widget, finance: finance, isHidden: isHidden)
            .containerRelativeFrame(.horizontal) { width, _ in
                widget.size == .small ? (width - 48) / 2 : width - 32
            }
            .frame(maxWidth: .infinity)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// Nastavení widgetu; změny platí hned.
struct DashboardWidgetSettingsView: View {
    @State private var widget: DashboardWidget
    let finance: DashboardFinance
    let isHidden: Bool
    let onChange: (DashboardWidget) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    init(
        widget: DashboardWidget, finance: DashboardFinance, isHidden: Bool, onChange: @escaping (DashboardWidget) -> Void
    ) {
        _widget = State(initialValue: widget)
        self.finance = finance
        self.isHidden = isHidden
        self.onChange = onChange
    }

    var body: some View {
        let kind = widget.kind

        NavigationStack {
            Form {
                Section {
                    DashboardWidgetPreview(widget: widget, finance: finance, isHidden: isHidden)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }

                if kind.sizes.count > 1 {
                    Section("Velikost") {
                        DashboardSizePicker(sizes: kind.sizes, size: $widget.size)
                    }
                }

                if !kind.spans.isEmpty {
                    Section {
                        Picker("Časové období", selection: $widget.span) {
                            ForEach(kind.spans) { Text($0.accessibilityName).tag($0) }
                        }
                    }
                }

                if kind.hasChart || kind.hasChange {
                    Section("Zobrazení") {
                        if kind.hasChart { Toggle("Graf", isOn: $widget.showsChart) }
                        if kind.hasChange {
                            Toggle("Změna v korunách", isOn: $widget.showsAmountChange)
                            Toggle("Změna v procentech", isOn: $widget.showsPercentChange)
                        }
                    }
                }

                if kind.hasCategories {
                    Section {
                        ForEach(ExpenseCategory.allCases) { category in
                            Toggle(isOn: includes(category)) {
                                Label(category.rawValue, systemImage: category.systemImage)
                            }
                        }
                    } header: {
                        Text("Kategorie")
                    } footer: {
                        Text("Bez výběru se počítají všechny.")
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(SkrblaTheme.background(colorScheme).ignoresSafeArea())
            .navigationTitle(kind.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Hotovo") { dismiss() }
                }
            }
        }
        .tint(SkrblaTheme.limeDeep)
        .onChange(of: widget) { _, widget in onChange(widget) }
        .hiddenWhenLocked()
    }

    private func includes(_ category: ExpenseCategory) -> Binding<Bool> {
        Binding(
            get: { widget.categories.contains(category) },
            set: { isOn in
                if isOn { widget.categories.insert(category) } else { widget.categories.remove(category) }
            }
        )
    }
}
