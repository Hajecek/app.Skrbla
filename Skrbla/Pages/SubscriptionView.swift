//
//  SubscriptionView.swift
//  Skrbla
//

import SwiftUI

struct SubscriptionView: View {
    @EnvironmentObject private var authState: AuthState
    @EnvironmentObject private var financeStore: FinanceStore
    @Environment(\.colorScheme) private var colorScheme
    @State private var showAdd = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 14) {
                        ZStack {
                            Circle()
                                .fill(SkrblaTheme.lime)
                                .frame(width: 48, height: 48)
                            Image(systemName: "repeat")
                                .font(.body.weight(.bold))
                                .foregroundStyle(SkrblaTheme.ink)
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Měsíčně")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(SkrblaTheme.muted)
                            Text(SkrblaTheme.formatCurrency(financeStore.monthlySubscriptionsCost))
                                .font(.system(size: 28, weight: .bold))
                                .foregroundStyle(SkrblaTheme.text(colorScheme))
                            Text("\(financeStore.activeSubscriptions.count) aktivních")
                                .font(.footnote)
                                .foregroundStyle(SkrblaTheme.muted)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 8)
                    .listRowBackground(SkrblaTheme.surface(colorScheme))
                }

                Section("Aktivní") {
                    if financeStore.activeSubscriptions.isEmpty {
                        ContentUnavailableView(
                            "Žádná předplatná",
                            systemImage: "calendar",
                            description: Text("Přidej Netflix, Spotify a další.")
                        )
                        .listRowBackground(Color.clear)
                    } else {
                        ForEach(financeStore.activeSubscriptions) { item in
                            NavigationLink {
                                SubscriptionEditorView(item: item)
                            } label: {
                                SubscriptionRowView(item: item)
                            }
                            .listRowBackground(SkrblaTheme.surface(colorScheme))
                        }
                        .onDelete { offsets in
                            let ids = offsets.map { financeStore.activeSubscriptions[$0].id }
                            ids.forEach(financeStore.deleteSubscription)
                        }
                    }
                }

                let inactive = financeStore.subscriptions.filter { !$0.isActive }
                if !inactive.isEmpty {
                    Section("Neaktivní") {
                        ForEach(inactive) { item in
                            NavigationLink {
                                SubscriptionEditorView(item: item)
                            } label: {
                                SubscriptionRowView(item: item)
                                    .opacity(0.65)
                            }
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(SkrblaTheme.background(colorScheme).ignoresSafeArea())
            .navigationTitle("Předplatné")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Zavřít", systemImage: "xmark") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showAdd = true
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("Nové předplatné")
                }
            }
            .sheet(isPresented: $showAdd) {
                NavigationStack {
                    SubscriptionEditorView(item: nil)
                }
            }
        }
    }
}

struct SubscriptionRowView: View {
    let item: SubscriptionItem

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(SkrblaTheme.lime.opacity(0.22))
                Image(systemName: "repeat")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(SkrblaTheme.limeDeep)
            }
            .frame(width: 40, height: 40)

            VStack(alignment: .leading, spacing: 2) {
                Text(item.name)
                    .font(.body.weight(.semibold))
                Text("Další platba \(SkrblaTheme.formatDate(item.nextBillingDate, style: .medium))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 2) {
                Text(SkrblaTheme.formatCurrency(item.amount))
                    .font(.body.weight(.semibold))
                Text(item.cycle.rawValue)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.vertical, 2)
    }
}

struct SubscriptionEditorView: View {
    @EnvironmentObject private var financeStore: FinanceStore
    @Environment(\.dismiss) private var dismiss

    let item: SubscriptionItem?

    @State private var name = ""
    @State private var amountText = ""
    @State private var cycle: BillingCycle = .monthly
    @State private var nextBillingDate = Date()
    @State private var isActive = true
    @State private var note = ""

    private var isEditing: Bool { item != nil }

    var body: some View {
        Form {
            Section("Předplatné") {
                TextField("Název", text: $name)
                TextField("Částka", text: $amountText)
                    .keyboardType(.decimalPad)
                Picker("Cyklus", selection: $cycle) {
                    ForEach(BillingCycle.allCases) { item in
                        Text(item.rawValue).tag(item)
                    }
                }
                DatePicker("Další platba", selection: $nextBillingDate, displayedComponents: .date)
                Toggle("Aktivní", isOn: $isActive)
            }
            Section("Poznámka") {
                TextField("Volitelná poznámka", text: $note)
            }
            Section {
                Button(isEditing ? "Uložit" : "Přidat") {
                    save()
                }
                .fontWeight(.semibold)
                .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || parsedAmount <= 0)

                if isEditing {
                    Button("Smazat", role: .destructive) {
                        if let id = item?.id {
                            financeStore.deleteSubscription(id: id)
                        }
                        dismiss()
                    }
                }
            }
        }
        .navigationTitle(isEditing ? "Upravit" : "Nové předplatné")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Zavřít") { dismiss() }
            }
        }
        .onAppear {
            guard let item else { return }
            name = item.name
            amountText = item.amount.formatted(.number.grouping(.never).precision(.fractionLength(0...2)))
            cycle = item.cycle
            nextBillingDate = item.nextBillingDate
            isActive = item.isActive
            note = item.note
        }
    }

    private var parsedAmount: Double {
        let normalized = amountText.replacingOccurrences(of: ",", with: ".")
        return Double(normalized) ?? 0
    }

    private func save() {
        let model = SubscriptionItem(
            id: item?.id ?? UUID(),
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            amount: parsedAmount,
            cycle: cycle,
            category: item?.category ?? .subscriptions,
            nextBillingDate: nextBillingDate,
            isActive: isActive,
            note: note.trimmingCharacters(in: .whitespacesAndNewlines)
        )
        if item == nil {
            financeStore.addSubscription(model)
        } else {
            financeStore.updateSubscription(model)
        }
        dismiss()
    }
}

#Preview {
    SubscriptionView()
        .environmentObject(AuthState())
        .environmentObject(FinanceStore.shared)
}
