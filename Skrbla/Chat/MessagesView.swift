//
//  MessagesView.swift
//  Skrbla
//
//  Zprávy: konverzace, příchozí žádosti a nová zpráva.
//

import SwiftUI

struct MessagesView: View {
    /// Otevřený chat. Drží ho menu, aby ho uměl nastavit i klepnutím na oznámení.
    @Binding var path: [ChatPerson]
    @ObservedObject private var session = ServerSession.shared
    @State private var store = ChatStore.shared

    var body: some View {
        Group {
            if session.user != nil {
                ConversationList(path: $path)
            } else {
                ConnectAccountView()
            }
        }
        .navigationTitle("Zprávy")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(for: ChatPerson.self) { person in
            ChatView(other: person, conversation: (store.inbox + store.requests).first { $0.other.id == person.id })
                .id(person.id)
        }
    }
}

/// Barva značky u horního okraje, která se dolů ztratí v pozadí.
struct MessagesBackdrop: View {
    /// V chatu je přechod jen náznakem, ať neruší bubliny.
    var isSubtle = false
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let base = SkrblaTheme.background(colorScheme)
        let colors: [UInt32] = colorScheme == .dark
            ? [0x86AE00, 0x739700, 0x456000, 0x203000, 0x0A1000]
            : [0xC6F21A, 0xCCF23C, 0xDAF37C, 0xE8F4B4, 0xF0F4DD]
        let locations: [CGFloat] = [0, 0.05, 0.12, 0.19, 0.25]
        ZStack {
            base
            LinearGradient(
                stops: zip(colors, locations).map { .init(color: Color(hex: $0), location: $1) } + [.init(color: base, location: 0.31)],
                startPoint: .top,
                endPoint: .bottom
            )
            .opacity(isSubtle ? 0.45 : 1)
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

private struct ConversationList: View {
    @Binding var path: [ChatPerson]
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.launchCoverShown) private var launchCoverShown
    @State private var store = ChatStore.shared
    @State private var box = ChatStore.Box.inbox
    @State private var isShowingNew = false
    @State private var isShowingSettings = false
    @State private var isOnScreen = false
    /// Nadpis uhne kapce, která při obnovení padá z Dynamic Islandu.
    @State private var isRefreshing = false
    @Namespace private var slider

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 8) {
                header.padding(.bottom, 6)
                if store.conversations(box).isEmpty {
                    placeholder
                } else {
                    ForEach(store.conversations(box)) { conversation in
                        Button { path = [conversation.other] } label: { ConversationRow(conversation: conversation) }
                            .buttonStyle(PressedTileStyle())
                            .onAppear {
                                if conversation.id == store.conversations(box).last?.id { Task { await store.loadMore(box) } }
                            }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 24)
            .animation(.snappy, value: store.conversations(box).map(\.id))
        }
        .scrollIndicators(.hidden)
        .scrollEdgeEffectHidden(true, for: .top)
        .collapsesTabBar()
        .islandRefresh(active: $isRefreshing) { await store.reload(replace: true) }
        .background { MessagesBackdrop() }
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbar { toolbar }
        .sheet(isPresented: $isShowingNew) {
            NewChatView { person in
                isShowingNew = false
                path = [person]
            }
            .hiddenWhenLocked()
        }
        .sheet(isPresented: $isShowingSettings) { MessagesSettingsView().hiddenWhenLocked() }
        .onAppear { isOnScreen = true }
        .onDisappear { isOnScreen = false }
        .task(id: isOnScreen && scenePhase == .active && !launchCoverShown) {
            guard isOnScreen, scenePhase == .active, !launchCoverShown else { return }
            while !Task.isCancelled {
                await store.reload()
                try? await Task.sleep(for: .seconds(5))
            }
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Image("Mascot")
                .resizable()
                .scaledToFit()
                .frame(width: 34, height: 34)
                .accessibilityHidden(true)
        }
        .sharedBackgroundVisibility(.hidden)
        ToolbarItem(placement: .principal) {
            Text("Zprávy")
                .font(.system(size: 18, weight: .bold).width(.expanded))
                .fixedSize()
                .opacity(isRefreshing ? 0 : 1)
                .scaleEffect(isRefreshing ? 0.85 : 1)
                .blur(radius: isRefreshing ? 6 : 0)
                .accessibilityAddTraits(.isHeader)
        }
        .sharedBackgroundVisibility(.hidden)
        ToolbarItem(placement: .topBarTrailing) {
            Button("Nastavení zpráv", systemImage: "ellipsis") { isShowingSettings = true }
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button("Nová zpráva", systemImage: "plus") { isShowingNew = true }
        }
    }

