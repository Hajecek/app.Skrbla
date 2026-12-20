//
//  HomeDashboard.swift
//  Skrbla
//
//  Karty domovské obrazovky a jejich úpravy: podržení spustí úpravy, tažením
//  se karty přeskládají, dole se přidávají widgety.
//

import SwiftUI

struct HomeDashboard<Block: View>: View {
    @Binding var isEditing: Bool
    @Binding var isShowingCatalog: Bool
    let hideBalances: Bool
    let scroll: DashboardScroll
    let openSettings: () -> Void
    @ViewBuilder let block: (DashboardBlock) -> Block

    @StateObject private var store: DashboardStore
    @StateObject private var source: DashboardFinanceSource
    @Environment(\.sessionUnlocked) private var sessionUnlocked
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.expenseSwipe) private var expenseSwipe

    @State private var lift: Lift?
    @State private var tracker = DragTracker()
    @State private var configured: DashboardWidget?
    @State private var addedCount = 0

    private struct Lift: Equatable {
        let id: DashboardItem.ID
        var origin: CGPoint
    }

    init(
        user: String, financeStore: FinanceStore, isEditing: Binding<Bool>, isShowingCatalog: Binding<Bool>,
        hideBalances: Bool, scroll: DashboardScroll, openSettings: @escaping () -> Void,
        @ViewBuilder block: @escaping (DashboardBlock) -> Block
    ) {
        _isEditing = isEditing
        _isShowingCatalog = isShowingCatalog
        self.hideBalances = hideBalances
        self.scroll = scroll
        self.openSettings = openSettings
        self.block = block
        _store = StateObject(wrappedValue: DashboardStore(user: user))
        _source = StateObject(wrappedValue: DashboardFinanceSource(store: financeStore))
    }

    var body: some View {
        VStack(spacing: DashboardLayout.spacing) {
            DashboardLayout(lifted: liftedSlot) {
                ForEach(store.items) { item in
                    card(item)
                        .layoutValue(key: DashboardHalfKey.self, value: item.isHalf)
                        .zIndex(lift?.id == item.id ? 1 : 0)
                        .transition(reduceMotion ? .opacity : .scale(scale: 0.8).combined(with: .opacity))
                }
            }
            .background(alignment: .topLeading) { dropPreview }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
                tracker.container = frame
                updateLift()
            }

            addPill
                .padding(.top, 8)
                // Odstup od spodní lišty, i když je zrovna v plné velikosti.
                .padding(.bottom, 28)
        }
        .sheet(isPresented: $isShowingCatalog) {
            DashboardCatalogView(finance: source.finance, isHidden: hideBalances, onAdd: add)
        }
        .sheet(item: $configured) { widget in
            DashboardWidgetSettingsView(widget: widget, finance: source.finance, isHidden: hideBalances) { widget in
                withAnimation(.smooth(duration: 0.3)) { store.update(widget) }
            }
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: isEditing) { _, isEditing in isEditing }
        .sensoryFeedback(.impact(weight: .light), trigger: lift?.id) { _, id in id != nil }
        .sensoryFeedback(.selection, trigger: store.items.map(\.id))
        .sensoryFeedback(.success, trigger: addedCount)
        .sensoryFeedback(.impact(weight: .medium), trigger: isShowingCatalog) { _, isShowing in isShowing }
        .onChange(of: isEditing) { _, isEditing in if !isEditing { drop() } }
        .onChange(of: sessionUnlocked) { _, isUnlocked in if !isUnlocked { isEditing = false } }
        .onDisappear { drop() }
        .task(id: lift?.id) { await scrollAtEdges() }
    }

    // MARK: - Karta

    private func card(_ item: DashboardItem) -> some View {
        let isLifted = lift?.id == item.id

        return content(item)
            .allowsHitTesting(!isEditing)
            .accessibilityHidden(isEditing)
            .overlay {
                if isEditing {
                    // Kryje tlačítka karty, aby se při úpravách nic neotevřelo.
                    Color.clear
                        .contentShape(Rectangle())
                        .onTapGesture { configured = item.widget }
                        .accessibilityElement()
                        .accessibilityLabel(item.title)
                        .accessibilityAddTraits(item.widget == nil ? [] : .isButton)
                        .accessibilityAction(named: "Posunout výš") { step(item, -1) }
                        .accessibilityAction(named: "Posunout níž") { step(item, 1) }
                }
            }
            .overlay(alignment: .top) {
                if isEditing, let widget = item.widget { badges(widget) }
            }
            .modifier(DashboardWiggle(isActive: isEditing && !isLifted && !reduceMotion, angle: item.isHalf ? 1 : 0.45))
            .scaleEffect(isLifted && !reduceMotion ? 1.03 : 1)
            .shadow(color: .black.opacity(isLifted ? 0.3 : 0), radius: 20, y: 10)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { tracker.heights[item.id] = $0 }
            .gesture(DashboardLongPress(
                // Při úpravách stačí krátké podržení, tah hned od začátku dál posouvá stránku.
                duration: isEditing ? 0.15 : 0.45,
                // Na řádku transakce patří podržení jejímu náhledu. Při úpravách řádky nic nedělají.
                canBegin: { isEditing || !(expenseSwipe?.containsRow(at: $0) ?? false) },
                onBegan: { begin(item, at: $0) },
                onMoved: { finger in
                    tracker.finger = finger
                    updateLift()
                },
                onEnded: drop
            ))
            .accessibilityAction(named: "Upravit přehled") { withAnimation(.smooth) { isEditing = true } }
    }

    @ViewBuilder
    private func content(_ item: DashboardItem) -> some View {
        switch item {
        case .block(let kind):
            block(kind)
        case .widget(let widget):
            DashboardWidgetCard(
                widget: widget, finance: source.finance, isHidden: hideBalances, openSettings: openSettings
            )
            .padding(.horizontal, item.isHalf ? 0 : DashboardLayout.margin)
        }
    }

    private func badges(_ widget: DashboardWidget) -> some View {
        HStack {
            badge("minus", "Odebrat \(widget.kind.title)") {
                withAnimation(.smooth(duration: 0.35)) { store.remove(widget.id.uuidString) }
            }
            Spacer()
            Menu {
                if widget.kind.sizes.count > 1 {
                    Picker("Velikost", selection: size(of: widget)) {
                        ForEach(widget.kind.sizes) { Text($0.title).tag($0) }
                    }
                }
                Button("Nastavit widget", systemImage: "slider.horizontal.3") { configured = widget }
            } label: {
                badgeIcon("slider.horizontal.3")
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Nastavit \(widget.kind.title)")
        }
        .padding(.horizontal, widget.size == .small ? -10 : 4)
        .padding(.top, -14)
        .transition(.scale.combined(with: .opacity))
    }

    private func badge(_ systemImage: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { badgeIcon(systemImage) }
            .buttonStyle(.plain)
            .accessibilityLabel(label)
    }

    private func badgeIcon(_ systemImage: String) -> some View {
        Image(systemName: systemImage)
            .font(.system(size: 12, weight: .bold))
            .foregroundStyle(.primary)
            .frame(width: 28, height: 28)
            .background(.regularMaterial, in: Circle())
            .overlay { Circle().strokeBorder(.primary.opacity(0.12)) }
            .frame(width: 44, height: 44)
            .contentShape(Circle())
    }

    private func size(of widget: DashboardWidget) -> Binding<DashboardWidgetSize> {
        Binding(
            get: { widget.size },
            set: { size in
                var resized = widget
                resized.size = size
                withAnimation(.smooth(duration: 0.35)) { store.update(resized) }
            }
        )
    }

    private var addPill: some View {
        Button {
            isShowingCatalog = true
        } label: {
            Label("Přidat widget", systemImage: "plus")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.primary)
                .padding(.horizontal, 18)
                .frame(height: 40)
                .homeCard()
        }
        .buttonStyle(SkrblaPressStyle())
    }

    private func add(_ widget: DashboardWidget) {
        withAnimation(.smooth(duration: 0.4)) { store.add(widget) }
        addedCount += 1
        Task {
            // Nová karta je dole; ukázat ji jde až po rozložení.
            try? await Task.sleep(for: .milliseconds(350))
            withAnimation(.smooth(duration: 0.5)) { scroll.position.scrollTo(edge: .bottom) }
        }
    }

    // MARK: - Tažení

    private var slots: [DashboardLayout.Slot] {
        store.items.map { .init(isHalf: $0.isHalf, height: tracker.heights[$0.id] ?? 0) }
    }

    private var liftedSlot: (index: Int, origin: CGPoint)? {
        guard let lift, let index = store.items.firstIndex(where: { $0.id == lift.id }) else { return nil }
        return (index, lift.origin)
    }

    /// Obrys místa, kam karta po puštění dopadne.
    @ViewBuilder
    private var dropPreview: some View {
        if let index = liftedSlot?.index {
            let frame = DashboardLayout.frames(slots, width: tracker.container.width)[index]
                .insetBy(dx: store.items[index].isHalf ? 0 : DashboardLayout.margin, dy: 0)
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(.primary.opacity(0.06))
                .strokeBorder(.primary.opacity(0.25), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
                .frame(width: frame.width, height: frame.height)
                .offset(x: frame.minX, y: frame.minY)
                .transition(.opacity)
        }
    }

    private func begin(_ item: DashboardItem, at finger: CGPoint) {
        guard let index = store.items.firstIndex(where: { $0.id == item.id }) else { return }
        let origin = DashboardLayout.frames(slots, width: tracker.container.width)[index].origin
        tracker.finger = finger
        tracker.grab = CGSize(
            width: finger.x - tracker.container.minX - origin.x,
            height: finger.y - tracker.container.minY - origin.y
        )
        withAnimation(.smooth(duration: 0.25)) {
            isEditing = true
            lift = Lift(id: item.id, origin: origin)
        }
    }

    private func updateLift() {
        guard let id = lift?.id, let index = store.items.firstIndex(where: { $0.id == id }) else { return }
        let origin = CGPoint(
            x: tracker.finger.x - tracker.container.minX - tracker.grab.width,
            y: tracker.finger.y - tracker.container.minY - tracker.grab.height
        )
        if lift?.origin != origin { lift?.origin = origin }
        let target = DashboardLayout.nearestIndex(of: index, at: origin, slots: slots, width: tracker.container.width)
        if target != index {
            withAnimation(.smooth(duration: 0.3)) { store.move(id, to: target) }
        }
    }

    private func drop() {
        guard lift != nil else { return }
        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { lift = nil }
    }

    private func step(_ item: DashboardItem, _ offset: Int) {
        guard let index = store.items.firstIndex(where: { $0.id == item.id }) else { return }
        withAnimation(.smooth(duration: 0.3)) { store.move(item.id, to: index + offset) }
    }

    /// Karta držená u horního nebo dolního okraje posouvá stránku.
    private func scrollAtEdges() async {
        while lift != nil, !Task.isCancelled {
            scroll.nudge(towards: tracker.finger.y)
            try? await Task.sleep(for: .milliseconds(16))
        }
    }
}

