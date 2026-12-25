//
//  OnboardingView.swift
//  Skrbla
//
//  Úvod do aplikace: výplata uletí, jedna pizza projde vším, co Skrbla umí, a cestou si aplikace
//  řekne o oprávnění přesně tam, kde je vidět, k čemu jsou.
//  Průběh drží OnboardingPlay, texty OnboardingCopy, obrazy jsou ve složce Scenes.
//

import SwiftUI

struct OnboardingView: View {
    /// První scéna nastoupila. Pod úvodem se teď může stavět aplikace, i když to obraz na chvíli zastaví.
    var onSettled: () -> Void
    var onFinish: () -> Void

    @EnvironmentObject private var appDelegate: AppDelegate
    @EnvironmentObject private var sessionUnlock: SessionUnlockState
    @EnvironmentObject private var store: FinanceStore
    @Environment(\.launchCoverShown) private var isCovered
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var scheme
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var play: OnboardingPlay
    @State private var topic: FinaleTopic?
    @State private var stage = StageFrame()
    @State private var wordsHeight: CGFloat = 0

    /// Vlny barev přes sebe, spodní se po zakrytí zahodí.
    @State private var floods = [Flood(id: 0, step: .hello, source: .zero)]
    @State private var button = CGRect.zero
    @State private var backSpot = CGPoint.zero
    /// Odkud vytekla závěrečná vlna s pozadím aplikace.
    @State private var exit: CGRect?
    /// Závěrečná vlna už zakryla všechno pod sebou.
    @State private var isGone = false
    /// Slova první scény jsou napsaná, může se ukázat tlačítko.
    @State private var isReady = false
    /// První scéna se už nehýbe a pod úvodem se staví aplikace.
    @State private var isSettled = false
    /// Aplikace pod úvodem stojí a obraz se zase hýbe plynule.
    @State private var isBuilt = false

    @State private var slots: [OnboardingPlay.Step: CGPoint] = [:]
    @State private var coins: [Coin] = []
    @State private var landed: Set<OnboardingPlay.Step> = []
    @State private var touchdowns = 0

    @AccessibilityFocusState private var isReading: Bool

    /// Souřadnice celé obrazovky.
    static let space = "onboarding"

    private struct Flood: Identifiable {
        let id: Int
        let step: OnboardingPlay.Step
        let source: CGRect
    }

    private struct Coin: Identifiable {
        let step: OnboardingPlay.Step
        let from: CGPoint
        var id: Int { step.rawValue }
    }

    init(isReplay: Bool = false, onSettled: @escaping () -> Void = {}, onFinish: @escaping () -> Void = {}) {
        self.onSettled = onSettled
        self.onFinish = onFinish
        _play = State(initialValue: OnboardingPlay(isGuest: !LocalUser.isServerOwner(FinanceStore.shared.owner), isReplay: isReplay))
    }

    /// Kolik by s nastavovaným rozpočtem zbývalo na den, počítá se to stejně jako v aplikaci.
    private var daily: Double {
        DashboardFinance(
            expenses: [], activeSubscriptions: [], monthlyBudget: Double(play.budget), monthSpent: store.thisMonthSpent
        ).safeDaily ?? 0
    }

