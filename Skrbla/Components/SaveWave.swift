//
//  SaveWave.swift
//  Skrbla
//
//  Uložení transakce: z tlačítka vyletí mince, vlna za ní odnese formulář a mince dopadne jako fajfka.
//  Se zapnutým spořením z ní pak odpadnou drobné do kapsičky.
//

import DistortionWavesKit
import SwiftUI
import UIKit

/// Vlna se zvedne od tlačítka uložení, odnese formulář do potvrzení a to se rozplyne do aplikace.
///
/// Formulář obsahuje UIKit pohledy a sklo, které shader neprožene, proto vlna ohýbá snímek okna.
/// Běží ve vlastním okně, takže se formulář pod ní může hned zavřít.
@MainActor
enum SaveWave {
    private static var window: UIWindow?
    private static var resignObserver: (any NSObjectProtocol)?

    /// - Parameters:
    ///   - source: rámeček tlačítka v souřadnicích okna.
    ///   - deposit: co se z výdaje odložilo, server odpoví během animace. `nil` = spoření je vypnuté nebo nebylo co odložit.
    static func play(
        from source: CGRect, expense: Expense, message: String, deposit: Task<PocketDeposit?, Never>, scheme: ColorScheme
    ) {
        guard window == nil, let scene, let key = scene.keyWindow else {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            return
        }

        let snapshot = UIGraphicsImageRenderer(bounds: key.bounds).image { _ in
            key.drawHierarchy(in: key.bounds, afterScreenUpdates: false)
        }
        show(SaveWaveView(
            snapshot: snapshot, source: source, expense: expense, message: message, answer: deposit, onDone: stop
        ), in: scene) { overlay in
            overlay.overrideUserInterfaceStyle = scheme == .dark ? .dark : .light
            overlay.accessibilityViewIsModal = true
        }
    }

    /// Jen drobné do kapsičky, když výdaj přibyl bez formuláře. Aplikace se dá dál ovládat.
    static func play(_ deposit: PocketDeposit?) {
        guard let deposit, window == nil, let scene else { return }
        show(PocketDropView(deposit: deposit, onDone: stop), in: scene) { $0.isUserInteractionEnabled = false }
    }

    private static var scene: UIWindowScene? {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
    }

    private static func show(_ view: some View, in scene: UIWindowScene, setUp: (UIWindow) -> Void) {
        let host = UIHostingController(rootView: view)
        host.view.backgroundColor = .clear
        host.safeAreaRegions = []

        let overlay = UIWindow(windowScene: scene)
        // Nad panely, ale pod krytem soukromí (`PrivacyCover`).
        overlay.windowLevel = .alert
        overlay.backgroundColor = .clear
        overlay.rootViewController = host
        setUp(overlay)
        overlay.isHidden = false
        window = overlay

        // Na vlně je vidět částka, po návratu nesmí ležet nad zámkem aplikace.
        resignObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.willResignActiveNotification, object: nil, queue: .main
        ) { _ in
            MainActor.assumeIsolated { stop() }
        }
    }

    private static func stop() {
        window?.isHidden = true
        window = nil
        resignObserver.map(NotificationCenter.default.removeObserver)
        resignObserver = nil
    }
}

struct SaveWaveView: View {
    let snapshot: UIImage
    let source: CGRect
    let expense: Expense
    let message: String
    let answer: Task<PocketDeposit?, Never>
    let onDone: () -> Void