/// Hodnoty, které se při tažení mění pořád a samy překreslení nepotřebují.
private final class DragTracker {
    var finger: CGPoint = .zero
    /// Kde uvnitř karty ji prst drží.
    var grab: CGSize = .zero
    var container: CGRect = .zero
    var heights: [DashboardItem.ID: CGFloat] = [:]
}

// MARK: - Posun stránky

@Observable
final class DashboardScroll {
    var position = ScrollPosition()
    @ObservationIgnored fileprivate var offset: CGFloat = 0
    @ObservationIgnored fileprivate var maxOffset: CGFloat = 0
    @ObservationIgnored fileprivate var viewport: ClosedRange<CGFloat> = 0...0

    fileprivate func nudge(towards y: CGFloat) {
        let edge: CGFloat = 90
        let speed = y < viewport.lowerBound + edge
            ? (y - viewport.lowerBound - edge) / edge
            : max(y - viewport.upperBound + edge, 0) / edge
        guard speed != 0 else { return }
        let target = min(max(offset + min(max(speed, -1), 1) * 12, 0), maxOffset)
        if abs(target - offset) > 0.5 { position.scrollTo(y: target) }
    }
}

private struct DashboardScrollTracking: ViewModifier {
    @Bindable var scroll: DashboardScroll

    private struct Metrics: Equatable {
        let offset: CGFloat
        let maxOffset: CGFloat
    }