    var body: some View {
        GeometryReader { room in
            let isWide = room.size.width > room.size.height
            ZStack {
                // Pod závěrečnou vlnou nesmí nic zbýt, při prolnutí do aplikace by to prosvítalo.
                if !isGone {
                    backdrop
                    VStack(spacing: 0) {
                        OnboardingBar(
                            play: play, landed: landed, isTight: room.size.width < 350,
                            // Přeskočit je naproti šipce zpět, vlna vyteče z něj.
                            onSkip: { leave(from: CGRect(x: room.size.width - backSpot.x, y: backSpot.y, width: 0, height: 0)) },
                            onPlaced: { slots[$0] = $1 }, onBackPlaced: { backSpot = $0 }
                        )
                        .padding(.horizontal, 16)
                        let layout = isWide ? AnyLayout(HStackLayout(spacing: 20)) : AnyLayout(VStackLayout(spacing: 12))
                        layout {
                            OnboardingStage(play: play, topic: $topic)
                                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.space)) } action: { stage.frame = $0 }
                                .accessibilityElement(children: .contain)
                            panel(room.size, isWide: isWide)
                                // Peřina i mince mizí pod slovy, ne přes ně.
                                .zIndex(1)
                        }
                    }
                    // Pod tlačítkem stačí méně místa, než kolik drží dolní okraj displeje.
                    .padding(.bottom, room.safeAreaInsets.bottom > 20 ? -14 : 4)
                    flyingCoins
                }
                farewell
            }
            .frame(width: room.size.width, height: room.size.height)
        }
        .coordinateSpace(.named(Self.space))
        // Scény mají vlastní pevné barvy, na vzhledu aplikace nezávisí.
        .environment(\.colorScheme, .light)
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .interactiveDismissDisabled()
        .modifier(events)
        .onChange(of: store.monthlyBudget, initial: true) { _, amount in play.learn(stored: OnboardingStory.Budget.whole(amount)) }
        .onChange(of: isGone) { onFinish() }
    }

    // MARK: - Rozložení

    private var backdrop: some View {
        ZStack {
            ForEach(floods) { flood in
                FloodLayer(source: flood.source, crest: flood.step.world.base, isInstant: flood.id == 0) { corner in
                    WorldView(step: flood.step, play: play, stage: StageFrame(frame: stage.frame.offsetBy(dx: -corner.x, dy: -corner.y)))
                } onCovered: {
                    floods.removeAll { $0.id < flood.id }
                }
            }
        }
        .modifier(ThumpWave(thump: play.thump, stage: stage))
        .ignoresSafeArea()
    }

    private func panel(_ room: CGSize, isWide: Bool) -> some View {
        let isRoomy = min(room.width, room.height) > 700, limit = room.height * (isWide ? 0.5 : 0.4), isLong = wordsHeight > limit
        return VStack(spacing: 10) {
            // Velké písmo se posouvá, jeviště vedle něj musí zůstat vidět.
            ScrollView {
                OnboardingWords(
                    title: play.title, text: play.text(daily: daily, topic: topic), isTicking: play.step == .budget,
                    ink: play.step.world.ink, delay: play.move.from == nil ? 0.75 : reduceMotion ? 0.1 : 0.42, isRoomy: isRoomy
                )
                // Pod startovací obrazovkou by se první slova napsala, aniž by je kdo viděl.
                .id(play.hasBegun)
                .accessibilityFocused($isReading)
                .padding(.horizontal, 24)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { wordsHeight = $0 }
            }
            .contentMargins(.bottom, isLong ? 28 : 0, for: .scrollContent)
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.hidden)
            // Krátký text se neořezává, písmena nadpisu vyskakují zdola. Dlouhý se dole vytratí, ať nevleze pod tlačítko.
            .scrollClipDisabled(!isLong)
            .mask {
                if isLong {
                    LinearGradient(stops: [.init(color: .black, location: 0.86), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom)
                } else {
                    Rectangle().padding(-60)
                }
            }
            // Místo i pro delší text, ať jeviště při změně slov neposkočí.
            .frame(height: min(max(wordsHeight, isRoomy ? 200 : 156), limit))
            .opacity(play.hasBegun ? 1 : 0)
            OnboardingControls(play: play, home: home, onAct: act, onAside: aside) { button = $0 }
                .padding(.horizontal, 24)
                .opacity(isReady ? 1 : 0)
                .animation(.easeOut(duration: 0.4), value: isReady)
        }
        .frame(maxWidth: isWide ? min(isRoomy ? 540 : 460, room.width * 0.48) : 600)
        .dynamicTypeSize(...DynamicTypeSize.accessibility3)
    }

    // MARK: - Mince

    private var flyingCoins: some View {
        ZStack {
            ForEach(coins) { coin in
                CoinFlight(from: coin.from, to: slots[coin.step] ?? .zero) {
                    if play.played.contains(coin.step) { landed.insert(coin.step) }
                    coins.removeAll { $0.step == coin.step }
                }
            }
        }
    }

    private func reward(_ step: OnboardingPlay.Step) {
        guard !reduceMotion, slots[step] != nil else {
            landed.insert(step)
            return
        }
        let spot = HostSpot.of(play)
        coins.append(Coin(step: step, from: stage.point(spot.x, spot.y + spot.size * 0.2)))
    }

    // MARK: - Konec

    /// Barvy aplikace, do kterých se z úvodu odchází.
    private var home: OnboardingWorld {
        OnboardingWorld(base: SkrblaTheme.background(scheme), ink: scheme == .dark ? SkrblaTheme.lime : SkrblaTheme.ink)
    }

    /// Stejné vlny má domovská obrazovka, po konci úvodu na sebe navážou.
    @ViewBuilder
    private var farewell: some View {
        if let exit {
            FloodLayer(source: exit, crest: home.base, isInstant: false) { _ in
                SignalWaveBackground(fillsScreen: true)
                    .environment(\.colorScheme, scheme)
            } onCovered: {
                // Kdo přeskočil hned na začátku, ještě pod sebou aplikaci nemá.
                onSettled()
                isGone = true
            }
            .ignoresSafeArea()
        }
    }

    private func leave(from source: CGRect) {
        guard exit == nil else { return }
        saveBudget()
        // Přehraný úvod se jen zavře, leží nad Nastavením.
        if play.isReplay { onFinish() } else { exit = source }
    }

    private func saveBudget() {
        if let budget = play.savedBudget { store.monthlyBudget = Double(budget) }
    }

    // MARK: - Akce

    /// První scéna nastoupila a nic se nehýbe, teď se může pod úvodem postavit aplikace.
    private func settle() async {
        guard exit == nil else { return }
        if !isSettled {
            isSettled = true
            onSettled()
        }
        // Stavba zastaví hlavní vlákno a její první vykreslení někdy hned po ní i obraz. Hotovo je,
        // až čtvrt vteřiny všechno běží včas. Na zahlceném telefonu se déle nečeká.
        let clock = ContinuousClock(), deadline = clock.now + .seconds(1.5)
        var onTime = 0
        while onTime < 5, clock.now < deadline {
            let start = clock.now
            try? await Task.sleep(for: .seconds(0.05))
            onTime = clock.now - start < .seconds(0.09) ? onTime + 1 : 0
        }
        isBuilt = true
    }

    private func act() {
        // Kdo ťukne dřív, jde dál až po stavbě, jinak by trefila skok do další scény.
        guard play.step == .hello, !isBuilt else { return play.act() }
        Task {
            await settle()
            if play.step == .hello { play.act() }
        }
    }

    private func aside() {
        switch play.aside {
        case .openSettings:
            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
        case .skipBudget: play.skipBudget()
        case .chaseAgain: play.chaseAgain()
        case .retry(let permission): Task { await play.ask(permission) }
        case nil: break
        }
    }

    private var events: some ViewModifier {
        OnboardingEvents(play: play, isCovered: isCovered, scenePhase: scenePhase, touchdowns: touchdowns) {
            play.desk = .live(appDelegate)
            await play.refreshPermissions()
        } onReady: {
            isReady = true
        } onSettled: {
            await settle()
        } onStep: { step in
            topic = nil
            floods.append(Flood(
                id: (floods.last?.id ?? 0) + 1, step: step, source: play.move.isForward ? button : CGRect(origin: backSpot, size: .zero)
            ))
            isReading = true
        } onAway: {
            // Na pozadí se aplikace zamkne a přehrávaný úvod zavře, potvrzený rozpočet se nesmí ztratit.
            saveBudget()
        } onPlayed: { old, new in
            // Kdo si rozpočet rozmyslel, minci vrací.
            landed.subtract(old.subtracting(new))
            for step in new.subtracting(old) where !landed.contains(step) { reward(step) }
            // Nápověda po dohrání zmizí, VoiceOver se vrátí k textu, co se stalo.
            isReading = true
        } onLanding: {
            touchdowns += 1
            play.land()
        } onFinish: {
            leave(from: button)
        } onUnlock: {
            // Kdo se právě ověřil, nemusí hned po úvodu znovu.
            sessionUnlock.unlock()
        }
    }
}