    @State private var isRevealed = false
    /// Drobné, které zrovna padají do kapsičky.
    @State private var deposit: PocketDeposit?
    @State private var phase = Phase.waiting
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    enum Phase: Int, Comparable {
        /// Vlna se teprve stahuje k tlačítku, mince letí, dopadla, vše odchází.
        case waiting, flying, landed, leaving

        static func < (a: Phase, b: Phase) -> Bool { a.rawValue < b.rawValue }
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                DistortionWave(
                    isRevealed: isRevealed,
                    source: source,
                    style: .saving(expense.kind),
                    onLaunch: { _ in launch() }
                ) {
                    Image(uiImage: snapshot)
                        .resizable()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } revealed: {
                    SkrblaTheme.background(colorScheme)
                        .overlay { CategoryGlow(color: expense.category.color) }
                }
                .opacity(phase == .leaving ? 0 : 1)
                .animation(.easeInOut(duration: 0.5), value: phase == .leaving)

                // Leží nad vlnou, aby ji shader neohýbal a mince letěla před ní.
                SavedReceipt(expense: expense, message: message, phase: phase, source: source, screen: geometry.size)
                    // Uvolní místo kapsičce pod sebou.
                    .offset(y: deposit == nil ? 0 : -geometry.size.height * 0.125)
                    .animation(.spring(duration: 0.55, bounce: 0.2), value: deposit)

                if let deposit {
                    PocketDrop(
                        deposit: deposit,
                        // Konec částky, od středu horního okraje kapsičky.
                        origin: CGSize(width: 66, height: 178 - geometry.size.height * 0.485),
                        isLeaving: phase == .leaving
                    )
                    .padding(.bottom, geometry.size.height * 0.14)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                }
            }
        }
        .ignoresSafeArea()
        .contentShape(Rectangle())
        // Kdo nechce čekat, potvrzení klepnutím zavře.
        .onTapGesture { if phase == .landed { leave() } }
        .sensoryFeedback(.impact(weight: .light, intensity: 0.6), trigger: isRevealed)
        .sensoryFeedback(.success, trigger: phase >= .landed)
        .task {
            // První snímek si vlna předkreslí, spuštění hned by se zaseklo.
            try? await Task.sleep(for: .milliseconds(200))
            isRevealed = true
            if reduceMotion { launch() }
        }
    }

    private func launch() {
        guard phase == .waiting else { return }
        phase = .flying
        AccessibilityNotification.Announcement(message).post()
        Task {
            try? await Task.sleep(for: .seconds(reduceMotion ? 0 : 0.5))
            phase = .landed
            // Nejdřív se napočítá částka, pak z ní teprve odpadnou drobné.
            try? await Task.sleep(for: .seconds(0.8))
            let found = await answer.value
            guard phase == .landed else { return }
            if let found {
                deposit = found
                AccessibilityNotification.Announcement(PocketDrop.spokenText(found)).post()
            }
            try? await Task.sleep(for: .seconds(found == nil ? 1.1 : PocketDrop.duration))
            leave()
        }
    }

    private func leave() {
        guard phase == .landed else { return }
        phase = .leaving
        Task {
            try? await Task.sleep(for: .seconds(0.6))
            onDone()
        }
    }
}

/// Kapsička nad spodním okrajem aplikace.
private struct PocketDropView: View {
    let deposit: PocketDeposit
    let onDone: () -> Void

    @State private var isLeaving = false

    var body: some View {
        PocketDrop(deposit: deposit, origin: CGSize(width: 54, height: -190), isLeaving: isLeaving)
            .shadow(color: .black.opacity(0.3), radius: 24, y: 12)
            .padding(.bottom, 120)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            .task {
                AccessibilityNotification.Announcement(PocketDrop.spokenText(deposit)).post()
                try? await Task.sleep(for: .seconds(PocketDrop.duration))
                isLeaving = true
                try? await Task.sleep(for: .seconds(0.4))
                onDone()
            }
    }
}

private extension DistortionWaveStyle {
    /// Vlna vzhůru od tlačítka: výdaj v barvách vln ze zadávání částky, příjem v barvách vln z Domů.
    static func saving(_ kind: ExpenseKind) -> DistortionWaveStyle {
        var style = DistortionWaveStyle.vertical
        style.travel = 2.1
        style.amplitude = 40
        style.aberration = 0.9
        style.strength = 1
        style.rimStrength = 0.9
        style.particleCount = 110
        style.particleSize = 2.1
        style.palette = kind == .income
            ? DistortionWavePalette(
                colors: [0xC6F21A, 0x5E9C34, 0x1FB58A, 0x8FD8C6, 0x5D82E4, 0x4434B0, 0xA5D67F].map { DistortionWaveColor(hex: $0) },
                ahead: DistortionWaveColor(hex: 0xE9FF9A),
                behind: DistortionWaveColor(hex: 0x1FB58A)
            )
            : DistortionWavePalette(
                colors: [0xE9B44A, 0xF08C4A, 0xE8587E, 0xA23AA8, 0x6B35B8, 0xE8587E, 0xC6F21A].map { DistortionWaveColor(hex: $0) },
                ahead: DistortionWaveColor(hex: 0xFFE2A8),
                behind: DistortionWaveColor(hex: 0xE8587E)
            )
        return style
    }
}

