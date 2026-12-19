//
//  OnboardingView.swift
//  Skrbla
//

import LocalAuthentication
import SwiftUI
import UserNotifications

struct OnboardingView: View {
    var onFinish: () -> Void = {}

    @EnvironmentObject private var appDelegate: AppDelegate
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @State private var step = 0
    @State private var busy = false
    @State private var error: String?
    @State private var biometryVerified = false

    private var current: OnboardingStep { OnboardingStep(rawValue: step) ?? .welcome }
    private var biometrySymbol: String {
        let context = LAContext()
        _ = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        switch context.biometryType {
        case .touchID: return "touchid"
        case .opticID: return "opticid"
        default: return "faceid"
        }
    }

    private var biometryName: String {
        switch biometrySymbol {
        case "touchid": return "Touch ID"
        case "opticid": return "Optic ID"
        default: return "Face ID"
        }
    }

    private var biometryAvailable: Bool {
        LAContext().canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                progress
                    .padding(.top, 12)
                    .padding(.horizontal, 18)
                ZStack {
                    page
                        .id(step)
                        .transition(pageTransition)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
                actions
                    .padding(.horizontal, 28)
                    .padding(.top, 8)
                    .padding(.bottom, 12)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { OnboardingGlow(step: step, reduceMotion: reduceMotion) }
            .skrblaBackground()
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbar {
                if step > 0 {
                    ToolbarItem(placement: .topBarLeading) {
                        Button(action: back) {
                            Image(systemName: "chevron.backward")
                                .font(.body.weight(.semibold))
                        }
                        .disabled(busy)
                        .accessibilityLabel("Zpět")
                    }
                }
                ToolbarItem(placement: .principal) { SkrblaMark(size: 26) }
            }
        }
        .interactiveDismissDisabled()
        .sensoryFeedback(.selection, trigger: step)
        .onChange(of: step) { _, new in
            if OnboardingStep(rawValue: new) != .biometrics { biometryVerified = false }
        }
    }

    private var pageTransition: AnyTransition {
        reduceMotion
            ? .opacity
            : .asymmetric(
                insertion: .opacity.combined(with: .offset(x: 36)),
                removal: .opacity.combined(with: .offset(x: -28))
            )
    }

    private var progress: some View {
        HStack(spacing: 6) {
            ForEach(OnboardingStep.allCases, id: \.rawValue) { item in
                Capsule()
                    .fill(item.rawValue <= step ? SkrblaTheme.primary : Color.primary.opacity(0.1))
                    .frame(maxWidth: .infinity)
                    .frame(height: 5)
            }
        }
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity, alignment: .center)
        .animation(reduceMotion ? nil : .spring(response: 0.4, dampingFraction: 0.78), value: step)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Průběh úvodu")
        .accessibilityValue("\(step + 1) / \(OnboardingStep.allCases.count)")
    }

    private var page: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                OnboardingArtwork(step: current, symbol: biometrySymbol, verified: biometryVerified)
                    .frame(maxWidth: .infinity)
                    .frame(height: 236)
                VStack(alignment: .leading, spacing: 14) {
                    Text(current.title)
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                        .tracking(-0.8)
                        .foregroundStyle(SkrblaTheme.text(scheme))
                        .fixedSize(horizontal: false, vertical: true)
                    Text(current.body)
                        .font(.body)
                        .foregroundStyle(SkrblaTheme.text(scheme).opacity(0.92))
                        .lineSpacing(4)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, 8)
                if current == .welcome { OnboardingFeatureGrid() }
                if current == .biometrics {
                    SkrblaStatusBadge(
                        title: biometryName,
                        symbol: biometryAvailable ? "checkmark.shield" : "info.circle"
                    )
                }
                if current == .ready { OnboardingRecap() }
                if let error { SkrblaFailureNote(message: error) }
            }
            .padding(.horizontal, 28)
            .padding(.top, 18)
            .padding(.bottom, 8)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.hidden)
    }

    private var actions: some View {
        VStack(spacing: 8) {
            SkrblaPrimaryButton(
                title: current.action,
                symbol: current == .ready ? "checkmark" : "arrow.right",
                busy: busy,
                enabled: current != .biometrics || biometryAvailable
            ) {
                Task { await primary() }
            }
            if current.allowsSkip {
                Button("Teď ne") { next() }
                    .font(.subheadline.weight(.medium))
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .disabled(busy)
            }
        }
        .frame(maxWidth: 520)
        .frame(maxWidth: .infinity)
    }

    private func back() {
        guard step > 0, !busy else { return }
        error = nil
        move { step -= 1 }
    }

    private func next() {
        error = nil
        let last = OnboardingStep.allCases.count - 1
        move {
            if step < last {
                step += 1
            } else {
                onFinish()
            }
        }
    }

    private func move(_ change: () -> Void) {
        withAnimation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.86), change)
    }

    private func primary() async {
        switch current {
        case .alerts, .biometrics:
            await action()
        default:
            next()
        }
    }

    private func action() async {
        guard !busy else { return }
        busy = true
        let started = step
        defer { busy = false }
        do {
            switch OnboardingStep(rawValue: started) {
            case .alerts:
                let granted = try await UNUserNotificationCenter.current()
                    .requestAuthorization(options: [.alert, .badge, .sound])
                UserDefaults.standard.set(granted, forKey: "Skrbla.notificationsEnabled")
                if granted {
                    appDelegate.preparePushNotifications()
                }
            case .biometrics:
                let context = LAContext()
                _ = try await context.evaluatePolicy(
                    .deviceOwnerAuthenticationWithBiometrics,
                    localizedReason: "Ověř se, ať Skrbla pozná, že jsi to ty."
                )
                UserDefaults.standard.set(true, forKey: "Skrbla.biometricsEnabled")
                biometryVerified = true
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                if !reduceMotion { try? await Task.sleep(for: .milliseconds(450)) }
            default:
                break
            }
            guard step == started else { return }
            next()
        } catch {
            guard step == started else { return }
            if let local = error as? LAError, local.code == .userCancel || local.code == .appCancel || local.code == .systemCancel {
                return
            }
            self.error = "Tohle se teď nepovedlo. Můžeš to přeskočit a zapnout později."
        }
    }
}

