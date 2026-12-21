//
//  ExpenseRowActions.swift
//  Skrbla
//
//  Akce s řádkem transakce: posunutím doleva se ukáže Skrýt a Smazat, dlouhým tahem
//  se rovnou smaže. Podržení ukáže náhled transakce s nabídkou.
//

import SwiftUI
import UIKit

extension EnvironmentValues {
    /// Smaže transakci a na chvíli nabídne její vrácení.
    @Entry var deleteExpense: ((Expense) -> Void)?
    /// Skryje transakci z Domů (nebo ji vrátí) a po skrytí nabídne Zpět.
    @Entry var setExpenseHiddenFromHome: ((Expense, Bool) -> Void)?
    @Entry var expenseSwipe: ExpenseSwipeState?
}

/// Vysunuté akce smí mít jen jeden řádek naráz.
@Observable
final class ExpenseSwipeState {
    var openID: Expense.ID?

    /// Kde na obrazovce leží řádky. Podržení na nich otevře náhled, ne úpravy přehledu.
    @ObservationIgnored private var rowFrames: [Expense.ID: CGRect] = [:]

    func setFrame(_ frame: CGRect?, for id: Expense.ID) {
        rowFrames[id] = frame
    }

    func containsRow(at point: CGPoint) -> Bool {
        rowFrames.values.contains { $0.contains(point) }
    }
}

extension View {
    /// Patří na celý řádek transakce, ne jen na jeho obsah.
    func expenseRowActions(_ expense: Expense, isAmountHidden: Bool, onOpen: @escaping () -> Void) -> some View {
        modifier(ExpenseRowActions(expense: expense, isAmountHidden: isAmountHidden, onOpen: onOpen))
    }
}

private struct ExpenseRowActions: ViewModifier {
    let expense: Expense
    let isAmountHidden: Bool
    let onOpen: () -> Void

    @EnvironmentObject private var financeStore: FinanceStore
    @Environment(\.deleteExpense) private var deleteExpense
    @Environment(\.setExpenseHiddenFromHome) private var setExpenseHiddenFromHome
    @Environment(\.expenseSwipe) private var swipe
    @Environment(\.openSplit) private var openSplit
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    @State private var offset: CGFloat = 0
    @State private var dragStart: CGFloat = 0
    @State private var rowWidth: CGFloat = 0
    @State private var isPastDelete = false
    @State private var lastFrame = LastFrame()

    /// Poslední poloha řádku. Třída, aby posun stránky řádky nepřekresloval.
    private final class LastFrame {
        var value: CGRect?
    }

    /// Stejné zaoblení jako karta, aby pozadí řádku nepřečnívalo přes její rohy.
    private static let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
    private static let buttonWidth: CGFloat = 72
    private static let spacing: CGFloat = 8
    private var revealWidth: CGFloat { Self.buttonWidth * 2 + Self.spacing * 3 }
    /// Za touhle hranicí se řádek po puštění smaže.
    private var deleteThreshold: CGFloat { max(rowWidth * 0.62, revealWidth + 60) }
    private var isOpen: Bool { offset < 0 }