/// Mince s částkou a názvem uprostřed obrazovky.
private struct SavedReceipt: View {
    let expense: Expense
    let message: String
    let phase: SaveWaveView.Phase
    let source: CGRect
    let screen: CGSize

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    private static let coinSize: CGFloat = 116

    private var hasLanded: Bool { phase >= .landed }
    private var isLeaving: Bool { phase == .leaving }

    var body: some View {
        VStack(spacing: 24) {
            coin
            VStack(spacing: 10) {
                CountingAmount(value: hasLanded ? expense.amount : 0, expense: expense)
                    .font(.system(size: 54, weight: .bold))
                    .foregroundStyle(SkrblaTheme.amount(expense.kind, colorScheme))
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.75), value: hasLanded)
                    .modifier(Rise(isShown: hasLanded, delay: 0))
                Text(message)
                    .font(.system(size: 22, weight: .black).width(.expanded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .modifier(Rise(isShown: hasLanded, delay: 0.1))
                Label(expense.title, systemImage: expense.category.systemImage)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 34)
                    .background(expense.category.color.opacity(0.25), in: Capsule())
                    .padding(.top, 4)
                    .modifier(Rise(isShown: hasLanded, delay: 0.18))
            }
            .scaleEffect(isLeaving && !reduceMotion ? 0.92 : 1)
            .opacity(isLeaving ? 0 : 1)
            .animation(.easeIn(duration: 0.25), value: isLeaving)
        }
        .foregroundStyle(SkrblaTheme.text(colorScheme))
        .padding(.horizontal, 32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
    }

    private var coin: some View {
        SpinningCoin(
            flight: phase >= .flying ? 1 : 0,
            exit: isLeaving && !reduceMotion ? 1 : 0,
            // Tlačítko je pod středem obrazovky, mince o kousek nad ním.
            start: CGSize(width: source.midX - screen.width / 2, height: source.midY - screen.height / 2 + 90),
            // Příjem odletí nahoru k zůstatku, výdaj odpadne.
            end: expense.kind == .income ? -screen.height * 0.6 : screen.height * 0.75,
            category: expense.category,
            hasLanded: hasLanded,
            isFlat: reduceMotion
        )
        .animation(reduceMotion ? .easeOut(duration: 0.3) : .spring(duration: 0.8, bounce: 0.32), value: phase >= .flying)
        .animation(.easeIn(duration: 0.5), value: isLeaving)
        .opacity(reduceMotion && isLeaving ? 0 : 1)
        .frame(width: Self.coinSize, height: Self.coinSize)
        .background {
            ring(SkrblaTheme.lime, delay: 0)
            ring(expense.category.color, delay: 0.14)
        }
        .background {
            Circle()
                .fill(RadialGradient(
                    colors: [SkrblaTheme.lime.opacity(0.34), SkrblaTheme.mint.opacity(0.12), .clear],
                    center: .center, startRadius: 10, endRadius: 210
                ))
                .frame(width: 420, height: 420)
                .scaleEffect(hasLanded ? 1 : 0.3)
                .opacity(hasLanded && !isLeaving ? 1 : 0)
                .animation(.easeOut(duration: isLeaving ? 0.3 : 0.9), value: phase)
        }
        .overlay {
            // Příjem padá, už když velká mince letí, aby dopadly spolu.
            CoinBurst(kind: expense.kind, trigger: phase >= (expense.kind == .income ? .flying : .landed) ? 1 : 0, reach: 56)
                .opacity(isLeaving ? 0 : 1)
        }
        .accessibilityHidden(true)
    }

