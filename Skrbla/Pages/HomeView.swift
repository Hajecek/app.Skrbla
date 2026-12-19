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
    @Environment(\.colorScheme) private var colorScheme

    @AppStorage("home.hideBalances") private var hideBalances = false
    @State private var selectedPocket: Int? = 0
    @State private var selectedFeature: Int? = 0
    @State private var isBudgetCardVisible = true
    @State private var isShowingSettings = false
    /// 1 nahoře, 0 po odscrollování; podle toho mizí vlny na pozadí.
    @State private var backgroundVisibility: CGFloat = 1

    private var pockets: [HomePocket] {
        [
            HomePocket(
                name: "Hlavní",
                amount: financeStore.remainingBudget,
                detail: financeStore.monthlyBudget > 0
                    ? "Zbývá z \(money(financeStore.monthlyBudget))"
                    : "Rozpočet není nastavený",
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
    }

    var body: some View {
        NavigationStack {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 0) {
                    balancePager
                        .padding(.top, 70)
                    accountsPill
                        .padding(.top, 58)
                    quickActions
                        .padding(.top, 27)

                    VStack(spacing: 16) {
                        if isBudgetCardVisible {
                            budgetCard
                        }
                        transactionsCard
                        featureCarousel
                        monthCard
                        addPill
                            .padding(.vertical, 16)
                    }
                    .padding(.top, 18)
                }
            }
            .onScrollGeometryChange(for: CGFloat.self) { geometry in
                let offset = geometry.contentOffset.y + geometry.contentInsets.top
                return min(max(1 - offset / 320, 0), 1)
            } action: { _, visibility in
                backgroundVisibility = visibility
            }
            .scrollEdgeEffectStyle(.soft, for: .top)
            .collapsesTabBar()
            .safeAreaBar(edge: .top) { header }
            .background { pageBackground }
            .toolbarVisibility(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: $isShowingSettings) { SettingsView() }
        }
    }

    // MARK: - Hlavička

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
    }

    private func balancePage(_ pocket: HomePocket) -> some View {
        VStack(spacing: 2) {
            Text("\(pocket.name) · CZK")
                .font(.subheadline)
            balanceText(pocket.amount)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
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
    private func balanceText(_ amount: Double) -> Text {
        let large = Font.system(size: 54, weight: .bold, design: .rounded)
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
                .background(chipFill, in: Capsule())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Rychlé akce

    private var quickActions: some View {
        HStack(alignment: .top, spacing: 0) {
            quickAction("Přidat", "plus") { openAddSheet?(.expense) }
            quickAction("Historie", "arrow.left.arrow.right") { selectAppTab?(.history) }
            quickAction("Analýzy", "chart.pie.fill") { openHomeOverlay?(.analytics) }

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
                quickActionLabel("Další", "ellipsis")
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
    }

    private func quickAction(_ title: String, _ systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            quickActionLabel(title, systemImage)
        }
        .buttonStyle(SkrblaPressStyle())
    }

    private func quickActionLabel(_ title: String, _ systemImage: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: systemImage)
                .font(.system(size: 19, weight: .semibold))
                .frame(width: 48, height: 48)
                .background(chipFill, in: Circle())
            Text(title)
                .font(.subheadline.weight(.medium))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .foregroundStyle(.primary)
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
    }

    // MARK: - Karta rozpočtu

    private var budgetCard: some View {
        Button {
            isShowingSettings = true
        } label: {
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Rozpočet na měsíc")
                        .font(.body.weight(.medium))
                    Text(budgetText)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 12)
                BudgetArt(progress: financeStore.budgetProgress)
                    .frame(width: 130)
            }
            .padding(.leading, 16)
            .frame(height: 110)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .homeCard()
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(alignment: .topTrailing) {
            Button {
                withAnimation { isBudgetCardVisible = false }
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Skrýt kartu rozpočtu")
        }
        .padding(.horizontal, 16)
    }

    private var budgetText: String {
        guard financeStore.monthlyBudget > 0 else {
            return "Nastav si limit a sleduj, kolik ti zbývá."
        }
        return "Utraceno \(money(financeStore.thisMonthSpent)) z \(money(financeStore.monthlyBudget))."
    }

    // MARK: - Transakce

    private var transactionsCard: some View {
        VStack(spacing: 0) {
            if financeStore.recentExpenses.isEmpty {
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
                ForEach(financeStore.recentExpenses.prefix(5)) { expense in
                    Button {
                        openExpense?(expense)
                    } label: {
                        ExpenseRowView(expense: expense, isAmountHidden: hideBalances)
                            .padding(16)
                    }
                    .buttonStyle(ExpenseRowPressStyle())
                }

                Button {
                    selectAppTab?(.history)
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
                        selectAppTab?(.subscriptions)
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
                selectAppTab?(.subscriptions)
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
                monthRow("Rozpočet", "target", Color(hex: 0x22BDC2), value: financeStore.monthlyBudget)
            }
        }
        .buttonStyle(.plain)
        .homeCard()
        .padding(.horizontal, 16)
    }

    private func monthRow(
        _ title: String, _ systemImage: String, _ color: Color, detail: String? = nil, value: Double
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
            Text(money(value))
        }
        .padding(16)
        .contentShape(Rectangle())
    }

    private var addPill: some View {
        Button {
            openAddSheet?(.expense)
        } label: {
            Label("Přidat záznam", systemImage: "plus")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.primary)
                .padding(.horizontal, 18)
                .frame(height: 40)
                .homeCard()
        }
        .buttonStyle(SkrblaPressStyle())
    }

    // MARK: - Pomocné

    private func money(_ value: Double) -> String {
        hideBalances ? "••••" : SkrblaTheme.formatCurrency(value)
    }

    private var chipFill: Color {
        colorScheme == .dark ? Color(hex: 0x323135) : Color(hex: 0xE4E2EA)
    }

    private var pageBackground: some View {
        ZStack(alignment: .top) {
            SkrblaTheme.background(colorScheme)
            SignalWaveBackground(isPaused: backgroundVisibility == 0)
                .opacity(backgroundVisibility)
        }
        .ignoresSafeArea()
    }
}

// MARK: - Model

private struct HomePocket {
    let name: String
    let amount: Double
    let detail: String
    let systemImage: String
}

// MARK: - Ilustrace karet

/// Dvě nakloněné karty; spodní ukazuje čerpání rozpočtu.
private struct BudgetArt: View {
    let progress: Double

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(
                    LinearGradient(colors: [.white, Color(white: 0.7)], startPoint: .top, endPoint: .bottom)
                )
                .frame(width: 108, height: 70)
                .rotationEffect(.degrees(-20))
                .offset(x: 18, y: -6)
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(hex: 0x2F5BFF), Color(hex: 0x8B3FD9), Color(hex: 0xE0306E)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: 108, height: 70)
                .overlay {
                    Text("\(Int(progress * 100)) %")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(.white)
                }
                .shadow(color: .black.opacity(0.35), radius: 8, y: 4)
                .rotationEffect(.degrees(-12))
                .offset(x: 12, y: 22)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Vyčerpáno \(Int(progress * 100)) procent rozpočtu")
    }
}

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