/// Reakce na dění v úvodu, oddělené kvůli překladači.
private struct OnboardingEvents: ViewModifier {
    let play: OnboardingPlay
    let isCovered: Bool
    let scenePhase: ScenePhase
    let touchdowns: Int
    let onRefresh: () async -> Void
    let onReady: () -> Void
    let onSettled: () async -> Void
    let onStep: (OnboardingPlay.Step) -> Void
    let onAway: () -> Void
    let onPlayed: (Set<OnboardingPlay.Step>, Set<OnboardingPlay.Step>) -> Void
    let onLanding: () -> Void
    let onFinish: () -> Void
    let onUnlock: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .task(id: isCovered) {
                guard !isCovered else { return }
                // Než se rozplyne obrazovka před úvodem.
                try? await Task.sleep(for: .seconds(0.35))
                guard !Task.isCancelled else { return }
                play.begin()
                // Maskot doskočí a napíšou se první slova.
                try? await Task.sleep(for: .seconds(1.1))
                guard !Task.isCancelled else { return }
                onReady()
                // Než naběhne tlačítko.
                try? await Task.sleep(for: .seconds(0.7))
                if !Task.isCancelled { await onSettled() }
            }
            .task(id: scenePhase) { if scenePhase == .active { await onRefresh() } }
            .onChange(of: scenePhase) { _, phase in if phase == .background { onAway() } }
            .task(id: play.move) {
                guard play.hasBegun, !reduceMotion else { return }
                let leap = HostLeap(kind: play.move.from == nil ? .fall : .spin, from: play.move.departure, to: HostSpot.of(play))
                try? await Task.sleep(for: .seconds(leap.touchdown))
                if !Task.isCancelled { onLanding() }
            }
            .onChange(of: play.step) { _, step in onStep(step) }
            .onChange(of: play.played) { old, new in onPlayed(old, new) }
            .onChange(of: play.isFinished) { _, isFinished in if isFinished { onFinish() } }
            .onChange(of: play.states[.faceID]) { _, state in if state == .granted { onUnlock() } }
            .sensoryFeedback(.impact(weight: .heavy), trigger: touchdowns)
            .sensoryFeedback(.success, trigger: play.isCelebrating) { _, isCelebrating in isCelebrating }
            .sensoryFeedback(.error, trigger: play.hasTrouble) { _, hasTrouble in hasTrouble }
    }
}