    /// Kruh, který se při dopadu rozběhne od mince.
    private func ring(_ color: Color, delay: Double) -> some View {
        Circle()
            .stroke(color, lineWidth: 3)
            .keyframeAnimator(initialValue: Ring(), trigger: hasLanded) { view, ring in
                view.scaleEffect(ring.scale).opacity(reduceMotion ? 0 : ring.opacity)
            } keyframes: { _ in
                KeyframeTrack(\.scale) {
                    LinearKeyframe(0.9, duration: delay)
                    CubicKeyframe(2.6, duration: 0.9)
                }
                KeyframeTrack(\.opacity) {
                    LinearKeyframe(0, duration: delay)
                    LinearKeyframe(0.9, duration: 0.05)
                    CubicKeyframe(0, duration: 0.85)
                }
            }
    }

    private struct Ring {
        var scale: CGFloat = 0.9
        var opacity: Double = 0
    }
}

/// Mince: líc má barvu a ikonu kategorie, rub je limetkový s fajfkou. Dopadne rubem nahoru.
private struct SpinningCoin: View, Animatable {
    /// 0 u tlačítka, 1 na místě; pružina ji nechá o kousek přeletět.
    var flight: Double
    /// 0 na místě, 1 mimo obrazovku.
    var exit: Double
    let start: CGSize
    let end: CGFloat
    let category: ExpenseCategory
    let hasLanded: Bool
    let isFlat: Bool

    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(flight, exit) }
        set { (flight, exit) = (newValue.first, newValue.second) }
    }

    var body: some View {
        let angle = isFlat ? 180 : flight * 900 + exit * 540
        let radians = angle * .pi / 180
        let isBack = cos(radians) < 0
        let edge = 9 * sin(radians)
        let color = isBack ? SkrblaTheme.primary : category.color
        ZStack {
            // Hrana mince, vidět je jen při otáčení.
            Circle()
                .fill(color.mix(with: .black, by: 0.45))
                .offset(x: isBack ? -edge : edge)
            Circle().fill(color.gradient)
            Circle().strokeBorder(.white.opacity(0.28), lineWidth: 3).padding(7)
            if isBack {
                Checkmark()
                    .trim(from: 0, to: hasLanded ? 1 : 0)
                    .stroke(SkrblaTheme.ink, style: StrokeStyle(lineWidth: 10, lineCap: .round, lineJoin: .round))
                    .frame(width: 46, height: 35)
                    .offset(y: 1)
                    // Rub je vidět zezadu, bez převrácení by fajfka byla zrcadlově.
                    .scaleEffect(x: -1)
                    .animation(.easeOut(duration: 0.3), value: hasLanded)
            } else {
                Image(systemName: category.systemImage)
                    .font(.system(size: 46, weight: .semibold))
                    .foregroundStyle(.white)
            }
        }
        .rotation3DEffect(.degrees(angle), axis: (0, 1, 0), perspective: 0.4)
        .scaleEffect(isFlat ? 1 : (0.3 + 0.7 * flight) * (1 - 0.45 * exit))
        .offset(
            x: isFlat ? 0 : start.width * (1 - flight),
            y: isFlat ? 0 : start.height * (1 - flight) + end * exit
        )
        .opacity(min(1, flight * 6))
    }
}

/// Částka, která se napočítá od nuly.
private struct CountingAmount: View, Animatable {
    var value: Double
    let expense: Expense

    var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    var body: some View {
        Text(value >= expense.amount
            ? SkrblaTheme.formatSignedAmount(expense)
            : expense.kind.signedPrefix + SkrblaTheme.formatCurrency(value.rounded(.down)))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.5)
    }
}

/// Text vyjede a zaostří se.
private struct Rise: ViewModifier {
    let isShown: Bool
    let delay: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let isMoving = !isShown && !reduceMotion
        content
            .scaleEffect(isMoving ? 0.8 : 1)
            .offset(y: isMoving ? 22 : 0)
            .blur(radius: isMoving ? 8 : 0)
            .opacity(isShown ? 1 : 0)
            .animation(reduceMotion ? .easeOut(duration: 0.3) : .spring(duration: 0.5, bounce: 0.3).delay(delay), value: isShown)
    }
}

/// Fajfka jako tah, aby se dala dokreslit přes `trim`.
private struct Checkmark: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.midY))
            path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.36, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        }
    }
}
