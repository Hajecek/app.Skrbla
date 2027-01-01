//
//  LoginRequestView.swift
//  Skrbla
//
//  Někdo se přihlašuje na web a čeká, jestli ho telefon pustí. Správné je to číslo, které na webu svítí.
//

import SwiftUI

struct LoginRequestView: View {
    let requests: LoginRequests
    /// Rozvine se z lišty nad taby, ve které žádost čekala.
    var opensFromBar = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @Environment(\.horizontalSizeClass) private var width
    @Environment(\.verticalSizeClass) private var height
    @Environment(\.dynamicTypeSize) private var type
    @State private var picked: Int?
    @State private var isUp = false
    /// Obsah je vyšší než displej, tah prstem proto patří scrollování.
    @State private var isScrollable = false
    /// 0 = přes celý displej, 1 = v liště nad taby.
    @State private var docking: CGFloat = 0
    /// O kolik prst stáhl obrazovku dolů.
    @State private var pull: CGFloat = 0
    /// Prst obrazovku stahuje. Klávesa pod ním jede s ním, po puštění nesmí nikoho pustit dovnitř.
    @State private var isPulling = false
    /// Skončí i s tahem, který přeruší systém. `onEnded` se pak nezavolá.
    @GestureState private var isDragging = false
    @State private var stamps = 0
    @ScaledMetric(relativeTo: .largeTitle) private var headline = 34
    @ScaledMetric(relativeTo: .largeTitle) private var digits = 46

    init(requests: LoginRequests, opensFromBar: Bool = false) {
        self.requests = requests
        self.opensFromBar = opensFromBar
        _docking = State(initialValue: opensFromBar ? 1 : 0)
        _isUp = State(initialValue: opensFromBar)
    }

    var body: some View {
        GeometryReader { area in
            let insets = area.safeAreaInsets
            let screen = CGSize(
                width: area.size.width + insets.leading + insets.trailing,
                height: area.size.height + insets.top + insets.bottom
            )
            page(area.size)
                .safeAreaPadding(insets)
                .frame(width: screen.width, height: screen.height)
                .skrblaBackground()
                .modifier(BarDocking(
                    progress: docking, pull: pull, screen: screen,
                    bar: LoginRequestWindow.shared.barFrame(in: screen), onlyFades: reduceMotion
                ))
                .ignoresSafeArea()
        }
        .animation(reduceMotion ? .easeInOut(duration: 0.25) : .spring(response: 0.42, dampingFraction: 0.82), value: requests.stage)
        .onAppear {
            if opensFromBar { withAnimation(.barDocking) { docking = 0 } }
            withAnimation(.spring(response: 0.55, dampingFraction: 0.66).delay(0.15)) { isUp = true }
        }
        .onChange(of: requests.isMinimized) { _, isMinimized in
            withAnimation(.barDocking) {
                docking = isMinimized ? 1 : 0
                if !isMinimized { pull = 0 }
            }
        }
        .sensoryFeedback(trigger: requests.stage) { _, stage in
            switch stage {
            case .approved: .success
            case .wrong, .late: .error
            default: nil
            }
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: stamps)
        .sensoryFeedback(.impact(weight: .light), trigger: requests.isMinimized)
        .task(id: requests.stage) {
            guard requests.stage == .approved else { return }
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { await requests.close() }
        }
    }

    private var isAsking: Bool { requests.stage == .asking || requests.stage == .sending }
    /// Na velkém displeji je panel karta uprostřed, na telefonu vyrůstá ze spodního okraje.
    private var isCard: Bool { width == .regular && height == .regular }
    private var canMinimize: Bool { requests.stage == .asking && LoginRequestWindow.shared.hasBar }

    // MARK: Obrazovka

