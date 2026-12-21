//
//  SplitPanel.swift
//  Skrbla
//
//  Tmavý panel, kde se kamarádi přetahují na účet. Po odeslání se smrskne do lišty.
//

import SwiftUI

extension EnvironmentValues {
    /// Otevře rozdělení transakce.
    @Entry var openSplit: ((Expense) -> Void)?
}

struct SplitPanel: View {
    let expense: Expense
    /// Panel zakrývá aplikaci. Po odeslání už zbývá jen lišta a aplikace jde zase ovládat.
    let onCover: (Bool) -> Void
    let onClosed: () -> Void

    private enum Phase { case hidden, open, sent, gone }

    private struct Shape {
        var size: CGSize
        var radius: CGFloat
        var bottom: CGFloat
    }

    @State private var phase = Phase.hidden
    @State private var engine = SplitEngine()
    @State private var picked: [ChatPerson] = []
    @State private var amounts: SplitAmounts
    /// Čí podíl se zrovna upravuje na pravítku.
    @State private var editing: String?
    @State private var dragged: ChatPerson?
    /// Zvednutý člověk se po puštění mimo účet vrací na místo.
    @State private var isReturning = false
    @State private var pressedID: String?
    @State private var trayPoints: [String: CGPoint] = [:]
    @State private var received: Set<String> = []
    @State private var isSending = false
    @State private var isPouring = false
    @State private var error: String?
    @State private var clientID = UUID().uuidString.lowercased()
    @State private var chatStore = ChatStore.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.displayScale) private var displayScale

    init(expense: Expense, onCover: @escaping (Bool) -> Void, onClosed: @escaping () -> Void) {
        self.expense = expense
        self.onCover = onCover
        self.onClosed = onClosed
        _amounts = State(initialValue: SplitAmounts(total: expense.amount))
    }

    private static let space = "split"
    private static let color = Color(hex: 0x111111)

    private var people: [ChatPerson] {
        chatStore.inbox.filter { !$0.isRequest }.map(\.other)
    }
    private var requested: Double { Double(amounts.requested) / 100 }
    private var isLocked: Bool { isSending || isPouring || phase != .open }

    var body: some View {
        GeometryReader { proxy in
            let width = min(proxy.size.width - 20, 400)
            let shape = shape(width: width, safeBottom: proxy.safeAreaInsets.bottom)
            ZStack(alignment: .bottom) {
                Color.black
                    .opacity(phase == .open ? 0.32 : 0)
                    .contentShape(Rectangle())
                    .onTapGesture(perform: close)
                    .allowsHitTesting(phase == .open)
                    .accessibilityHidden(true)

                panel(width: width)
                .frame(width: width, height: SplitLayout.height)
                // Kapky se kreslí po snímcích, bez skupiny by se při pohybu panelu opožďovaly.
                .geometryGroup()
                .blur(radius: phase == .open ? 0 : 14)
                .opacity(phase == .open ? 1 : 0)
                .allowsHitTesting(phase == .open)
                .accessibilityHidden(phase != .open)
                .frame(width: shape.size.width, height: shape.size.height, alignment: phase == .open || phase == .hidden ? .top : .center)
                .overlay { if phase == .sent || phase == .gone { toast } }
                .background(Self.color)
                .clipShape(RoundedRectangle(cornerRadius: shape.radius, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: shape.radius, style: .continuous).strokeBorder(.white.opacity(0.08))
                }
                .opacity(phase == .gone ? 0 : 1)
                .padding(.bottom, max(0, shape.bottom))
                .offset(y: max(0, -shape.bottom))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            .ignoresSafeArea()
        }
        .environment(\.colorScheme, .dark)
        .sensoryFeedback(.impact(weight: .light), trigger: dragged?.id) { _, id in id != nil }
        .sensoryFeedback(.impact(weight: .medium), trigger: picked.count)
        .sensoryFeedback(.success, trigger: phase) { _, new in new == .sent }
        .sensoryFeedback(.impact(weight: .light), trigger: received.count) { _, count in count > 0 }
        .task {
            onCover(true)
            withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.42, dampingFraction: 0.88)) { phase = .open }
            await chatStore.reload()
        }
    }

    private func shape(width: CGFloat, safeBottom: CGFloat) -> Shape {
        // Těsně nad spodní lištou, stejně jako vrácení smazané transakce.
        let toastBottom = safeBottom + 58
        switch phase {
        case .hidden: return Shape(size: CGSize(width: width, height: 150), radius: 50, bottom: -170)
        case .open: return Shape(size: CGSize(width: width, height: SplitLayout.height), radius: 50, bottom: 10)
        case .sent: return Shape(size: CGSize(width: 216, height: 54), radius: 27, bottom: toastBottom)
        case .gone: return Shape(size: CGSize(width: 176, height: 14), radius: 7, bottom: toastBottom - 26)
        }
    }

    // MARK: - Obsah

    private func panel(width: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            header
                .padding(.horizontal, 24)
                .padding(.top, 26)

            blobs(center: CGPoint(x: width / 2, y: SplitLayout.centerY))
                .allowsHitTesting(false)
                .accessibilityHidden(true)

            touchLayer
                .frame(width: width, height: SplitLayout.trayY - 105)
                .offset(y: 78)

            if editing == nil {
                tray(width: width)
                    .frame(width: width)
                    .position(x: width / 2, y: SplitLayout.trayY + 11)
                    .transition(.modifier(active: BlurFade(radius: 8, opacity: 0), identity: BlurFade(radius: 0, opacity: 1)))
            }

            if let editing {
                editor(editing)
                    .padding(.horizontal, 24)
                    .frame(width: width)
                    .position(x: width / 2, y: SplitLayout.trayY + 9)
                    .transition(.modifier(active: BlurFade(radius: 8, opacity: 0), identity: BlurFade(radius: 0, opacity: 1)))
            }

            sendButton
                .padding(.horizontal, 20)
                .frame(width: width)
                .position(x: width / 2, y: 433)

            chip.allowsHitTesting(false)
        }
        .coordinateSpace(.named(Self.space))
        .onAppear { 
            engine.isCalm = reduceMotion
            engine.start(center: CGPoint(x: width / 2, y: SplitLayout.centerY), cents: amounts.total)
        }
    }

    private var hint: String {
        if picked.isEmpty { return "Přetáhni kamarády na účet" }
        return editing == nil ? "Uprav podíl klepnutím" : "Posouvej do stran"
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Split \(SkrblaTheme.formatCurrency(expense.amount))")
                    .font(.system(size: 21, weight: .bold))
                    .foregroundStyle(.white)
                    .accessibilityAddTraits(.isHeader)
                Text(error ?? hint)
                    .font(.system(size: 14))
                    .foregroundStyle(error == nil ? AnyShapeStyle(.white.opacity(0.5)) : AnyShapeStyle(SkrblaTheme.coral))
                    .lineLimit(2)
                    .contentTransition(.opacity)
            }
            .layoutPriority(1)
            Spacer(minLength: 12)
            if !amounts.isEqual, !isSending, !isPouring {
                Button { adjust { $0.reset() } } label: {
                    Text("Rovným dílem")
                        .fixedSize()
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .frame(height: 32)
                        .background(.white.opacity(0.12), in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(SkrblaPressStyle())
                .transition(.scale(scale: 0.8).combined(with: .opacity))
            }
            Button(action: close) {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 32, height: 32)
                    .background(.white.opacity(0.12), in: Circle())
                    .padding(6)
                    .contentShape(Circle())
            }
            .buttonStyle(SkrblaPressStyle())
            .padding(-6)
            .accessibilityLabel("Zavřít")
        }
    }

    // MARK: - Kapky

    private struct FriendBlob: Identifiable {
        let person: ChatPerson
        let blob: SplitEngine.Blob
        let opacity: Double
        var id: String { person.id }
    }

    private var friendBlobs: [FriendBlob] {
        picked.compactMap { person in
            engine.blobs[person.id].map { FriendBlob(person: person, blob: $0, opacity: engine.labelOpacity(person.id)) }
        }
    }

    private func blobs(center: CGPoint) -> some View {
        TimelineView(.animation) { timeline in
            let circles = engine.frame(at: timeline.date)
            ZStack(alignment: .topLeading) {
                Rectangle()
                    .fill(.white)
                    .colorEffect(ShaderLibrary.splitBlobs(
                        .float(displayScale), .float(engine.reach), .floatArray(circles.isEmpty ? [0, 0, -1000, 0, 0, 0, 0] : circles)
                    ))
                if let me = engine.blobs[SplitEngine.me] {
                    label(radius: me.radius.value, amount: me.shownAmount) {
                        Text(expense.kind == .income ? "Zbude ti" : "Platíš")
                            .font(.system(size: max(9, me.radius.value * 0.16)))
                            .foregroundStyle(.black.opacity(0.55))
                    }
                    .opacity(engine.labelOpacity(SplitEngine.me) * dim(SplitEngine.me))
                    .position(me.point)
                }
                // Hodnoty musí jít přes data, jinak řádky `ForEach` občas zůstanou na starém snímku.
                ForEach(friendBlobs) { item in
                    let person = item.person, blob = item.blob
                    let radius = max(1, blob.radius.value)
                    Group {
                        if blob.isJoining {
                            PersonAvatar(person: person, size: radius * 1.6)
                        } else {
                            label(radius: radius, amount: blob.shownAmount) {
                                PersonAvatar(person: person, size: max(1, radius * 0.56))
                            }
                        }
                    }
                    .opacity(isPouring ? 0 : item.opacity * dim(person.id))
                    .blur(radius: isPouring ? 6 : 0)
                    .position(blob.point)
                }
            }
        }
    }

    /// Při úpravě jednoho podílu ustoupí ostatní do pozadí.
    private func dim(_ id: String) -> Double { editing == nil || editing == id ? 1 : 0.5 }

    private func label(radius: CGFloat, amount: Double, @ViewBuilder top: () -> some View) -> some View {
        VStack(spacing: radius * 0.04) {
            top()
            Text(SkrblaTheme.formatCurrency(amount))
                .font(.system(size: max(13, radius * 0.32), weight: .bold))
                .foregroundStyle(.black)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                // Bublina letí, rolující číslice by za ní zůstávaly.
                .contentTransition(.identity)
                .transaction { $0.animation = nil }
        }
        .frame(width: max(1, radius * 1.72))
    }

    /// Zvednutá fotka. Bílý kruh kolem ní kreslí shader, proto se s účtem slévá.
    @ViewBuilder
    private var chip: some View {
        if let dragged {
            TimelineView(.animation) { _ in
                if let blob = engine.blobs[SplitEngine.chip] {
                    PersonAvatar(person: dragged, size: SplitLayout.avatar)
                        .shadow(color: .black.opacity(0.35), radius: 10, y: 6)
                        .position(blob.point)
                }
            }
        }
    }

    // MARK: - Úprava podílu

    private func editor(_ id: String) -> some View {
        let person = picked.first { $0.id == id }
        return VStack(spacing: 8) {
            HStack(spacing: 14) {
                if let person { PersonAvatar(person: person, size: 24).padding(.trailing, -6).accessibilityHidden(true) }
                Text(person?.name ?? "Tvůj podíl")
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Spacer(minLength: 0)
                if let person {
                    Button("Odebrat") { change(picked.filter { $0.id != person.id }, origin: nil) }
                        .foregroundStyle(.white.opacity(0.55))
                }
                Button("Hotovo") { edit(nil) }.foregroundStyle(.white)
            }
            .font(.system(size: 14, weight: .semibold))
            .buttonStyle(SkrblaPressStyle())
            .frame(height: 26)

            SplitRuler(
                cents: amounts.cents(id), scale: SplitScale(range: amounts.range(id), equal: amounts.equal),
                label: person.map { "Podíl, \($0.name)" } ?? "Tvůj podíl"
            ) { cents in
                adjust(animated: false) { $0.set(id, to: cents) }
            }
        }
        .id(id)
    }

    /// Druhé klepnutí na stejnou kouli nebo vedle pravítko schová.
    private func edit(_ id: String?) {
        guard !isLocked, dragged == nil, !picked.isEmpty else { return }
        if let id { engine.poke(id) }
        engine.isAdjusting = id != nil && id != editing
        withAnimation(.snappy(duration: 0.28)) { editing = editing == id ? nil : id }
    }

    private var touchLayer: some View {
        Color.clear
            .contentShape(Rectangle())
            .gesture(SpatialTapGesture(coordinateSpace: .named(Self.space)).onEnded { edit(engine.blob(at: $0.location)) })
            // Každá koule zvlášť, částka se ve VoiceOveru mění přejetím nahoru a dolů.
            .accessibilityChildren {
                HStack {
                    adjustable(SplitEngine.me)
                    ForEach(picked) { person in adjustable(person.id) }
                }
            }
    }

    private func adjustable(_ id: String) -> some View {
        let cents = amounts.cents(id)
        let step = SplitScale(range: amounts.range(id), equal: amounts.equal).minor
        var name = expense.kind == .income ? "Zbude ti" : "Platíš"
        if let person = picked.first(where: { $0.id == id }) { name = "Podíl, \(person.name)" }
        return Rectangle()
            .accessibilityLabel(name)
            .accessibilityValue(SkrblaTheme.formatCurrency(Double(cents) / 100))
            .accessibilityAdjustableAction { direction in
                guard !picked.isEmpty else { return }
                adjust { $0.set(id, to: cents + (direction == .increment ? step : -step)) }
            }
    }

    private func adjust(animated: Bool = true, _ change: (inout SplitAmounts) -> Void) {
        var next = amounts
        change(&next)
        guard !isLocked, next != amounts else { return }
        engine.arrange(next, origin: nil)
        clientID = UUID().uuidString.lowercased()
        withAnimation(animated ? .snappy(duration: 0.2) : nil) {
            amounts = next
            error = nil
        }
    }

    // MARK: - Lidé

    @ViewBuilder
    private func tray(width: CGFloat) -> some View {
        if people.isEmpty {
            Group {
                if chatStore.isLoaded {
                    Text("Rozdělit jde s lidmi, se kterými si píšeš.\nNejdřív někomu napiš ve Zprávách.")
                } else if let error = chatStore.error {
                    Text(error)
                } else {
                    ProgressView()
                }
            }
            .font(.system(size: 14))
            .foregroundStyle(.white.opacity(0.5))
            .multilineTextAlignment(.center)
            .padding(.horizontal, 24)
        } else if people.count <= 4 {
            HStack(spacing: 0) { ForEach(people) { avatar($0) } }
        } else {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 0) { ForEach(people) { avatar($0) } }
            }
            .contentMargins(.horizontal, 16, for: .scrollContent)
            .scrollClipDisabled()
            .scrollDisabled(isLocked)
        }
    }

    private func avatar(_ person: ChatPerson) -> some View {
        let isPicked = picked.contains { $0.id == person.id }
        let isLifted = dragged?.id == person.id
        return VStack(spacing: 7) {
            PersonAvatar(person: person, size: SplitLayout.avatar)
                .overlay {
                    Circle()
                        .strokeBorder(.white.opacity(0.7), lineWidth: 1.5)
                        .padding(-3)
                        .opacity(pressedID == person.id && !isLifted ? 1 : 0)
                }
                .opacity(isLifted ? 0.22 : 1)
                .overlay(alignment: .bottomTrailing) {
                    if isPicked {
                        Image(systemName: "checkmark")
                            .font(.system(size: 8, weight: .black))
                            .foregroundStyle(.black)
                            .frame(width: 16, height: 16)
                            .background(.white, in: Circle())
                            .padding(2)
                            .background(Self.color, in: Circle())
                            .offset(x: 3, y: 3)
                            .transition(.scale.combined(with: .opacity))
                    }
                }
                .onGeometryChange(for: CGPoint.self) { proxy in
                    let frame = proxy.frame(in: .named(Self.space))
                    return CGPoint(x: frame.midX, y: frame.midY)
                } action: { trayPoints[person.id] = $0 }
                .scaleEffect(received.contains(person.id) ? 1.2 : 1)
            Text(person.name.split(separator: " ").first.map(String.init) ?? person.name)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.white.opacity(isLifted ? 0.15 : (isPicked ? 1 : 0.5)))
                .lineLimit(1)
        }
        .frame(width: 74)
        .contentShape(Rectangle())
        .animation(.snappy(duration: 0.2), value: pressedID)
        .animation(.snappy(duration: 0.25), value: isLifted)
        .gesture(SplitPickGesture(
            space: Self.space,
            onPress: { pressedID = $0 && !isLocked ? person.id : nil },
            onTap: { toggle(person) },
            onBegan: { lift(person, at: $0) },
            onMoved: { if dragged?.id == person.id { engine.drag(to: $0) } },
            onEnded: { drop(person, at: $0, isCompleted: $1) }
        ))
        .accessibilityElement()
        .accessibilityLabel(person.name)
        .accessibilityAddTraits(isPicked ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { toggle(person) }
    }

    // MARK: - Výběr

    private func lift(_ person: ChatPerson, at point: CGPoint) {
        guard !isLocked, dragged == nil, !picked.contains(where: { $0.id == person.id }), canAdd else { return }
        isReturning = false
        dragged = person
        engine.grab(at: trayPoints[person.id] ?? point)
        engine.drag(to: point)
    }

    private func drop(_ person: ChatPerson, at point: CGPoint, isCompleted: Bool) {
        guard dragged?.id == person.id, !isReturning else { return }
        if isCompleted, !isLocked, engine.isOverBill(point) {
            engine.releaseChip()
            dragged = nil
            change(picked + [person], origin: point)
        } else {
            isReturning = true
            engine.returnChip(to: trayPoints[person.id] ?? point)
            Task {
                try? await Task.sleep(for: .milliseconds(320))
                engine.releaseChip()
                dragged = nil
                isReturning = false
            }
        }
    }

    /// Klepnutí přidá, tažení je jen pohodlnější cesta. Kdo už na účtu je, tomu se otevře úprava.
    private func toggle(_ person: ChatPerson) {
        guard !isLocked, dragged == nil else { return }
        if picked.contains(where: { $0.id == person.id }) {
            edit(person.id)
        } else if canAdd {
            change(picked + [person], origin: trayPoints[person.id])
        }
    }

    /// Na každého musí vyjít aspoň haléř.
    private var canAdd: Bool {
        picked.count < SplitLayout.maxFriends && amounts.canAddFriend
    }

    private func change(_ people: [ChatPerson], origin: CGPoint?) {
        var next = amounts
        next.setFriends(people.map(\.id))
        engine.isAdjusting = false
        engine.arrange(next, origin: origin)
        clientID = UUID().uuidString.lowercased()
        withAnimation(.snappy(duration: 0.3)) {
            picked = people
            amounts = next
            editing = nil
            error = nil
        }
    }

    // MARK: - Odeslání

    private var sendButton: some View {
        let isReady = !picked.isEmpty
        return Button { Task { await send() } } label: {
            ZStack {
                if isReady {
                    Text("\(expense.kind == .income ? "Rozdělit" : "Požádat o") \(SkrblaTheme.formatCurrency(requested))")
                        .contentTransition(.numericText(value: requested))
                        .opacity(isSending ? 0 : 1)
                    if isSending { ProgressView().tint(.black) }
                } else {
                    Text("Přidej kamaráda")
                }
            }
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(isReady ? .black : .white.opacity(0.3))
            .frame(maxWidth: .infinity)
            .frame(height: 54)
            .background(isReady ? .white : .white.opacity(0.07), in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(SkrblaPressStyle())
        .disabled(!isReady || isLocked || dragged != nil)
    }

    private func send() async {
        guard !isLocked, !picked.isEmpty else { return }
        isSending = true
        // Kapky potečou k lidem, řada se musí vrátit.
        withAnimation(.snappy(duration: 0.25)) { editing = nil }
        do {
            try await SplitStore.shared.create(expense, shares: picked.map {
                SplitShare(person: $0, amount: Double(amounts.cents($0.id)) / 100, state: .pending)
            }, clientID: clientID)
        } catch {
            isSending = false
            withAnimation { self.error = error.localizedDescription }
            return
        }
        withAnimation(.easeOut(duration: 0.2)) {
            isSending = false
            isPouring = true
        }
        if !reduceMotion { await pour() }
        onCover(false)
        withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) { phase = .sent }
        try? await Task.sleep(for: .seconds(2))
        withAnimation(.easeIn(duration: 0.25)) { phase = .gone }
        try? await Task.sleep(for: .milliseconds(300))
        onClosed()
    }

    private func pour() async {
        // Zleva doprava, jak lidé stojí v řadě.
        let order = picked.compactMap { person in trayPoints[person.id].map { (id: person.id, target: $0) } }
            .sorted { $0.target.x < $1.target.x }
        for (item, delay) in zip(order, engine.pour(order)) {
            Task {
                try? await Task.sleep(for: .seconds(delay))
                withAnimation(.spring(response: 0.2, dampingFraction: 0.6)) { _ = received.insert(item.id) }
                try? await Task.sleep(for: .seconds(0.2))
                withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) { _ = received.remove(item.id) }
            }
        }
        try? await Task.sleep(for: .seconds(SplitEngine.pourDuration(order.count)))
    }

    private func close() {
        guard phase == .open, !isSending, !isPouring else { return }
        onCover(false)
        withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.36, dampingFraction: 0.95), completionCriteria: .logicallyComplete) {
            phase = .hidden
        } completion: {
            onClosed()
        }
    }

    private var toast: some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark")
                .font(.system(size: 12, weight: .black))
                .foregroundStyle(.white)
                .frame(width: 26, height: 26)
                .background(Color(hex: 0x4CC15A), in: Circle())
            Text(picked.count == 1 ? "Žádost odeslána" : "Žádosti odeslány")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
                .fixedSize()
        }
        .blur(radius: phase == .gone ? 6 : 0)
        .opacity(phase == .gone ? 0 : 1)
        .transition(.asymmetric(insertion: .modifier(
            active: BlurFade(radius: 10, opacity: 0), identity: BlurFade(radius: 0, opacity: 1)
        ).animation(.easeOut(duration: 0.25).delay(0.18)), removal: .opacity))
        .accessibilityElement(children: .combine)
        .onAppear { AccessibilityNotification.Announcement(picked.count == 1 ? "Žádost odeslána" : "Žádosti odeslány").post() }
    }
}

private struct BlurFade: ViewModifier {
    let radius: CGFloat
    let opacity: Double

    func body(content: Content) -> some View {
        content.blur(radius: radius).opacity(opacity)
    }
}