    func body(content: Content) -> some View {
        content
            .background {
                // Posouvaný řádek se podbarví stejně jako při stisku, ať je vidět, co se posouvá.
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(.primary.opacity(0.1))
                    .padding(4)
                    .opacity(isOpen ? 1 : 0)
                    .animation(.easeOut(duration: 0.15), value: isOpen)
            }
            // Při podržení se řádek zvedne jako plná karta. Průhledný by se mísil s textem pod sebou.
            .background(SkrblaTheme.surface(colorScheme), in: Self.shape)
            .contentShape(.contextMenuPreview, Self.shape)
            .contextMenu {
                menu
            } preview: {
                ExpensePreviewCard(expense: expense, isAmountHidden: isAmountHidden)
            }
            .overlay {
                // Otevřený řádek se klepnutím zavře, detail se neotevře.
                if isOpen {
                    Color.clear
                        .contentShape(Rectangle())
                        .onTapGesture { close() }
                }
            }
            .offset(x: offset)
            .background(alignment: .trailing) {
                if offset < 0 { actions }
            }
            // Odsunutý obsah nesmí přetéct přes okraj karty.
            .clipped()
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
                rowWidth = frame.width
                lastFrame.value = frame
                swipe?.setFrame(frame, for: expense.id)
            }
            .onDisappear { swipe?.setFrame(nil, for: expense.id) }
            .gesture(RowSwipeGesture(
                isOpen: isOpen,
                onBegan: { dragStart = offset },
                onChanged: drag,
                onEnded: release
            ))
            // Řádek vrácený přes Zpět může dostat svůj starý stav, i s odsunutím při mazání.
            .onAppear {
                // Po návratu z jiné záložky se poloha nezměnila, sama by se znovu neohlásila.
                if let frame = lastFrame.value { swipe?.setFrame(frame, for: expense.id) }
                offset = 0
                isPastDelete = false
            }
            .onChange(of: swipe?.openID) { _, id in
                if id != expense.id, isOpen { close() }
            }
            .sensoryFeedback(.impact(weight: .medium), trigger: isPastDelete) { _, isPast in isPast }
            .accessibilityAction(named: homeTitle) { toggleHome() }
            .accessibilityAction(named: "Smazat") { delete() }
    }

    // MARK: - Nabídka

    @ViewBuilder
    private var menu: some View {
        Button("Otevřít detail", systemImage: "doc.text.magnifyingglass", action: onOpen)
        if expense.canSplit, let openSplit {
            Button("Split", systemImage: "person.2") { openSplit(expense) }
        }
        Button(homeTitle, systemImage: expense.isHiddenFromHome ? "eye" : "eye.slash") { toggleHome() }
        Button(
            expense.isExcludedFromAnalytics ? "Počítat do analýz" : "Nepočítat do analýz",
            systemImage: "chart.bar.xaxis"
        ) {
            var updated = expense
            updated.isExcludedFromAnalytics.toggle()
            financeStore.updateExpense(updated)
        }
        Divider()
        Button("Smazat", systemImage: "trash", role: .destructive) { delete() }
    }

    private var homeTitle: String { expense.isHiddenFromHome ? "Zobrazit na Domů" : "Skrýt z Domů" }

    // MARK: - Vysunuté akce

    private var actions: some View {
        HStack(spacing: Self.spacing) {
            if !isPastDelete {
                actionButton(
                    expense.isHiddenFromHome ? "Na Domů" : "Skrýt",
                    systemImage: expense.isHiddenFromHome ? "eye" : "eye.slash",
                    color: Color(.systemGray)
                ) { toggleHome() }
                .transition(.scale(scale: 0.6, anchor: .trailing).combined(with: .opacity))
            }
            actionButton("Smazat", systemImage: "trash", color: .red) { delete() }
                .frame(maxWidth: isPastDelete ? .infinity : Self.buttonWidth)
        }
        .padding(Self.spacing)
        .frame(width: max(-offset, 0), alignment: .trailing)
        .clipped()
        .opacity(min(max(-offset, 0) / (revealWidth * 0.6), 1))
        .animation(.smooth(duration: 0.22), value: isPastDelete)
        .accessibilityHidden(true)
    }

    private func actionButton(
        _ title: String, systemImage: String, color: Color, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: systemImage)
                    .font(.system(size: 17, weight: .semibold))
                Text(title)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(color, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(SkrblaPressStyle())
        .frame(width: Self.buttonWidth)
    }

    // MARK: - Tažení

    private func drag(_ translation: CGFloat) {
        var next = dragStart + translation
        if next > 0 {
            // Doprava jen trochu povolí, nic tam není.
            next *= 0.15
        }
        offset = next
        let isPast = -next > deleteThreshold
        if isPast != isPastDelete { isPastDelete = isPast }
    }

    private func release(_ velocity: CGFloat) {
        if isPastDelete {
            delete()
        } else if -offset > revealWidth / 2 || (velocity < -600 && offset < 0) {
            open()
        } else {
            close()
        }
    }

    private func open() {
        swipe?.openID = expense.id
        withAnimation(spring) { offset = -revealWidth }
    }

    private func close() {
        if swipe?.openID == expense.id { swipe?.openID = nil }
        withAnimation(spring) {
            offset = 0
            isPastDelete = false
        }
    }

    private var spring: Animation {
        reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.34, dampingFraction: 0.86)
    }

    // MARK: - Změny

    private func toggleHome() {
        let isHidden = !expense.isHiddenFromHome
        close()
        if let setExpenseHiddenFromHome {
            setExpenseHiddenFromHome(expense, isHidden)
        } else {
            withAnimation(.smooth(duration: 0.35)) { financeStore.setHiddenFromHome(isHidden, id: expense.id) }
        }
    }

    private func delete() {
        if swipe?.openID == expense.id { swipe?.openID = nil }
        withAnimation(.smooth(duration: 0.25)) { offset = -max(rowWidth, revealWidth) }
        deleteExpense?(expense)
    }
}

/// Vodorovný tah po řádku. Svislý se nechytí, takže stránka dál normálně scrolluje.
private struct RowSwipeGesture: UIGestureRecognizerRepresentable {
    let isOpen: Bool
    let onBegan: () -> Void
    let onChanged: (CGFloat) -> Void
    let onEnded: (CGFloat) -> Void

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var isOpen = false

        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer else { return false }
            let velocity = pan.velocity(in: pan.view)
            guard abs(velocity.x) > abs(velocity.y) * 1.3 else { return false }
            // Doprava jen zavírá, aby nepřekáželo tažení zpět od kraje.
            return velocity.x < 0 || isOpen
        }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let recognizer = UIPanGestureRecognizer()
        recognizer.delegate = context.coordinator
        context.coordinator.isOpen = isOpen
        return recognizer
    }

    func updateUIGestureRecognizer(_ recognizer: UIPanGestureRecognizer, context: Context) {
        context.coordinator.isOpen = isOpen
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        switch recognizer.state {
        case .began:
            onBegan()
            onChanged(recognizer.translation(in: recognizer.view).x)
        case .changed:
            onChanged(recognizer.translation(in: recognizer.view).x)
        case .ended, .cancelled, .failed:
            onEnded(recognizer.velocity(in: recognizer.view).x)
        default:
            break
        }
    }
}