    // MARK: - Hlavička

    private var header: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 0) {
                Text(box == .inbox ? "Konverzace" : "Žádosti")
                    .font(.system(size: 26, weight: .black).width(.expanded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(subtitle)
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(colorScheme == .dark ? SkrblaTheme.lime : SkrblaTheme.ink.opacity(0.65))
            }
            .contentTransition(.interpolate)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            HStack(spacing: 2) {
                boxButton("Konverzace", "bubble.left.and.bubble.right.fill", .inbox, count: 0)
                boxButton("Žádosti", "tray.fill", .requests, count: store.requestCount)
            }
            .padding(4)
            .glassEffect(.regular, in: Capsule())
        }
        .padding(.horizontal, 4)
        .padding(.top, 4)
        .sensoryFeedback(.selection, trigger: box)
    }

    private var subtitle: String {
        switch box {
        case .inbox: store.unread > 0 ? "Nepřečtené: \(store.unread)" : "Všechno přečtené"
        case .requests: store.requestCount > 0 ? "Čeká na tebe: \(store.requestCount)" : "Od lidí, se kterými si nepíšeš"
        }
    }

    private func boxButton(_ title: String, _ symbol: String, _ value: ChatStore.Box, count: Int) -> some View {
        let isSelected = box == value
        return Button {
            withAnimation(.snappy) { box = value }
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(isSelected ? SkrblaTheme.ink : SkrblaTheme.text(colorScheme).opacity(0.7))
                .symbolEffect(.bounce, value: isSelected)
                .frame(width: 44, height: 44)
                .background {
                    if isSelected {
                        Circle()
                            .fill(SkrblaTheme.lime)
                            .matchedGeometryEffect(id: "box", in: slider)
                    }
                }
                .overlay(alignment: .topTrailing) {
                    if count > 0 {
                        Text(count > 99 ? "99+" : "\(count)")
                            .font(.system(size: 10, weight: .heavy))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 4)
                            .frame(minWidth: 17, minHeight: 17)
                            .background(SkrblaTheme.danger, in: Capsule())
                            .offset(x: 3, y: -3)
                    }
                }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(count > 0 ? "\(title), \(count) čeká" : title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // MARK: - Prázdné stavy

    @ViewBuilder
    private var placeholder: some View {
        if let error = store.error {
            notice("wifi.exclamationmark", "Zprávy se nenačetly", error, button: "Zkusit znovu") {
                Task { await store.reload(replace: true) }
            }
        } else if !store.isLoaded {
            ProgressView().padding(.top, 60)
        } else if box == .requests {
            notice("tray", "Žádné žádosti", "Když ti napíše někdo nový, objeví se nejdřív tady.")
        } else {
            notice(
                "bubble.left.and.bubble.right.fill", "Zatím žádné zprávy",
                "Najdi někoho podle uživatelského jména a napiš mu.", button: "Nová zpráva"
            ) { isShowingNew = true }
        }
    }

    private func notice(
        _ symbol: String, _ title: String, _ text: String, button: String? = nil, action: @escaping () -> Void = {}
    ) -> some View {
        VStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 34, weight: .semibold))
                .foregroundStyle(SkrblaTheme.positive(colorScheme))
                .accessibilityHidden(true)
            Text(title).font(.title3.weight(.bold))
            Text(text)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            if let button {
                Button(action: action) {
                    Text(button)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(SkrblaTheme.ink)
                        .padding(.horizontal, 20)
                        .frame(minHeight: 44)
                        .background(SkrblaTheme.lime, in: Capsule())
                }
                .buttonStyle(PressedTileStyle())
                .padding(.top, 6)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 32)
        .padding(.horizontal, 20)
        .homeCard()
        .padding(.top, 20)
    }
}

private struct PressedTileStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