private enum OnboardingMotion {
    static var plays: Bool { ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil }
}

private enum OnboardingStep: Int, CaseIterable {
    case welcome, expenses, subscriptions, budget, alerts, biometrics, ready

    var title: String {
        switch self {
        case .welcome: return "Peníze na jednom místě"
        case .expenses: return "Výdaj za pár vteřin"
        case .subscriptions: return "Předplatná pod kontrolou"
        case .budget: return "Rozpočet, který drží"
        case .alerts: return "Připomenutí v pravý čas"
        case .biometrics: return "Odemkni obličejem nebo prstem"
        case .ready: return "Můžeš začít"
        }
    }

    var body: String {
        switch self {
        case .welcome:
            return "Skrbla drží výdaje, předplatná a rozpočet pohromadě. Rychle, přehledně a ve tvém zařízení."
        case .expenses:
            return "Zapiš částku ručně, hlasem nebo z účtenky. Kategorie a datum jsou hned v historii."
        case .subscriptions:
            return "Uvidíš, co se obnovuje a kolik tě to stojí každý měsíc, než to uteče."
        case .budget:
            return "Sleduj, kolik zbývá, a drž měsíční rytmus bez tabulek a složitých nastavení."
        case .alerts:
            return "Skrbla tě upozorní na obnovu předplatného a na to, když se blížíš limitu."
        case .biometrics:
            return "Při návratu do aplikace ověříme, že jsi to ty. Údaje zůstanou v zařízení."
        case .ready:
            return "Účet je připravený. Výdaje, předplatná i rozpočet máš po ruce."
        }
    }

    var action: String {
        switch self {
        case .welcome, .expenses, .subscriptions, .budget: return "Pokračovat"
        case .alerts: return "Zapnout upozornění"
        case .biometrics: return "Zapnout ověření"
        case .ready: return "Jdeme na to"
        }
    }

    var allowsSkip: Bool { self == .alerts || self == .biometrics }
}

private struct OnboardingArtwork: View {
    let step: OnboardingStep
    var symbol: String
    var verified: Bool

    var body: some View {
        switch step {
        case .welcome: WelcomeArt()
        case .expenses: ExpenseArt()
        case .subscriptions: SubscriptionArt()
        case .budget: BudgetArt()
        case .alerts: AlertArt()
        case .biometrics: BiometryArt(symbol: symbol, verified: verified)
        case .ready: ReadyArt()
        }
    }
}

