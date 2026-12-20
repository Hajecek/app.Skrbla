//
//  LaunchView.swift
//  Skrbla
//
//  Start aplikace a zámek. Nejdřív maskot s názvem, potom ověření s avatarem.
//  Maskot začíná přesně tam, kde ho ukazuje systémová úvodní obrazovka
//  (UILaunchScreen v Info.plist), takže start naváže bez probliknutí.
//

import SwiftUI

struct LaunchView: View {
    /// Aplikace je zamčená a pustí dál až po ověření.
    let locked: Bool
    /// První zobrazení po spuštění. Po návratu z pozadí se úvod s maskotem přeskočí.
    let coldStart: Bool
    /// Ověřeno, obsah pod obrazovkou se může ukázat.
    let onDone: () -> Void
    /// Obrazovka se rozplynula a dá se odebrat.
    let onHidden: () -> Void

    /// Velikost a výška nad středem musí sedět s obrázkem LaunchMascot v Assets. Ten má
    /// průhledný spodek, protože systém umí úvodní obrázek jen vycentrovat.
    private static let mascotSize: CGFloat = 112
    private static let mascotLift: CGFloat = 96
    private static let avatarSize: CGFloat = 84

    private enum Stage { case intro, waiting, authenticating, done }

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @EnvironmentObject private var authState: AuthState

    @State private var stage = Stage.intro
    @State private var showsLock: Bool
    @State private var showsName = false
    @State private var hops = 0
    @State private var method = DeviceUnlock.Method.none
    @State private var message: String?
    @State private var welcome = Welcome.at(Date())
    /// Samo se ověření spustí jen jednou za zobrazení, pak už jen tlačítkem.
    @State private var autoPromptUsed = false
    /// Kolikrát se smí zopakovat pokus, který přerušil systém.
    @State private var retriesLeft = 2
    @State private var isHidden = false
    @State private var successCount = 0
    @State private var failureCount = 0

    init(locked: Bool, coldStart: Bool = true, onDone: @escaping () -> Void, onHidden: @escaping () -> Void = {}) {
        self.locked = locked
        self.coldStart = coldStart
        self.onDone = onDone
        self.onHidden = onHidden
        _showsLock = State(initialValue: locked && !coldStart)
    }

    var body: some View {
        SkrblaTheme.background(scheme)
            .overlay {
                // Stejné vlny jako na dashboardu, po odemčení na sebe navážou.
                SignalWaveBackground(isPaused: !showsLock, fillsScreen: true)
                    .overlay { calmArea }
                    .opacity(showsLock ? 1 : 0)
            }
            .overlay { intro }
            .overlay { lock }
            .ignoresSafeArea()
            .overlay(alignment: .bottom) {
                // Dokud se ověření nespustilo samo, tlačítka by jen probliknula.
                if locked, stage == .waiting, autoPromptUsed {
                    controls
                        .padding(.horizontal, 24)
                        .padding(.bottom, 12)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.85), value: stage)
            .animation(.easeOut(duration: 0.2), value: message)
            .opacity(isHidden ? 0 : 1)
            .allowsHitTesting(!isHidden)
            .sensoryFeedback(.success, trigger: successCount)
            .sensoryFeedback(.error, trigger: failureCount)
            .task { await run() }
            .onChange(of: scenePhase) { _, phase in
                guard phase == .background else { return }
                autoPromptUsed = false
                retriesLeft = 2
            }
            .onChange(of: shouldAutoPrompt, initial: true) { _, should in
                guard should else { return }
                autoPromptUsed = true
                startAuthentication(with: method)
            }
    }

    // MARK: - Úvod