    private func page(_ area: CGSize) -> some View {
        ScrollView {
            VStack(spacing: 0) {
                Spacer(minLength: 24)
                VStack(spacing: 0) {
                    LoginDoor(stage: requests.stage, expiresAt: requests.expiresAt, size: door(in: area), isUp: isUp)
                        .padding(.bottom, -LoginDoor.tuck)
                        .scaleEffect(isUp || reduceMotion ? 1 : 0.86, anchor: .bottom)
                    panel.disabled(isPulling)
                }
                .offset(y: isUp || reduceMotion ? 0 : 90)
                if isCard { Spacer(minLength: 12) }
            }
            .frame(maxWidth: isCard ? 480 : .infinity)
            .frame(maxWidth: .infinity, minHeight: area.height)
            .onGeometryChange(for: Bool.self) { $0.size.height > area.height + 1 } action: { isScrollable = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollIndicators(.hidden)
        // Barva panelu sahá až pod spodní okraj.
        .scrollClipDisabled()
        .scrollEdgeEffectHidden(true, for: .all)
        .overlay(alignment: .topLeading) { minimizeButton }
        .allowsHitTesting(docking == 0)
        .simultaneousGesture(pulling, isEnabled: !isScrollable && !isCard)
        .onChange(of: isDragging) { _, isDragging in
            guard !isDragging else { return }
            isPulling = false
            guard pull > 0, !requests.isMinimized else { return }
            withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) { pull = 0 }
        }
        .accessibilityAction(.escape) { if canMinimize { requests.minimize() } }
    }

    private func door(in area: CGSize) -> CGSize {
        let height = min(340, area.height * 0.42) * (type.isAccessibilitySize ? 0.62 : 1)
        return CGSize(width: min(area.width - 56, height * 1.03), height: height)
    }

    @ViewBuilder
    private var minimizeButton: some View {
        if canMinimize {
            Button { requests.minimize() } label: {
                Image(systemName: "chevron.down")
                    .font(.system(size: 17, weight: .bold))
                    .frame(width: 44, height: 44)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.interactive(), in: Circle())
            .padding(.leading, 20)
            .accessibilityLabel("Shrnout do lišty")
            .transition(.opacity)
        }
    }

    /// Nezodpovězená žádost se stáhne do lišty, vyřízená se zavře.
    private var pulling: some Gesture {
        DragGesture(minimumDistance: 14, coordinateSpace: .global)
            .updating($isDragging) { _, isDragging, _ in isDragging = true }
            .onChanged { drag in
                guard docking == 0, canMinimize || isDone else { return }
                guard isPulling || drag.translation.height > abs(drag.translation.width) else { return }
                isPulling = true
                pull = max(0, drag.translation.height)
            }
            // Krátký tah vrátí zpátky `isDragging`.
            .onEnded { drag in
                guard isPulling, pull > 130 || drag.predictedEndTranslation.height > 380 else { return }
                if canMinimize {
                    requests.minimize()
                } else if isDone {
                    Task { await requests.close() }
                }
            }
    }

    private var isDone: Bool { [.wrong, .denied, .late].contains(requests.stage) }

    // MARK: Texty

    private var title: String {
        switch requests.stage {
        case .asking, .sending: "Jsi to ty?"
        case .approved: "Pojď dál"
        case .wrong: "Tohle číslo tam není"
        case .denied: "Nikdo neprošel"
        case .late: "Zvonek utichl"
        }
    }

    private var message: String {
        switch requests.stage {
        case .asking, .sending: "\(requests.request?.device ?? "") chce dovnitř. Klepni na číslo, které tam svítí."
        case .approved: requests.request?.target == "app" ? "Vrať se k novému telefonu, máš otevřeno." : "Vrať se na web, máš otevřeno."
        case .wrong: "Pro jistotu jsem nikoho nepustil. Zazvoň znovu."
        case .denied: requests.request?.afterPassword == true ? "Heslo sice znal, ale přes tebe se nedostal. Radši si ho změň." : "Dveře drží. A já taky."
        case .late: "Číslo už neplatí. Zazvoň znovu."
        }
    }

    // MARK: Panel

    private var panelColor: Color {
        switch requests.stage {
        case .asking, .sending, .approved: SkrblaTheme.lime
        case .wrong: SkrblaTheme.mustard
        case .denied: SkrblaTheme.coral
        case .late: Color(hex: 0xB9C8B4)
        }
    }

    private var panel: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                Text(title)
                    .font(.system(size: min(headline, 48), weight: .black).width(.expanded))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Text(message)
                    .font(.body.weight(.medium))
                    .opacity(0.8)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .id(title)
            .transition(reduceMotion ? AnyTransition.opacity : AnyTransition(.blurReplace))
            Group {
                if requests.stage == .denied || requests.stage == .late {
                    LoginLogCard(
                        device: requests.request?.device ?? "",
                        verdict: requests.stage == .denied ? "Nepuštěno" : "Bez odpovědi",
                        color: panelColor, onStamp: { stamps += 1 }
                    )
                    .transition(.opacity)
                } else {
                    keys
                }
            }
            .padding(.top, 24)
            if isAsking { notes }
            if requests.stage != .approved { action.padding(.top, isAsking ? thiefRoom : 24) }
        }
        .foregroundStyle(SkrblaTheme.ink)
        .frame(maxWidth: 480)
        .padding(.horizontal, 24)
        .padding(.top, 28)
        .padding(.bottom, isCard ? 24 : 12)
        .frame(maxWidth: .infinity)
        .background {
            if isCard {
                RoundedRectangle(cornerRadius: 40, style: .continuous).fill(panelColor)
            } else {
                UnevenRoundedRectangle(topLeadingRadius: 40, topTrailingRadius: 40, style: .continuous)
                    .fill(panelColor)
                    .padding(.bottom, -600)
            }
        }
    }

    // MARK: Klávesy

    /// Po výběru zůstane jen zmáčknutá klávesa a roztáhne se přes celou řadu.
    private var numbers: [Int] {
        let all = requests.request?.choices ?? []
        guard requests.stage != .asking, let picked else { return all }
        return all.filter { $0 == picked }
    }

    private var keys: some View {
        HStack(spacing: 10) {
            ForEach(numbers, id: \.self) { number in
                let order = Double(requests.request?.choices.firstIndex(of: number) ?? 0)
                Button {
                    guard !isPulling else { return }
                    picked = number
                    Task { await requests.choose(number) }
                } label: {
                    face(number)
                }
                .buttonStyle(LoginKeyStyle(isHeld: requests.stage == .sending && picked == number))
                .modifier(Jolt(trigger: requests.stage == .wrong))
                .scaleEffect(isUp || reduceMotion ? 1 : 0.4)
                .offset(y: isUp || reduceMotion ? 0 : 60)
                .animation(reduceMotion ? nil : .spring(duration: 0.55, bounce: 0.42).delay(0.28 + order * 0.07), value: isUp)
                .transition(reduceMotion ? .opacity : .scale(scale: 0.5).combined(with: .opacity))
            }
        }
        .disabled(requests.stage != .asking)
    }

    @ViewBuilder
    private func face(_ number: Int) -> some View {
        ZStack {
            switch requests.stage {
            case .approved:
                LoginLock().transition(.blurReplace)
            case .wrong:
                // Čára v barvě číslic by s nimi splynula.
                Text(String(number))
                    .foregroundStyle(SkrblaTheme.lime.opacity(0.45))
                    .strikethrough(color: SkrblaTheme.lime)
            default:
                HStack(spacing: 18) {
                    Text(String(number))
                    if requests.stage == .sending, picked == number {
                        ProgressView().tint(SkrblaTheme.lime).controlSize(.large).transition(.opacity)
                    }
                }
            }
        }
        .font(.system(size: min(digits, 64), weight: .black))
        .monospacedDigit()
        .minimumScaleFactor(0.5)
        .lineLimit(1)
        .foregroundStyle(SkrblaTheme.lime)
        .frame(maxWidth: .infinity, minHeight: requests.stage == .approved ? 236 : 112)
    }

    private var isNewBrowser: Bool { requests.request?.known == false && requests.request?.target == "web" }

    /// Zlodějíček kouká nad tlačítko. Vedle krátké poznámky se vejde, přes klávesy nebo delší text by lezl.
    private var thiefRoom: CGFloat {
        isNewBrowser && requests.failure == nil && !type.isAccessibilitySize ? 34 : 60
    }

    @ViewBuilder
    private var notes: some View {
        if isNewBrowser {
            Label("Tenhle prohlížeč vidím poprvé.", systemImage: "eye.fill")
                .font(.subheadline.weight(.semibold))
                .padding(.top, 18)
        }
        if let failure = requests.failure {
            Label(failure, systemImage: "exclamationmark.circle.fill")
                .font(.subheadline.weight(.semibold))
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.white.opacity(0.6), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .padding(.top, 16)
        }
    }

    // MARK: Tlačítka

    @ViewBuilder
    private var action: some View {
        if isAsking {
            Button {
                guard !isPulling else { return }
                picked = nil
                Task { await requests.deny() }
            } label: {
                Text("To nejsem já").font(.headline)
            }
            .buttonStyle(StrangerButtonStyle(isBusy: requests.stage == .sending && picked == nil, isUp: isUp))
            .disabled(requests.stage == .sending)
        } else {
            Button {
                guard !isPulling else { return }
                Task { await requests.close() }
            } label: {
                Text("Zavřít")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 58)
                    .background(SkrblaTheme.ink, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            }
            .buttonStyle(SkrblaPressStyle())
        }
    }
}

#if DEBUG
#Preview {
    let requests = LoginRequests(desk: LoginRequestDesk(
        load: {
            LoginRequest(id: "1", device: "Chrome na Windows", target: "web", known: false, afterPassword: true, choices: [27, 84, 51], expiresIn: 120)
        },
        answer: { _, number in
            if number != 84 { throw ServerError(status: 409, code: "wrong_number", message: "") }
        },
        isOwner: { true },
        clearNotifications: {}
    ))
    LoginRequestView(requests: requests).task { await requests.refresh() }
}
#endif