private struct WelcomeArt: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var animate: Bool { !reduceMotion && OnboardingMotion.plays }

    var body: some View {
        TimelineView(.animation(minimumInterval: animate ? 1.0 / 30.0 : 60, paused: !animate)) { timeline in
            let time = animate ? timeline.date.timeIntervalSinceReferenceDate : 0
            ZStack {
                Circle()
                    .stroke(SkrblaTheme.primary.opacity(0.45), style: StrokeStyle(lineWidth: 1.5, dash: [7, 9]))
                    .frame(width: 214, height: 214)
                    .rotationEffect(.degrees(time * 16))
                Circle()
                    .stroke(SkrblaTheme.secondary.opacity(0.28), lineWidth: 10)
                    .frame(width: 176, height: 176)
                Image(systemName: "creditcard.fill")
                    .font(.system(size: 54, weight: .semibold))
                    .foregroundStyle(SkrblaTheme.primary)
                    .offset(y: sin(time * 1.5) * 7)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .accessibilityHidden(true)
    }
}

private struct ExpenseArt: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var selected = false
    private let rows = [("Káva", "89 Kč"), ("Jízdenka", "40 Kč"), ("Nákup", "640 Kč")]

    var body: some View {
        VStack(spacing: 10) {
            ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                let on = selected && index == 2
                HStack {
                    Text(row.0).font(.headline)
                    Spacer()
                    Text(row.1).font(.headline.monospacedDigit())
                    Image(systemName: on ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(on ? SkrblaTheme.slate : Color.primary.opacity(0.28))
                }
                .padding(.horizontal, 16)
                .frame(maxWidth: .infinity, minHeight: 52)
                .foregroundStyle(on ? SkrblaTheme.slate : .primary)
                .background(on ? SkrblaTheme.primary : Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .scaleEffect(on && !reduceMotion ? 1.03 : 1)
            }
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task {
            if reduceMotion { selected = true; return }
            try? await Task.sleep(for: .milliseconds(320))
            withAnimation(.spring(response: 0.45, dampingFraction: 0.72)) { selected = true }
        }
        .accessibilityHidden(true)
    }
}

private struct SubscriptionArt: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false
    private let items = [("music.note", "Hudba"), ("play.tv", "Video"), ("cloud", "Úložiště")]

    var body: some View {
        VStack(spacing: 10) {
            ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                HStack(spacing: 12) {
                    Image(systemName: item.0)
                        .frame(width: 28)
                        .foregroundStyle(SkrblaTheme.primaryDeep)
                    Text(item.1).font(.headline)
                    Spacer()
                    Text("měsíčně")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 16)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .opacity(shown || reduceMotion ? 1 : 0)
                .offset(y: shown || reduceMotion ? 0 : 12)
                .animation(reduceMotion ? nil : .spring(response: 0.45, dampingFraction: 0.8).delay(Double(index) * 0.08), value: shown)
            }
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task { shown = true }
        .accessibilityHidden(true)
    }
}

private struct BudgetArt: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var lit = 0

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "chart.bar.fill")
                .font(.system(size: 48, weight: .semibold))
                .foregroundStyle(SkrblaTheme.primary)
                .scaleEffect(lit > 0 ? 1 : 0.86)
            HStack(spacing: 10) {
                ForEach(0..<7, id: \.self) { index in
                    Capsule()
                        .fill(index < lit ? SkrblaTheme.primary : Color.primary.opacity(0.08))
                        .frame(width: 16, height: index < lit ? 40 : 26)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task {
            let target = 5
            if reduceMotion { lit = target; return }
            for value in 1...target {
                try? await Task.sleep(for: .milliseconds(140))
                guard !Task.isCancelled else { return }
                withAnimation(.spring(response: 0.34, dampingFraction: 0.68)) { lit = value }
            }
        }
        .accessibilityHidden(true)
    }
}