// MARK: - Náhled

/// Co se ukáže při podržení řádku.
private struct ExpensePreviewCard: View {
    let expense: Expense
    let isAmountHidden: Bool

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(spacing: 0) {
            Image(systemName: expense.category.systemImage)
                .font(.system(size: 28, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 64, height: 64)
                .background(expense.category.color, in: Circle())
                // Ikona nemá sedět nalepená u horního okraje.
                .padding(.top, 16)

            Text(expense.title)
                .font(.title3.weight(.semibold))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .padding(.top, 18)

            Text(isAmountHidden ? "••••" : SkrblaTheme.formatSignedAmount(expense))
                .font(.system(size: 34, weight: .bold, design: .rounded))
                .foregroundStyle(SkrblaTheme.amount(expense.kind, colorScheme))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.top, 4)

            VStack(spacing: 0) {
                row("Datum", ExpenseRowView.dateFormatter.string(from: expense.date))
                Divider()
                row("Kategorie", expense.category.rawValue)
                Divider()
                row("Typ", expense.kind.rawValue)
                if !expense.note.isEmpty {
                    Divider()
                    row("Poznámka", expense.note)
                }
            }
            .padding(.horizontal, 16)
            .background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .padding(.top, 24)

            if expense.isHiddenFromHome || expense.isExcludedFromAnalytics {
                HStack(spacing: 8) {
                    if expense.isHiddenFromHome { badge("Skryto z Domů", "eye.slash") }
                    if expense.isExcludedFromAnalytics { badge("Mimo analýzy", "chart.bar.xaxis") }
                }
                .padding(.top, 14)
            }
        }
        .padding(28)
        .frame(width: 340)
        // Stejné pozadí a barevná záře jako v detailu, který se otevře klepnutím.
        .background {
            PanelStyle.background(colorScheme)
                .overlay { glow }
        }
    }

    /// Barva kategorie přes celou šířku, jen nahoře a se zaobleným okrajem.
    /// Kruhová záře z detailu by tu sahala až k údajům.
    private var glow: some View {
        let color = expense.category.color
        return EllipticalGradient(
            stops: [
                .init(color: color.mix(with: .white, by: 0.45).opacity(0.5), location: 0),
                .init(color: color.opacity(0.3), location: 0.4),
                .init(color: color.opacity(0), location: 1)
            ],
            center: .top
        )
        // Ovál je širší než náhled, aby barva došla až k bočním okrajům.
        .frame(width: 600, height: 250)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .clipped()
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack(spacing: 12) {
            Text(title).foregroundStyle(.secondary)
            Spacer(minLength: 0)
            Text(value).lineLimit(1)
        }
        .font(.subheadline)
        .frame(minHeight: 44)
    }

    private func badge(_ title: String, _ systemImage: String) -> some View {
        Label(title, systemImage: systemImage)
            .font(.caption.weight(.medium))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 10)
            .frame(height: 28)
            .background(.primary.opacity(0.06), in: Capsule())
    }
}

// MARK: - Smazáno / Skryto · Zpět

/// Co jde z lišty vrátit.
enum ExpenseUndo {
    case deleted(Expense, index: Int)
    case hiddenFromHome(Expense)

    var expense: Expense {
        switch self {
        case .deleted(let expense, _), .hiddenFromHome(let expense): expense
        }
    }
}

/// Lišta po smazání nebo skrytí. Zmizí sama, do té doby jde změna vrátit.
struct ExpenseUndoToast: View {
    let undo: ExpenseUndo
    let onUndo: () -> Void

    private var icon: String {
        if case .deleted = undo { "trash" } else { "eye.slash" }
    }

    private var message: String {
        if case .deleted = undo { "Smazáno: \(undo.expense.title)" } else { "Skryto z Domů: \(undo.expense.title)" }
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.secondary)
            Text(message)
                .font(.subheadline.weight(.medium))
                .lineLimit(1)
            Spacer(minLength: 8)
            Button(action: onUndo) {
                Text("Zpět")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 14)
                    .frame(height: 34)
                    .background(SkrblaTheme.lime, in: Capsule())
                    .foregroundStyle(SkrblaTheme.ink)
                    .contentShape(Capsule())
            }
            .buttonStyle(SkrblaPressStyle())
        }
        .padding(.leading, 18)
        .padding(.trailing, 8)
        .frame(height: 50)
        .glassEffect(.regular, in: Capsule())
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: "Zpět", onUndo)
    }
}
