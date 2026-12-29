//
//  HomeView.swift
//  Skrbla
//
//  Domovská obrazovka: připnutá skleněná hlavička, zůstatek uprostřed,
//  rychlé akce, transakce a přehledové karty.
//

import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var authState: AuthState
    @EnvironmentObject private var financeStore: FinanceStore
    @Environment(\.openAddSheet) private var openAddSheet
    @Environment(\.openHomeOverlay) private var openHomeOverlay
    @Environment(\.openExpense) private var openExpense
    @Environment(\.isSearchFieldActive) private var isSearchFieldActive
    @Environment(\.selectAppTab) private var selectAppTab
    @Environment(\.openSubscriptions) private var openSubscriptions
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.launchCoverShown) private var launchCoverShown
    @Environment(\.sessionUnlocked) private var sessionUnlocked

    @AppStorage("home.hideBalances") private var hideBalances = false
    @State private var selectedPocket: Int? = 0
    @State private var selectedFeature: Int? = 0
    @State private var isShowingSettings = false
    @State private var isShowingTransactions = false
    /// 1 nahoře, 0 po odscrollování; podle toho mizí vlny na pozadí.
    @State private var backgroundVisibility: CGFloat = 1
    @State private var pull = HomePull()
    @State private var isEditingDashboard = false
    @State private var isShowingWidgetCatalog = false
    @State private var dashboardScroll = DashboardScroll()

    /// Co je pod zbývající částkou: podle plánu z webu kolik je to na den, jinak z jak velkého rozpočtu.
    private func budgetDetail(_ finance: DashboardFinance) -> String {
        if finance.awaitsPayday { return "Přišla výplata? Potvrď ji na webu" }
        if finance.webPlan != nil, let daily = finance.safeDaily {
            return finance.remainingBudget < 0
                ? "Chybí na platby a spoření"
                : "\(money(daily)) na den \(finance.deadline)"
        }
        return finance.budget.map { "Zbývá z \(money($0))" } ?? "Rozpočet není nastavený"
    }

    private var pockets: [HomePocket] {
        let finance = DashboardFinance(store: financeStore)
        var pockets = [
            HomePocket(
                name: "Hlavní",
                // Přečerpaný měsíční rozpočet končí na nule, plán řekne, kolik chybí.
                amount: finance.awaitsPayday ? nil
                    : finance.webPlan == nil ? max(finance.remainingBudget, 0) : finance.remainingBudget,
                detail: budgetDetail(finance),
                systemImage: "building.columns.fill"
            ),
            HomePocket(
                name: "Výdaje",
                amount: financeStore.thisMonthSpent,
                detail: "Utraceno tento měsíc",
                systemImage: "arrow.up.right"
            ),
            HomePocket(
                name: "Předplatné",
                amount: financeStore.monthlySubscriptionsCost,
                detail: "Platby za měsíc",
                systemImage: "repeat"
            )
        ]
        // Kapsička, do které padají drobné z výdajů. S vypnutým spořením tu není.
        if let pocket = financeStore.saving?.pocket {
            pockets.append(HomePocket(
                name: pocket.name,
                amount: pocket.saved,
                detail: "Našetřeno z \(money(pocket.target))",
                systemImage: pocket.systemImage
            ))
        }
        return pockets
    }

    var body: some View {
        NavigationStack {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 0) {
                    balancePager
                        .padding(.top, 70)
                        .pullShift(pull, ratio: -0.35)
                        .revealsOnUnlock(1)
                    accountsPill
                        .padding(.top, 58)
                        .pullShift(pull, ratio: -0.35)
                        .revealsOnUnlock(2)
                    quickActions
                        .padding(.top, 27)

                    dashboard
                        .padding(.top, 28)
                        .revealsOnUnlock(4)
                }
            }
            .tracksDashboardScroll(dashboardScroll)
            .onScrollGeometryChange(for: CGFloat.self) { geometry in
                let offset = geometry.contentOffset.y + geometry.contentInsets.top
                return min(max(1 - offset / 320, 0), 1)
            } action: { _, visibility in
                backgroundVisibility = visibility
            }
            .onScrollGeometryChange(for: CGFloat.self) { geometry in
                max(0, -(geometry.contentOffset.y + geometry.contentInsets.top))
            } action: { _, distance in
                pull.distance = distance
                if distance == 0 { pull.isHandedOver = false }
            }
            .onScrollPhaseChange { old, new in
                // Rozhoduje až puštění prstu, do té doby jde tah vrátit.
                if old == .interacting, new != .interacting, pull.isArmed {
                    pull.isHandedOver = !reduceMotion
                    openHomeOverlay?(.assistant)
                }
            }
            .scrollEdgeEffectStyle(.soft, for: .top)
            .collapsesTabBar()
            .safeAreaBar(edge: .top) { topBar.pullShift(pull, ratio: 0.5).revealsOnUnlock(0) }
            .background(alignment: .top) { PullHint(pull: pull) }
            .background { pageBackground }
            .toolbarVisibility(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: $isShowingSettings) { SettingsView() }
            .navigationDestination(isPresented: $isShowingTransactions) { TransactionsView() }
            .enablesEdgeSwipeBack()
        }
    }

    // MARK: - Hlavička

    private var topBar: some View {
        header
            .opacity(isEditingDashboard ? 0 : 1)
            .allowsHitTesting(!isEditingDashboard)
            .accessibilityHidden(isEditingDashboard)
            .overlay {
                if isEditingDashboard { editingBar.transition(.opacity) }
            }
    }

    private var editingBar: some View {
        HStack {
            GlassIconButton(systemImage: "plus", label: "Přidat widget") { isShowingWidgetCatalog = true }
            Spacer()
            Button {
                withAnimation(.smooth(duration: 0.3)) { isEditingDashboard = false }
            } label: {
                Text("Hotovo")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 18)
                    .frame(height: 44)
                    .glassEffect(.regular.interactive(), in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 4)
    }

    private var header: some View {
        HStack(spacing: HomeHeader.spacing) {
            Button {
                openHomeOverlay?(.profile)
            } label: {
                UserAvatarView(user: authState.currentUser, size: HomeHeader.avatarSize, showsBorder: false)
            }
            .buttonStyle(AvatarPressStyle())
            .accessibilityLabel("Profil")

            Button {
                openHomeOverlay?(.search)
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 19, weight: .semibold))
                    Text("Vyhledat")
                        .font(.subheadline)
                    Spacer(minLength: 0)
                }
                .foregroundStyle(.primary)
                // Nápis má zrovna roztažené vyhledávací pole, jinak by byl vidět dvakrát.
                .opacity(isSearchFieldActive.wrappedValue ? 0 : 1)
                .padding(.horizontal, 13)
                .frame(height: 44)
                .glassEffect(.regular.interactive(), in: Capsule())
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Vyhledat")
            .accessibilityAction(named: "Zeptat se Skrbly") { openHomeOverlay?(.assistant) }
            .task(id: launchCoverShown) {
                // Vytvoření stránky na chvíli zastaví hlavní vlákno. Pod úvodní obrazovkou
                // by trefilo poskok maskota, proto až po ní a po rozběhnutí domovské obrazovky.
                guard !launchCoverShown else { return }
                try? await Task.sleep(for: .seconds(1))
                if !Task.isCancelled { MascotPage.preload() }
            }

            GlassIconButton(systemImage: "chart.bar.fill", label: "Analýzy") {
                openHomeOverlay?(.analytics)
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 4)
    }

    // MARK: - Zůstatek

    private var balancePager: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: 0) {
                ForEach(Array(pockets.enumerated()), id: \.offset) { index, pocket in
                    balancePage(pocket)
                        .containerRelativeFrame(.horizontal)
                        .id(index)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $selectedPocket)
        .frame(height: 108)
        .sensoryFeedback(.selection, trigger: selectedPocket)
        .onChange(of: pockets.count) { _, count in
            if selectedPocket ?? 0 >= count { selectedPocket = 0 }
        }
    }

    private func balancePage(_ pocket: HomePocket) -> some View {
        VStack(spacing: 2) {
            Text("\(pocket.name) · CZK")
                .font(.subheadline)
                .lineLimit(1)
            balanceText(pocket.amount)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .amountRevealsOnUnlock(1)
            Label(pocket.detail, systemImage: pocket.systemImage)
                .font(.subheadline)
                .labelIconToTitleSpacing(9)
                .lineLimit(1)
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    /// Celé koruny velké, haléře a měna malé.
    private func balanceText(_ amount: Double?) -> Text {
        let large = Font.system(size: 54, weight: .bold, design: .rounded)
        guard let amount else { return Text("–").font(large) }
        guard !hideBalances else { return Text("••••").font(large) }

        let parts = SkrblaTheme.splitAmount(amount)
        let whole = Text(parts.whole).font(large)
        let rest = Text("\(parts.fraction)\u{00A0}Kč").font(.system(size: 30, weight: .semibold, design: .rounded))
        return Text("\(whole)\(rest)")
    }

    private var accountsPill: some View {
        Menu {
            ForEach(Array(pockets.enumerated()), id: \.offset) { index, pocket in
                Button {
                    withAnimation { selectedPocket = index }
                } label: {
                    Label(pocket.name, systemImage: pocket.systemImage)
                }
            }
            Divider()
            Button("Upravit rozpočet", systemImage: "slider.horizontal.3") {
                isShowingSettings = true
            }
        } label: {
            Text("Účty")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.primary)
                .padding(.horizontal, 16)
                .frame(height: 40)
                .glassEffect(.regular.interactive(), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Rychlé akce

    private var quickActions: some View {
        HStack(alignment: .top, spacing: 0) {
            quickAction("Přidat", "plus") { openAddSheet?(.expense) }
                .revealsOnUnlock(3)
            quickAction("Historie", "clock.fill") { selectAppTab?(.history) }
                .revealsOnUnlock(4)
            quickAction("Analýzy", "chart.bar.fill") { openHomeOverlay?(.analytics) }
                .revealsOnUnlock(5)

            // Popisek je mimo menu, jinak by systém roztáhl sklo i přes něj.
            VStack(spacing: 10) {
                Menu {
                    Button("Přidat příjem", systemImage: ExpenseKind.income.systemImage) { openAddSheet?(.income) }
                    Divider()
                    Button(
                        hideBalances ? "Zobrazit částky" : "Skrýt částky",
                        systemImage: hideBalances ? "eye" : "eye.slash"
                    ) {
                        hideBalances.toggle()
                    }
                    Button("Nastavení", systemImage: "gearshape") { isShowingSettings = true }
                } label: {
                    quickActionIcon("ellipsis")
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Další")

                quickActionTitle("Další")
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity)
            .revealsOnUnlock(6)
        }
        .padding(.horizontal, 16)
    }

    private func quickAction(_ title: String, _ systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 10) {
                quickActionIcon(systemImage)
                quickActionTitle(title)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        // Na stisk reaguje samo sklo.
        .buttonStyle(.plain)
    }

    private func quickActionIcon(_ systemImage: String) -> some View {
        Image(systemName: systemImage)
            .font(.system(size: 22, weight: .semibold))
            .foregroundStyle(.primary)
            .frame(width: 60, height: 60)
            .glassEffect(.regular.interactive(), in: Circle())
            .contentShape(Circle())
    }

    private func quickActionTitle(_ title: String) -> some View {
        Text(title)
            .font(.system(.footnote, design: .rounded, weight: .semibold))
            .foregroundStyle(.primary)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
    }

    // MARK: - Karty a widgety

    private var dashboard: some View {
        let user = authState.currentUser?.owner ?? ""
        return HomeDashboard(
            user: user, financeStore: financeStore,
            isEditing: $isEditingDashboard, isShowingCatalog: $isShowingWidgetCatalog,
            hideBalances: hideBalances, scroll: dashboardScroll,
            openSettings: { isShowingSettings = true }
        ) { block in
            switch block {
            case .transactions: transactionsCard
            case .features: featureCarousel
            case .month: monthCard
            }
        }
        .id(user)
    }

    // MARK: - Transakce

    private var transactionsCard: some View {
        VStack(spacing: 0) {
            if financeStore.recentExpenses.isEmpty, !financeStore.expenses.isEmpty {
                VStack(spacing: 6) {
                    Text("Všechny transakce jsou skryté")
                        .font(.body.weight(.medium))
                    Text("V Historii je najdeš a vrátíš na Domů.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Button("Zobrazit vše") { isShowingTransactions = true }
                        .font(.body.weight(.medium))
                        .buttonStyle(.plain)
                        .padding(.top, 14)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 28)
            } else if financeStore.recentExpenses.isEmpty {
                VStack(spacing: 6) {
                    Text("Zatím žádné transakce")
                        .font(.body.weight(.medium))
                    Text("Přidej první výdaj nebo příjem.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Button("Přidat první") { openAddSheet?(.expense) }
                        .font(.body.weight(.medium))
                        .buttonStyle(.plain)
                        .padding(.top, 14)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 28)
            } else {
                ForEach(Array(financeStore.recentExpenses.prefix(5).enumerated()), id: \.element.id) { index, expense in
                    Button {
                        openExpense?(expense)
                    } label: {
                        ExpenseRowView(expense: expense, isAmountHidden: hideBalances, unlockOrder: 5 + index)
                            .padding(16)
                    }
                    .buttonStyle(ExpenseRowPressStyle())
                    .expenseRowActions(expense, isAmountHidden: hideBalances) { openExpense?(expense) }
                    .revealsOnUnlock(5 + index, distance: 28)
                }

                Button {
                    isShowingTransactions = true
                } label: {
                    Text("Zobrazit vše")
                        .font(.body.weight(.medium))
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .homeCard()
        .padding(.horizontal, 16)
    }

    // MARK: - Velké karty

    private var featureCarousel: some View {
        VStack(spacing: 14) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    FeatureCard(
                        title: "Měj předplatné\npod kontrolou",
                        detail: "Všechny pravidelné platby na jednom místě.",
                        buttonTitle: "Otevřít předplatné",
                        systemImage: "repeat",
                        colors: [Color(hex: 0x5B2A9E), Color(hex: 0x1B1030)]
                    ) {
                        openSubscriptions?()
                    }
                    .containerRelativeFrame(.horizontal)
                    .id(0)

                    FeatureCard(
                        title: "Podívej se, kam\nodcházejí peníze",
                        detail: "Výdaje a příjmy podle kategorií.",
                        buttonTitle: "Otevřít analýzy",
                        systemImage: "chart.bar.fill",
                        colors: [Color(hex: 0x1F5F78), Color(hex: 0x0C1B2A)]
                    ) {
                        openHomeOverlay?(.analytics)
                    }
                    .containerRelativeFrame(.horizontal)
                    .id(1)
                }
                .scrollTargetLayout()
            }
            .contentMargins(.horizontal, 16, for: .scrollContent)
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition(id: $selectedFeature)

            PageDots(count: 2, current: selectedFeature ?? 0)
        }
    }

    // MARK: - Souhrn měsíce

    private var monthCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                openHomeOverlay?(.analytics)
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 12) {
                        Text("Tento měsíc")
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                    }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    Text(money(financeStore.thisMonthIncome - financeStore.thisMonthSpent))
                        .font(.system(size: 32, weight: .bold, design: .rounded))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .contentShape(Rectangle())
            }

            Button {
                selectAppTab?(.history)
            } label: {
                monthRow("Příjmy", "arrow.down.left", Color(hex: 0x5F93FF), value: financeStore.thisMonthIncome)
            }
            Button {
                selectAppTab?(.history)
            } label: {
                monthRow("Výdaje", "arrow.up.right", Color(hex: 0xB44CF0), value: financeStore.thisMonthSpent)
            }
            Button {
                openSubscriptions?()
            } label: {
                monthRow(
                    "Předplatné", "repeat", Color(hex: 0xFF6D33),
                    detail: "\(financeStore.activeSubscriptions.count) aktivních",
                    value: financeStore.monthlySubscriptionsCost
                )
            }
            Button {
                isShowingSettings = true
            } label: {
                let finance = DashboardFinance(store: financeStore)
                monthRow(
                    "Rozpočet", "target", Color(hex: 0x22BDC2),
                    detail: finance.webPlan == nil ? nil : finance.awaitsPayday ? "Čeká na výplatu" : finance.deadline.sentenceStart,
                    value: finance.awaitsPayday ? nil : finance.budget ?? 0
                )
            }
        }
        .buttonStyle(.plain)
        .homeCard()
        .padding(.horizontal, 16)
    }

    private func monthRow(
        _ title: String, _ systemImage: String, _ color: Color, detail: String? = nil, value: Double?
    ) -> some View {
        HStack(spacing: 16) {
            IconCircle(systemImage: systemImage, color: color)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.body.weight(.medium))
                if let detail {
                    Text(detail)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 8)
            Text(value.map(money) ?? "–")
        }
        .padding(16)
        .contentShape(Rectangle())
    }

    // MARK: - Pomocné

    private func money(_ value: Double) -> String {
        hideBalances ? "••••" : SkrblaTheme.formatCurrency(value)
    }

    private var pageBackground: some View {
        ZStack(alignment: .top) {
            SkrblaTheme.background(colorScheme)
            // Pod zámkem ani pod úvodem nejsou vidět, zbytečně by se kreslily dvoje.
            SignalWaveBackground(isPaused: backgroundVisibility == 0 || !sessionUnlocked)
                .opacity(backgroundVisibility)
            PullGlow(pull: pull)
        }
        .ignoresSafeArea()
    }
}

// MARK: - Model

private struct HomePocket {
    let name: String
    /// `nil` = zatím se neví, místo částky je pomlčka.
    let amount: Double?
    let detail: String
    let systemImage: String
}

// MARK: - Ilustrace karet

private struct FeatureCard: View {
    let title: String
    let detail: String
    let buttonTitle: String
    let systemImage: String
    let colors: [Color]
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                Text(title)
                    .font(.title2.weight(.bold))
                    .multilineTextAlignment(.leading)
                Text(detail)
                    .font(.subheadline)
                    .opacity(0.8)
                Spacer()
                HStack(spacing: 16) {
                    Image(systemName: systemImage)
                        .font(.system(size: 18, weight: .semibold))
                    Text(buttonTitle)
                        .font(.body.weight(.medium))
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.subheadline.weight(.semibold))
                }
                .padding(.horizontal, 18)
                .frame(height: 48)
                .background(.black.opacity(0.35), in: Capsule())
                .padding(.horizontal, -16)
                .padding(.bottom, -16)
            }
            .foregroundStyle(.white)
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: 320)
            .background {
                LinearGradient(colors: colors, startPoint: .topTrailing, endPoint: .bottomLeading)
                    .overlay {
                        Image(systemName: systemImage)
                            .font(.system(size: 150, weight: .bold))
                            .foregroundStyle(.white.opacity(0.14))
                            .rotationEffect(.degrees(-12))
                            .offset(x: 70, y: 30)
                    }
            }
            .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        }
        .buttonStyle(SkrblaPressStyle())
    }
}

#Preview {
    HomeView()
        .environmentObject(AuthState())
        .environmentObject(FinanceStore.shared)
        .preferredColorScheme(.dark)
}