private struct AlertArt: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showCard = false
    private var animate: Bool { !reduceMotion && OnboardingMotion.plays }

    var body: some View {
        TimelineView(.animation(minimumInterval: animate ? 1.0 / 30.0 : 60, paused: !animate)) { timeline in
            let wobble = animate ? sin(timeline.date.timeIntervalSinceReferenceDate * 2.6) * 7 : 0
            VStack(spacing: 16) {
                Image(systemName: "bell.badge.fill")
                    .font(.system(size: 56, weight: .light))
                    .foregroundStyle(SkrblaTheme.primary)
                    .rotationEffect(.degrees(wobble), anchor: .top)
                SkrblaCard {
                    HStack(spacing: 12) {
                        Image(systemName: "repeat").font(.title3).foregroundStyle(SkrblaTheme.secondary)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Předplatné se obnoví").font(.headline)
                            Text("Hudba · za 2 dny").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                .offset(y: showCard || reduceMotion ? 0 : 18)
                .opacity(showCard || reduceMotion ? 1 : 0)
            }
        }
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task {
            withAnimation(reduceMotion ? nil : .spring(response: 0.55, dampingFraction: 0.8).delay(0.12)) { showCard = true }
        }
        .accessibilityHidden(true)
    }
}

private struct BiometryArt: View {
    var symbol: String
    var verified: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 40, style: .continuous)
                .fill(SkrblaTheme.primary.opacity(0.14))
                .frame(width: 148, height: 148)
            Image(systemName: verified ? "checkmark" : symbol)
                .font(.system(size: verified ? 52 : 62, weight: .light))
                .foregroundStyle(SkrblaTheme.primary)
                .contentTransition(.symbolEffect(.replace))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(reduceMotion ? nil : .spring(response: 0.4, dampingFraction: 0.8), value: verified)
        .accessibilityHidden(true)
    }
}

private struct ReadyArt: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drawn = false

    var body: some View {
        ZStack {
            Circle()
                .stroke(SkrblaTheme.primary.opacity(0.22), lineWidth: 14)
                .frame(width: 168, height: 168)
                .scaleEffect(drawn || reduceMotion ? 1 : 0.7)
            Circle()
                .trim(from: 0, to: drawn || reduceMotion ? 1 : 0.08)
                .stroke(SkrblaTheme.primary, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                .frame(width: 168, height: 168)
                .rotationEffect(.degrees(-90))
            Image(systemName: "checkmark")
                .font(.system(size: 54, weight: .semibold))
                .foregroundStyle(SkrblaTheme.primary)
                .scaleEffect(drawn || reduceMotion ? 1 : 0.4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task {
            withAnimation(reduceMotion ? nil : .spring(response: 0.7, dampingFraction: 0.72)) { drawn = true }
        }
        .accessibilityHidden(true)
    }
}

private struct OnboardingFeatureGrid: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false
    private let items: [(String, String)] = [
        ("creditcard", "Výdaje"),
        ("repeat", "Předplatná"),
        ("chart.pie", "Rozpočet"),
        ("list.bullet.rectangle", "Historie")
    ]

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
            ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                Label(item.1, systemImage: item.0)
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 46, alignment: .leading)
                    .padding(.horizontal, 12)
                    .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .opacity(shown || reduceMotion ? 1 : 0)
                    .offset(y: shown || reduceMotion ? 0 : 12)
                    .animation(reduceMotion ? nil : .spring(response: 0.45, dampingFraction: 0.8).delay(Double(index) * 0.06), value: shown)
            }
        }
        .task { shown = true }
    }
}

private struct OnboardingRecap: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = 0
    private let items = ["Výdaje", "Předplatná", "Rozpočet", "Historie"]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(items.enumerated()), id: \.offset) { index, key in
                HStack(spacing: 10) {
                    Image(systemName: index < shown ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(index < shown ? SkrblaTheme.primaryDeep : Color.primary.opacity(0.25))
                    Text(key).font(.subheadline.weight(.semibold))
                }
                .opacity(index < shown || reduceMotion ? 1 : 0.35)
            }
        }
        .task {
            if reduceMotion { shown = items.count; return }
            for value in 1...items.count {
                try? await Task.sleep(for: .milliseconds(120))
                guard !Task.isCancelled else { return }
                withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) { shown = value }
            }
        }
    }
}

private struct OnboardingGlow: View {
    var step: Int
    var reduceMotion: Bool
    private var animate: Bool { !reduceMotion && OnboardingMotion.plays }

    var body: some View {
        TimelineView(.animation(minimumInterval: animate ? 1.0 / 30.0 : 60, paused: !animate)) { timeline in
            let drift = animate ? sin(timeline.date.timeIntervalSinceReferenceDate / 2.8) * 18 : 0
            ZStack {
                Circle()
                    .fill(SkrblaTheme.primary.opacity(0.22))
                    .frame(width: 260, height: 260)
                    .blur(radius: 48)
                    .offset(x: 130 + drift, y: -230)
                Circle()
                    .fill(SkrblaTheme.secondary.opacity(0.16))
                    .frame(width: 210, height: 210)
                    .blur(radius: 42)
                    .offset(x: -150, y: 60 - drift + CGFloat(step * 6))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

#Preview {
    OnboardingView()
        .environmentObject(AppDelegate())
}
