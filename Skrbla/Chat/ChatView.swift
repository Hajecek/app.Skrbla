//
//  ChatView.swift
//  Skrbla
//
//  Chat s jedním člověkem.
//

import SwiftUI

struct ChatView: View {
    @State private var model: ChatModel
    @State private var position = ScrollPosition(edge: .bottom)
    @State private var isAtBottom = true
    @State private var isPastEnd = false
    @State private var scrollPhase = ScrollPhase.idle
    @State private var isOlderVisible = false
    @State private var isReadyForOlder = false
    @State private var isOnScreen = false
    @State private var viewing: ChatModel.Item?
    /// Zpráva, na kterou se právě skočilo z citace.
    @State private var highlightedID: String?
    @State private var deleting: ChatModel.Item?
    @State private var reporting: Report?
    @State private var isConfirmingHide = false
    @State private var isConfirmingBlock = false
    @State private var isReported = false
    @State private var isSaiInfoShown = false
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.launchCoverShown) private var launchCoverShown
    @Environment(\.dismiss) private var dismiss

    /// Nahlášení celé konverzace, nebo jedné zprávy.
    private struct Report {
        var message: ChatModel.Item?
    }

    private struct BottomState: Equatable {
        var isAtBottom: Bool
        var inset: CGFloat
        /// Seznam je odjetý za svůj konec a dole je prázdno.
        var isPastEnd: Bool
    }

    init(other: ChatPerson, conversation: ChatConversation? = nil) {
        _model = State(initialValue: ChatModel(other: other, conversation: conversation))
    }

    /// Zamčený nebo schovaný chat se neptá na zprávy a neoznačuje je za přečtené.
    private var isActive: Bool { isOnScreen && scenePhase == .active && !launchCoverShown }

    var body: some View {
        dialogs(lifecycle(messages))
            .safeAreaInset(edge: .bottom, spacing: 0) { bottomBar }
            .background { MessagesBackdrop(isSubtle: true) }
            .navigationTitle(model.other.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden, for: .tabBar)
            .toolbar {
                ToolbarItem(placement: .principal) { header }
                ToolbarItem(placement: .topBarTrailing) { menu }
            }
            .fullScreenCover(item: $viewing) { ChatMediaViewer(item: $0).hiddenWhenLocked() }
            .sheet(isPresented: $isSaiInfoShown) { SaiInfoSheet().hiddenWhenLocked() }
    }

    // MARK: - Zprávy

    private var messages: some View {
        ScrollView {
            LazyVStack(spacing: 4) {
                if model.hasMore {
                    ProgressView()
                        .padding(8)
                        .onAppear {
                            isOlderVisible = true
                            loadOlder()
                        }
                        .onDisappear { isOlderVisible = false }
                }
                if !model.isLoaded {
                    loading
                } else if model.items.isEmpty, !model.isClosed {
                    intro
                }
                ForEach(Array(model.items.enumerated()), id: \.element.id) { index, item in
                    let previous = index > 0 ? model.items[index - 1].message : nil
                    let next = index + 1 < model.items.count ? model.items[index + 1].message : nil
                    let separator = ChatDate.separator(before: item.message.createdAt, previous: previous?.createdAt)
                    // Fotka je jen u poslední zprávy z řady.
                    let isLastInRow = next?.isMine != item.message.isMine
                        || ChatDate.separator(before: next?.createdAt ?? item.message.createdAt, previous: item.message.createdAt) != nil
                    VStack(spacing: 4) {
                        if let separator {
                            Text(separator)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.secondary)
                                .padding(.top, 14)
                                .padding(.bottom, 6)
                                .accessibilityAddTraits(.isHeader)
                        }
                        row(item, delivery: model.delivery(of: item), showsAvatar: isLastInRow)
                            .padding(.top, separator == nil && previous?.isMine != item.message.isMine ? 6 : 0)
                    }
                }
                if model.conversation?.isTyping == true {
                    TypingBubble(person: model.other)
                        .padding(.top, 4)
                        .transition(.scale(scale: 0.6, anchor: .bottomLeading).combined(with: .opacity))
                }
            }
            .animation(.snappy, value: model.conversation?.isTyping)
            // Okraje patří dovnitř cíle posouvání, jinak se obsah při posunu na konec posune i do strany.
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .scrollTargetLayout()
        }
        .scrollPosition($position)
        .defaultScrollAnchor(.bottom, for: .initialOffset)
        .scrollDismissesKeyboard(.interactively)
        .onScrollGeometryChange(for: BottomState.self) { geometry in
            let end = geometry.contentSize.height + geometry.contentInsets.bottom
            let isScrollable = end + geometry.contentInsets.top > geometry.containerSize.height
            return BottomState(
                isAtBottom: geometry.visibleRect.maxY >= end - 60,
                inset: geometry.contentInsets.bottom,
                isPastEnd: isScrollable && geometry.visibleRect.maxY > end + 1
            )
        } action: { old, new in
            // Klávesnice nebo vyšší pole: kdo byl dole, dole zůstane.
            if new.inset != old.inset {
                if isAtBottom { position.scrollTo(edge: .bottom) }
            } else {
                isAtBottom = new.isAtBottom
            }
            isPastEnd = new.isPastEnd
            // Zmizel panel žádosti nebo se obsah zkrátil, bez srovnání by dole zůstala mezera.
            if new.isPastEnd, scrollPhase == .idle { position.scrollTo(edge: .bottom) }
        }
        .onScrollPhaseChange { _, phase in
            scrollPhase = phase
            if phase == .idle, isPastEnd { position.scrollTo(edge: .bottom) }
        }
        .onChange(of: model.items.last?.id) {
            // Cizí zpráva neruší čtení historie, moje vždy sjede dolů.
            guard isAtBottom || model.items.last?.message.isMine == true else { return }
            withAnimation(isReadyForOlder ? .snappy : nil) { position.scrollTo(edge: .bottom) }
        }
        .onChange(of: model.conversation?.isTyping) {
            if isAtBottom { withAnimation(.snappy) { position.scrollTo(edge: .bottom) } }
        }
    }

    private func lifecycle(_ content: some View) -> some View {
        content
            .onAppear {
                isOnScreen = true
                ChatStore.shared.visiblePersonID = model.other.id
            }
            .onDisappear {
                isOnScreen = false
                // Při přechodu do jiného chatu už tu může být ten nový.
                if ChatStore.shared.visiblePersonID == model.other.id { ChatStore.shared.visiblePersonID = nil }
            }
            .task(id: isActive) {
                guard isActive else { return }
                if !model.isLoaded {
                    await model.load()
                    position.scrollTo(edge: .bottom)
                } else {
                    await model.poll()
                }
                // Než se rozloží konec chatu, je horní ukazatel na chvíli vidět.
                try? await Task.sleep(for: .milliseconds(400))
                guard !Task.isCancelled else { return }
                isReadyForOlder = true
                loadOlder()
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(2))
                    guard !Task.isCancelled else { return }
                    await model.poll()
                }
            }
    }

    private func loadOlder() {
        guard isReadyForOlder, isOlderVisible else { return }
        let first = model.items.first?.id
        Task {
            guard await model.loadOlder(), let first else { return }
            // Starší zprávy přibudou nahoře, čtená zpráva zůstane na místě.
            position.scrollTo(id: first, anchor: .top)
        }
    }

    @ViewBuilder
    private var loading: some View {
        if let error = model.loadError {
            VStack(spacing: 12) {
                Text(error).foregroundStyle(.secondary).multilineTextAlignment(.center)
                Button("Zkusit znovu") { Task { await model.load() } }
            }
            .padding(.top, 80)
        } else {
            ProgressView().padding(.top, 80)
        }
    }

    private var intro: some View {
        VStack(spacing: 8) {
            PersonAvatar(person: model.other, size: 84)
            Text(model.other.name).font(.title3.weight(.bold))
            if model.refusal == nil {
                Text("První zpráva přijde jako žádost. Psát si budete, až ji druhý přijme.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Button("SAI tu hlídá podvody a sprosťárny", systemImage: "shield.lefthalf.filled") { isSaiInfoShown = true }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .buttonStyle(.plain)
                    .frame(minHeight: 44)
            }
        }
        .padding(.top, 60)
        .padding(.horizontal, 32)
        .frame(maxWidth: .infinity)
    }

    private func row(_ item: ChatModel.Item, delivery: ChatModel.Delivery?, showsAvatar: Bool) -> some View {
        let isMine = item.message.isMine
        return VStack(alignment: isMine ? .trailing : .leading, spacing: 3) {
            HStack(alignment: .bottom, spacing: 8) {
                if !isMine {
                    PersonAvatar(person: model.other, size: 28)
                        .opacity(showsAvatar ? 1 : 0)
                }
                ChatBubble(item: item, otherName: model.other.name, isHighlighted: highlightedID == item.id) {
                    viewing = item
                } onOpenQuote: { id in
                    Task { await jump(to: id) }
                } onAnswerSplit: { accepts in
                    await model.answerSplit(item, accepts: accepts)
                }
                .contextMenu { actions(item) }
                .accessibilityHint(delivery?.title ?? "")
                .modifier(BubbleSwipe(isMine: isMine, canReply: canReply(item), delivery: delivery, progress: item.progress) {
                    model.replyingTo = item.message
                })
            }
            if let caution = item.message.caution {
                SaiCautionNote(caution: caution, onReport: isMine ? nil : { reporting = Report(message: item) })
                    .padding(.leading, isMine ? 0 : 36)
            }
            if item.isChecking { SaiCheckingNote() }
            if let refusal = item.refusal {
                SaiRefusalNote(reason: refusal, onEdit: item.message.body.isEmpty ? nil : { model.edit(item) }) { model.discard(item) }
            } else if item.status == .failed {
                Button("Neodesláno. Zkusit znovu", systemImage: "exclamationmark.circle.fill") {
                    Task { await model.retry(item) }
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(SkrblaTheme.danger)
                .frame(minHeight: 32)
            }
        }
        .animation(.snappy, value: item.isChecking)
        .frame(maxWidth: .infinity, alignment: isMine ? .trailing : .leading)
        .padding(isMine ? .leading : .trailing, isMine ? 56 : 40)
    }

    private func canReply(_ item: ChatModel.Item) -> Bool {
        item.status == .sent && !item.message.isDeleted && model.refusal == nil && !model.isClosed
    }

    private func jump(to messageID: String) async {
        guard let id = await model.reveal(messageID) else { return }
        // Dočtené starší zprávy se musí nejdřív rozložit.
        try? await Task.sleep(for: .milliseconds(50))
        withAnimation(.snappy) {
            position.scrollTo(id: id, anchor: .center)
            highlightedID = id
        }
        try? await Task.sleep(for: .seconds(1.4))
        if highlightedID == id { withAnimation(.easeOut) { highlightedID = nil } }
    }

    @ViewBuilder
    private func actions(_ item: ChatModel.Item) -> some View {
        if !item.message.isDeleted {
            if canReply(item) {
                Button("Odpovědět", systemImage: "arrowshape.turn.up.left") { model.replyingTo = item.message }
            }
            if !item.message.body.isEmpty, item.message.split == nil {
                Button("Kopírovat", systemImage: "doc.on.doc") { UIPasteboard.general.string = item.message.body }
            }
            if item.status == .failed {
                Button("Zahodit", systemImage: "trash", role: .destructive) { model.discard(item) }
            } else if item.status == .sent, item.message.isMine {
                Button("Smazat pro oba", systemImage: "trash", role: .destructive) { deleting = item }
            } else if !item.message.isMine {
                Button("Nahlásit", systemImage: "flag") { reporting = Report(message: item) }
            }
        }
    }

    // MARK: - Hlavička

    private var header: some View {
        HStack(spacing: 8) {
            PresenceAvatar(person: model.other, size: 30, isActive: model.conversation?.isActive == true)
            VStack(alignment: .leading, spacing: 0) {
                Text(model.other.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                PresenceLabel(person: model.other, conversation: model.conversation)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var menu: some View {
        Menu("Další možnosti", systemImage: "ellipsis") {
            if let conversation = model.conversation {
                Button(conversation.isMuted ? "Zrušit ztlumení" : "Ztlumit", systemImage: conversation.isMuted ? "bell" : "bell.slash") {
                    Task { await model.setMuted(!conversation.isMuted) }
                }
                Button("Nahlásit", systemImage: "flag") { reporting = Report() }
            }
            Button("Co hlídá SAI", systemImage: "shield.lefthalf.filled") { isSaiInfoShown = true }
            Button("Zablokovat", systemImage: "hand.raised", role: .destructive) { isConfirmingBlock = true }
            if model.conversation != nil {
                Button("Smazat konverzaci", systemImage: "trash", role: .destructive) { isConfirmingHide = true }
            }
        }
    }

    // MARK: - Spodní lišta

    @ViewBuilder
    private var bottomBar: some View {
        VStack(spacing: 8) {
            if let error = model.sendError {
                Text(error)
                    .font(.footnote)
                    .foregroundStyle(SkrblaTheme.danger)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 8)
            }
            if model.isClosed {
                note("Konverzace už není dostupná.")
            } else if let refusal = model.refusal {
                note(refusal)
            } else if model.isIncomingRequest {
                requestBar
                ChatComposer(model: model)
            } else {
                ChatComposer(model: model)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
            .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private var requestBar: some View {
        VStack(spacing: 10) {
            Text("\(model.other.name) ti chce psát. Přijmeš žádost i tím, že odpovíš.")
                .font(.subheadline)
                .multilineTextAlignment(.center)
            HStack(spacing: 8) {
                Button("Zablokovat", role: .destructive) { isConfirmingBlock = true }
                    .buttonStyle(.bordered)
                Button("Smazat") { hide() }
                    .buttonStyle(.bordered)
                Button("Přijmout") { Task { await model.accept() } }
                    .buttonStyle(.borderedProminent)
                    .tint(SkrblaTheme.lime)
                    .foregroundStyle(SkrblaTheme.ink)
            }
            .lineLimit(1)
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    // MARK: - Potvrzení

    private func dialogs(_ content: some View) -> some View {
        content
            .alert("Smazat zprávu pro oba?", isPresented: isPresent($deleting), presenting: deleting) { item in
                Button("Smazat", role: .destructive) { Task { await model.delete(item) } }
                Button("Zrušit", role: .cancel) {}
            }
            .alert("Smazat konverzaci?", isPresented: $isConfirmingHide) {
                Button("Smazat", role: .destructive) { hide() }
                Button("Zrušit", role: .cancel) {}
            } message: {
                Text("Zmizí jen u tebe. Když ti druhý znovu napíše, starší zprávy už neuvidíš.")
            }
            .alert("Zablokovat \(model.other.name)?", isPresented: $isConfirmingBlock) {
                Button("Zablokovat", role: .destructive) { Task { if await model.block() { dismiss() } } }
                Button("Zrušit", role: .cancel) {}
            } message: {
                Text("Nebudete si moct psát a konverzace zmizí oběma. Odblokuješ v nabídce u Zpráv.")
            }
            .confirmationDialog("Proč to hlásíš?", isPresented: isPresent($reporting), titleVisibility: .visible, presenting: reporting) { report in
                ForEach(ChatReportReason.allCases) { reason in
                    Button(reason.title) {
                        Task { isReported = await model.report(reason, message: report.message) }
                    }
                }
            }
            .alert("Díky, nahlášení máme", isPresented: $isReported) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Jestli už od tohohle účtu nechceš zprávy, můžeš ho i zablokovat.")
            }
            .alert("Nepovedlo se", isPresented: isPresent($model.actionError)) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(model.actionError ?? "")
            }
    }

    private func hide() {
        Task { if await model.hide() { dismiss() } }
    }

    private func isPresent<T>(_ value: Binding<T?>) -> Binding<Bool> {
        Binding(get: { value.wrappedValue != nil }, set: { if !$0 { value.wrappedValue = nil } })
    }
}