    func body(content: Content) -> some View {
        content
            .scrollPosition($scroll.position)
            .onScrollGeometryChange(for: Metrics.self) { geometry in
                Metrics(
                    offset: geometry.contentOffset.y + geometry.contentInsets.top,
                    maxOffset: max(
                        geometry.contentSize.height + geometry.contentInsets.top + geometry.contentInsets.bottom
                            - geometry.containerSize.height, 0
                    )
                )
            } action: { _, metrics in
                scroll.offset = metrics.offset
                scroll.maxOffset = metrics.maxOffset
            }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: {
                scroll.viewport = $0.minY...$0.maxY
            }
    }
}

extension View {
    func tracksDashboardScroll(_ scroll: DashboardScroll) -> some View {
        modifier(DashboardScrollTracking(scroll: scroll))
    }
}

// MARK: - Gesto a kývání

/// Podržení a tah jedním gestem. Systémové rozpoznání nechá stránku volně posouvat
/// a po podržení zruší stisk tlačítka pod prstem.
private struct DashboardLongPress: UIGestureRecognizerRepresentable {
    let duration: TimeInterval
    let canBegin: (CGPoint) -> Bool
    let onBegan: (CGPoint) -> Void
    let onMoved: (CGPoint) -> Void
    let onEnded: () -> Void