/// Jedna vlna: obsah se odkryje z místa, odkud barva vytekla.
private struct FloodLayer<Content: View>: View {
    let source: CGRect
    /// Barva, jejíž světlejší odstín běží vlně kousek napřed.
    let crest: Color
    /// První scéna je na místě hned.
    let isInstant: Bool
    /// Dostane, kde v úvodu leží roh displeje. Scéna počítá uvnitř bezpečné oblasti, pozadí přes celý displej.
    @ViewBuilder let content: (CGPoint) -> Content
    let onCovered: () -> Void

    @State private var progress = 0.0
    @State private var lead = 0.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { space in
            let screen = space.frame(in: .named(OnboardingView.space)), source = source.offsetBy(dx: -screen.minX, dy: -screen.minY)
            ZStack {
                if !isInstant, !reduceMotion {
                    crest.mix(with: .white, by: 0.45)
                        .clipShape(FloodShape(progress: lead, source: source))
                        // Kde ho dohoní hlavní vlna, už není potřeba.
                        .opacity(progress < 1 ? 1 : 0)
                }
                content(screen.origin)
                    .clipShape(FloodShape(progress: isInstant || reduceMotion ? 1 : progress, source: source))
                    .opacity(isInstant || !reduceMotion ? 1 : progress)
            }
        }
        .onAppear {
            guard !isInstant else { return }
            withAnimation(.timingCurve(0.4, 0.05, 0.2, 1, duration: 0.7)) { lead = 1 }
            withAnimation(reduceMotion ? .easeInOut(duration: 0.35) : .timingCurve(0.45, 0.05, 0.25, 1, duration: 0.85)) {
                progress = 1
            } completion: {
                onCovered()
            }
        }
    }
}

private struct CoinFlight: View {
    let from: CGPoint
    let to: CGPoint
    let onLanded: () -> Void

    @State private var share = 0.0

    var body: some View {
        FlyingCoin(share: share, from: from, to: to)
            .onAppear {
                withAnimation(.linear(duration: 0.95)) { share = 1 } completion: { onLanded() }
            }
    }
}

#Preview {
    OnboardingView()
        .environmentObject(AppDelegate())
        .environmentObject(SessionUnlockState())
        .environmentObject(FinanceStore.shared)
}