    private var intro: some View {
        // Název je přesně uprostřed obrazovky, maskot stojí nad ním.
        ZStack {
            name
                .fixedSize()
                .scaleEffect(showsLock && !reduceMotion ? 0.8 : 1)

            // Maskot se na místě promění v avatar, název v uvítání.
            mascot
                .scaleEffect(showsLock && !reduceMotion ? 0.7 : 1)
                .offset(y: -Self.mascotLift)
        }
        .blur(radius: showsLock && !reduceMotion ? 12 : 0)
        .opacity(showsLock ? 0 : 1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Skrbla")
        .accessibilityHidden(showsLock)
    }

    private var mascot: some View {
        Image("Mascot")
            .resizable()
            .scaledToFit()
            .frame(width: Self.mascotSize, height: Self.mascotSize)
            .keyframeAnimator(initialValue: Hop(), trigger: hops) { view, hop in
                view
                    .scaleEffect(x: 2 - hop.height, y: hop.height, anchor: .bottom)
                    .rotationEffect(.degrees(hop.tilt), anchor: .bottom)
                    .offset(y: hop.lift)
            } keyframes: { _ in
                KeyframeTrack(\.height) {
                    CubicKeyframe(0.86, duration: 0.16)
                    CubicKeyframe(1.08, duration: 0.16)
                    CubicKeyframe(1, duration: 0.18)
                    CubicKeyframe(0.9, duration: 0.12)
                    SpringKeyframe(1, duration: 0.4, spring: .bouncy)
                }
                KeyframeTrack(\.lift) {
                    LinearKeyframe(0, duration: 0.16)
                    CubicKeyframe(-44, duration: 0.22)
                    CubicKeyframe(0, duration: 0.2)
                }
                KeyframeTrack(\.tilt) {
                    LinearKeyframe(0, duration: 0.16)
                    CubicKeyframe(-9, duration: 0.2)
                    CubicKeyframe(5, duration: 0.22)
                    SpringKeyframe(0, duration: 0.4, spring: .bouncy)
                }
            }
    }

    /// Písmena vyskakují po sobě, jako by je maskot dopadem vyhodil.
    private var name: some View {
        HStack(spacing: 0) {
            ForEach(Array("Skrbla".enumerated()), id: \.offset) { index, letter in
                Text(String(letter))
                    .offset(y: showsName || reduceMotion ? 0 : 26)
                    .scaleEffect(showsName || reduceMotion ? 1 : 0.6, anchor: .bottom)
                    .opacity(showsName ? 1 : 0)
                    .animation(
                        .spring(response: 0.42, dampingFraction: 0.6).delay(reduceMotion ? 0 : Double(index) * 0.045),
                        value: showsName
                    )
            }
        }
        .font(.system(size: 46, weight: .black).width(.expanded))
        .foregroundStyle(SkrblaTheme.text(scheme))
    }

    // MARK: - Ověření

    /// Utlumí vlny za avatarem, textem a spodními tlačítky, ať nezasahují do písma.
    private var calmArea: some View {
        let base = SkrblaTheme.background(scheme)
        return ZStack {
            base.opacity(0.2)
            GeometryReader { proxy in
                Ellipse()
                    .fill(base)
                    .frame(width: proxy.size.width * 1.05, height: proxy.size.height * 0.30)
                    .position(x: proxy.size.width / 2, y: proxy.size.height * 0.5)
                    .blur(radius: 48)
            }
            LinearGradient(
                stops: [.init(color: base.opacity(0), location: 0.76), .init(color: base.opacity(0.85), location: 0.92)],
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }

    /// Stejná skladba jako úvod: text uprostřed obrazovky, avatar místo maskota.
    private var lock: some View {
        ZStack {
            greeting

            UserAvatarView(user: authState.currentUser, size: Self.avatarSize)
                .overlay { Circle().strokeBorder(SkrblaTheme.text(scheme).opacity(0.85), lineWidth: 1.5) }
                .modifier(Shake(trigger: failureCount))
                .accessibilityHidden(true)
                .offset(y: -Self.mascotLift)
        }
            .scaleEffect(showsLock || reduceMotion ? 1 : 1.2)
            .blur(radius: showsLock || reduceMotion ? 0 : 10)
            .opacity(showsLock ? 1 : 0)
            // Po ověření uvolní místo stránce.
            .scaleEffect(stage == .done && !reduceMotion ? 1.25 : 1)
            .blur(radius: stage == .done && !reduceMotion ? 10 : 0)
            .opacity(stage == .done ? 0 : 1)
            .accessibilityHidden(!showsLock)
    }

    private var greeting: some View {
        Text(welcome.title)
            .font(.system(size: 32, weight: .black).width(.expanded))
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .foregroundStyle(SkrblaTheme.text(scheme))
            .frame(maxWidth: .infinity)
            // Podtitul visí pod nadpisem, ať ho neposune ze středu obrazovky.
            .overlay(alignment: .bottom) {
                Text(message ?? welcome.detail)
                    .font(.system(.subheadline, weight: .medium).width(.expanded))
                    .foregroundStyle(message == nil ? SkrblaTheme.text(scheme).opacity(0.85) : SkrblaTheme.danger)
                    .contentTransition(.opacity)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
                    .alignmentGuide(.bottom) { $0[.top] - 8 }
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 24)
            .accessibilityElement(children: .combine)
    }

    private var controls: some View {
        VStack(spacing: 6) {
            SkrblaPrimaryButton(
                title: method.isBiometric ? "Odemknout přes \(method.name)" : "Odemknout kódem",
                symbol: method.symbol
            ) {
                startAuthentication(with: method)
            }

            if method.isBiometric {
                Button("Použít kód zařízení") {
                    startAuthentication(with: .passcode)
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(SkrblaTheme.text(scheme).opacity(0.7))
                .frame(minHeight: 44)
            }
        }
    }

    // MARK: - Průběh

    private func run() async {
        method = DeviceUnlock.currentMethod()
        if coldStart {
            await waitForSmoothFrames()
            if !reduceMotion { hops += 1 }
            // Název vyskočí ve chvíli, kdy maskot dopadne.
            try? await Task.sleep(for: .milliseconds(reduceMotion ? 0 : 480))
            showsName = true
            try? await Task.sleep(for: .milliseconds(950))
            guard !Task.isCancelled else { return }
        }

        guard locked else {
            stage = .done
            await reveal()
            return
        }
        withAnimation(reduceMotion ? .easeInOut(duration: 0.25) : .spring(response: 0.5, dampingFraction: 0.86)) {
            showsLock = true
        }
        try? await Task.sleep(for: .milliseconds(coldStart ? 450 : 150))
        guard !Task.isCancelled else { return }
        stage = .waiting
    }

    /// Pod úvodem se zrovna staví zbytek aplikace a přes něj mizí systémová obrazovka.
    /// Animace začne, až je aplikace aktivní a hlavní vlákno v klidu, jinak by se ztratila.
    private func waitForSmoothFrames() async {
        let clock = ContinuousClock()
        let deadline = clock.now + .seconds(2)
        var smooth = 0
        while smooth < 8, clock.now < deadline, !Task.isCancelled {
            let start = clock.now
            try? await Task.sleep(for: .milliseconds(16))
            let calm = clock.now - start < .milliseconds(40)
            smooth = calm && UIApplication.shared.applicationState == .active ? smooth + 1 : 0
        }
        // Systémová obrazovka se ještě chvíli prolíná do naší.
        try? await Task.sleep(for: .milliseconds(200))
    }

    /// Sleduje se přes onChange: běžící úloha by četla scenePhase z doby, kdy vznikla,
    /// a při studeném startu by se ověření vůbec nespustilo.
    private var shouldAutoPrompt: Bool {
        locked && stage == .waiting && !autoPromptUsed && scenePhase == .active
    }

    private func startAuthentication(with requested: DeviceUnlock.Method) {
        guard stage == .waiting else { return }
        // Dostupnost se mohla změnit, třeba po zablokování Face ID.
        method = DeviceUnlock.currentMethod()
        let used = requested.isBiometric && !method.isBiometric ? method : requested
        stage = .authenticating
        message = nil

        Task {
            switch await DeviceUnlock.authenticate(with: used) {
            case .success:
                await finish()
            case .cancelled:
                stage = .waiting
            case .interrupted:
                stage = .waiting
                guard retriesLeft > 0 else { break }
                retriesLeft -= 1
                try? await Task.sleep(for: .milliseconds(400))
                // Mimo popředí počká na návrat, viz shouldAutoPrompt.
                autoPromptUsed = false
            case .wantsPasscode:
                stage = .waiting
                startAuthentication(with: .passcode)
            case .failed(let text):
                method = DeviceUnlock.currentMethod()
                message = text
                failureCount += 1
                stage = .waiting
            }
        }
    }

    private func finish() async {
        stage = .done
        successCount += 1
        try? await Task.sleep(for: .milliseconds(220))
        await reveal()
    }

    private func reveal() async {
        onDone()
        withAnimation(.easeInOut(duration: 0.45)) { isHidden = true }
        try? await Task.sleep(for: .milliseconds(500))
        onHidden()
    }
}

private struct Hop {
    var height: CGFloat = 1
    var lift: CGFloat = 0
    var tilt: Double = 0
}

private struct Shake: ViewModifier {
    let trigger: Int

    func body(content: Content) -> some View {
        content.keyframeAnimator(initialValue: CGFloat.zero, trigger: trigger) { view, shift in
            view.offset(x: shift)
        } keyframes: { _ in
            CubicKeyframe(-12, duration: 0.07)
            CubicKeyframe(11, duration: 0.09)
            CubicKeyframe(-7, duration: 0.08)
            CubicKeyframe(0, duration: 0.08)
        }
    }
}

#Preview("Start") {
    LaunchView(locked: false, onDone: {})
        .environmentObject(AuthState())
}

#Preview("Zámek") {
    LaunchView(locked: true, onDone: {})
        .environmentObject(AuthState())
}