    /// Tlačítka karty čekají, jestli z doteku nebude podržení. Posunu stránky se to netýká.
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var canBegin: (CGPoint) -> Bool = { _ in true }

        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            // SwiftUI `.global` odpovídá souřadnicím okna.
            canBegin(recognizer.location(in: nil))
        }

        func gestureRecognizer(
            _ recognizer: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer
        ) -> Bool {
            !(other is UIPanGestureRecognizer)
        }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let recognizer = UILongPressGestureRecognizer()
        recognizer.delegate = context.coordinator
        context.coordinator.canBegin = canBegin
        recognizer.minimumPressDuration = duration
        return recognizer
    }

    func updateUIGestureRecognizer(_ recognizer: UILongPressGestureRecognizer, context: Context) {
        context.coordinator.canBegin = canBegin
        if recognizer.state == .possible { recognizer.minimumPressDuration = duration }
    }

    func handleUIGestureRecognizerAction(_ recognizer: UILongPressGestureRecognizer, context: Context) {
        switch recognizer.state {
        case .began: onBegan(context.converter.location(in: .global))
        case .changed: onMoved(context.converter.location(in: .global))
        case .ended, .cancelled, .failed: onEnded()
        default: break
        }
    }
}

private struct DashboardWiggle: ViewModifier {
    let isActive: Bool
    let angle: Double

    @State private var isTilted = false

    func body(content: Content) -> some View {
        content
            // Vlastní rozsah animace, jinak by se opakovalo i přesouvání karet.
            // Návrat do klidu nesmí být opakovaný, kývání by neskončilo.
            .animation(isActive && isTilted ? .easeInOut(duration: 0.14).repeatForever() : .easeOut(duration: 0.15)) {
                $0.rotationEffect(.degrees(isActive ? (isTilted ? angle : -angle) : 0))
            }
            .onChange(of: isActive, initial: true) { _, isActive in isTilted = isActive }
    }
}