private struct ConversationRow: View {
    let conversation: ChatConversation
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(spacing: 12) {
            PresenceAvatar(person: conversation.other, size: 52, isActive: conversation.isActive)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(conversation.other.name)
                        .font(.body.weight(conversation.isUnread ? .heavy : .semibold))
                        .lineLimit(1)
                    if conversation.isMuted {
                        Image(systemName: "bell.slash.fill")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .accessibilityLabel("Ztlumeno")
                    }
                    Spacer(minLength: 8)
                    Text(ChatDate.short(conversation.updatedAt))
                        .font(.caption.weight(.medium))
                        .foregroundStyle(conversation.isUnread ? SkrblaTheme.text(colorScheme) : .secondary)
                }
                HStack(spacing: 8) {
                    if isSuspicious {
                        Image(systemName: "exclamationmark.shield.fill")
                            .font(.subheadline)
                            .foregroundStyle(SkrblaTheme.mustard)
                            .accessibilityLabel("Podezřelá zpráva")
                    }
                    Text(conversation.isTyping ? "píše…" : preview)
                        .font(.subheadline.weight(conversation.isUnread ? .semibold : .regular))
                        .foregroundStyle(conversation.isTyping ? AnyShapeStyle(.green) : conversation.isUnread ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
                        .lineLimit(conversation.isRequest && !conversation.isOutgoingRequest ? 2 : 1)
                    Spacer(minLength: 0)
                    if conversation.isUnread {
                        Circle()
                            .fill(SkrblaTheme.primaryDeep)
                            .frame(width: 10, height: 10)
                            .accessibilityLabel("Nepřečtené")
                    }
                }
            }
        }
        .padding(12)
        .background {
            let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
            shape
                .fill(colorScheme == .dark ? Color.white.opacity(0.06) : .white.opacity(0.85))
                .overlay { shape.fill(SkrblaTheme.lime.opacity(conversation.isUnread ? 0.14 : 0)) }
        }
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private var isSuspicious: Bool {
        guard let message = conversation.lastMessage, !message.isMine, !conversation.isTyping else { return false }
        return message.caution != nil
    }

    private var preview: String {
        guard let message = conversation.lastMessage else { return "" }
        if message.isDeleted { return message.summary }
        if conversation.isOutgoingRequest { return "Žádost odeslána" }
        return (message.isMine ? "Ty: " : "") + message.summary
    }
}

struct PersonAvatar: View {
    let person: ChatPerson
    var size: CGFloat = 44

    var body: some View {
        UserAvatarView(user: LocalUser(name: person.name, email: ""), size: size, showsBorder: false, photo: person.avatarUrl)
            .accessibilityHidden(true)
    }
}

struct PersonLabel: View {
    let person: ChatPerson

    var body: some View {
        HStack(spacing: 12) {
            PersonAvatar(person: person)
            VStack(alignment: .leading, spacing: 2) {
                Text(person.name).font(.body.weight(.medium))
                Text("@\(person.username)").font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Nová zpráva

private struct NewChatView: View {
    let onSelect: (ChatPerson) -> Void

    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var session = ServerSession.shared
    @State private var query = ""
    @State private var people: [ChatPerson] = []
    @State private var searched = ""
    @State private var error: String?

    private var cleanQuery: String {
        query.trimmingCharacters(in: CharacterSet(charactersIn: "@ \n")).lowercased()
    }

    var body: some View {
        NavigationStack {
            List {
                if let username = session.user?.username {
                    Section {
                        LabeledContent("Tvoje jméno", value: "@\(username)")
                            .textSelection(.enabled)
                    } footer: {
                        Text("Podle něj tě najdou ostatní. E-mail nikdo neuvidí.")
                    }
                }
                Section {
                    ForEach(people) { person in
                        Button { onSelect(person) } label: { PersonLabel(person: person) }
                            .buttonStyle(.plain)
                    }
                    if let error {
                        Text(error).foregroundStyle(.secondary)
                    } else if people.isEmpty, !searched.isEmpty, searched == cleanQuery {
                        Text("Nikoho s takovým jménem jsme nenašli.").foregroundStyle(.secondary)
                    }
                }
            }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Uživatelské jméno, aspoň 3 znaky")
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .navigationTitle("Nová zpráva")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Zavřít") { dismiss() } }
            }
            .task(id: cleanQuery) { await search() }
        }
    }

    private func search() async {
        let query = cleanQuery
        error = nil
        guard query.count >= 3 else {
            people = []
            searched = ""
            return
        }
        try? await Task.sleep(for: .milliseconds(300))
        guard !Task.isCancelled else { return }
        do {
            let result: ChatPeople = try await session.send("GET", "chats/people", query: ["q": query])
            guard !Task.isCancelled else { return }
            people = result.people
            searched = query
        } catch is CancellationError {
            return
        } catch {
            people = []
            self.error = error.localizedDescription
        }
    }
}

// MARK: - Nastavení

private struct MessagesSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @State private var store = ChatStore.shared
    @State private var isSaving = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Ukazovat, kdy jsem aktivní", isOn: Binding(get: { store.showsActivity }, set: save))
                        .tint(SkrblaTheme.positive(colorScheme))
                        .disabled(isSaving)
                } footer: {
                    if let error {
                        Text(error).foregroundStyle(SkrblaTheme.danger)
                    } else {
                        Text("Vidí to jen lidé, se kterými si píšeš. Když to vypneš, neuvidíš to ani u nich.")
                    }
                }
                Section {
                    NavigationLink { BlockedPeopleView() } label: { Label("Zablokovaní", systemImage: "hand.raised") }
                        .foregroundStyle(.primary)
                }
            }
            .navigationTitle("Nastavení zpráv")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Zavřít") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func save(_ isShown: Bool) {
        error = nil
        isSaving = true
        Task {
            do { try await store.setShowsActivity(isShown) } catch { self.error = error.localizedDescription }
            isSaving = false
        }
    }
}

// MARK: - Zablokovaní

private struct BlockedPeopleView: View {
    @State private var people: [ChatPerson]?
    @State private var error: String?

    var body: some View {
        List(people ?? []) { person in
            HStack {
                PersonLabel(person: person)
                Button("Odblokovat") { Task { await unblock(person) } }
                    .buttonStyle(.bordered)
            }
        }
        .overlay {
            if let error {
                ContentUnavailableView("Nepovedlo se", systemImage: "wifi.exclamationmark", description: Text(error))
            } else if people == nil {
                ProgressView()
            } else if people?.isEmpty == true {
                ContentUnavailableView("Nikoho neblokuješ", systemImage: "hand.raised")
            }
        }
        .navigationTitle("Zablokovaní")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            do {
                let result: ChatPeople = try await ServerSession.shared.send("GET", "chats/blocks")
                people = result.people
            } catch is CancellationError {
            } catch {
                self.error = error.localizedDescription
            }
        }
    }

    private func unblock(_ person: ChatPerson) async {
        do {
            let _: ServerSession.Empty = try await ServerSession.shared.send("DELETE", "chats/blocks/\(person.id)")
            people?.removeAll { $0.id == person.id }
            await ChatStore.shared.reload(replace: true)
        } catch {
            self.error = error.localizedDescription
        }
    }
}

// MARK: - Účet na serveru

/// Kdo je v aplikaci jako host, potřebuje pro zprávy účet na serveru.
private struct ConnectAccountView: View {
    @EnvironmentObject private var authState: AuthState
    @State private var email = ""
    @State private var password = ""
    @State private var isLoading = false
    @State private var error: String?
    @State private var isRegistering = false

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Image(systemName: "bubble.left.and.bubble.right.fill")
                    .font(.system(size: 44))
                    .foregroundStyle(SkrblaTheme.primaryDeep)
                    .padding(.top, 24)
                Text("Zprávy potřebují účet Skrbla")
                    .font(.title2.weight(.bold))
                    .multilineTextAlignment(.center)
                Text("Přihlas se, ať tě ostatní najdou. Výdaje a rozpočet zůstanou jen v telefonu.")
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.bottom, 8)

                if let approval = authState.approval {
                    ApprovalWaitView(approval: approval)
                } else {
                    signIn
                }
            }
            .padding(.horizontal, 24)
            .frame(maxWidth: 440)
            .frame(maxWidth: .infinity)
        }
        .background { MessagesBackdrop() }
        .toolbarBackground(.hidden, for: .navigationBar)
        .scrollDismissesKeyboard(.interactively)
        .disabled(authState.isBusy || isLoading)
        .onAppear { authState.authError = nil }
        .sheet(isPresented: $isRegistering) {
            RegisterView(connectsOnly: true).hiddenWhenLocked()
        }
    }

    @ViewBuilder
    private var signIn: some View {
        AuthProviderButtons()
        if let authError = authState.authError { SkrblaFailureNote(message: authError) }
        SkrblaOrDivider(title: "nebo e-mailem")

        TextField("E-mail", text: $email)
            .textContentType(.username)
            .keyboardType(.emailAddress)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .skrblaField()
        SkrblaPasswordField(title: "Heslo", text: $password)
        if let error { SkrblaFailureNote(message: error) }
        SkrblaPrimaryButton(
            title: "Přihlásit se",
            busy: isLoading,
            enabled: !isLoading && !email.isEmpty && !password.isEmpty
        ) {
            isLoading = true
            Task {
                error = await authState.logIn(email: email, password: password)
                isLoading = false
            }
        }
        Button("Vytvořit účet") { isRegistering = true }
            .font(.headline)
            .foregroundStyle(SkrblaTheme.primaryDeep)
            .frame(minHeight: 44)
    }
}
