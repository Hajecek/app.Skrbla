//
//  LoginRequestView.swift
//  Skrbla
//
//  Někdo se přihlašuje na web a čeká, jestli ho telefon pustí. Správné je to číslo, které na webu svítí.
//

import SwiftUI

struct LoginRequestView: View {
    let requests: LoginRequests

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var width
    @Environment(\.verticalSizeClass) private var height
    @Environment(\.dynamicTypeSize) private var type
    @State private var picked: Int?
    @State private var isUp = false
    @ScaledMetric(relativeTo: .largeTitle) private var headline = 34
    @ScaledMetric(relativeTo: .largeTitle) private var digits = 46

    /// Žádost platí dvě minuty.
    private static let lifetime = 120.0

    var body: some View {
        GeometryReader { area in
            let size = min(330, area.size.height * 0.42) * (type.isAccessibilitySize ? 0.6 : 1)
            ScrollView {
                VStack(spacing: 0) {
                    Spacer(minLength: 12)
                    doorman(size)
                        // S otevřenou pusou vykoukne o kus výš.
                        .padding(.bottom, -size * (requests.stage == .approved || requests.stage == .denied ? 0.22 : 0.3))
                        .offset(y: isUp || reduceMotion ? 0 : size * 0.7)
                        .accessibilityHidden(true)
                    panel
                    if isCard { Spacer(minLength: 12) }
                }
                .frame(maxWidth: isCard ? 480 : .infinity)
                .frame(maxWidth: .infinity, minHeight: area.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.hidden)
            // Limetka sahá až pod spodní okraj.
            .scrollClipDisabled()
            .scrollEdgeEffectHidden(true, for: .all)
        }
        .skrblaBackground()
        .animation(reduceMotion ? nil : .spring(response: 0.4, dampingFraction: 0.86), value: requests.stage)
        .onAppear {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.62).delay(0.15)) { isUp = true }
        }
        .sensoryFeedback(trigger: requests.stage) { _, stage in
            switch stage {
            case .approved: .success
            case .wrong, .late: .error
            default: nil
            }
        }
        .task(id: requests.request?.id) {
            guard requests.request != nil else { return }
            try? await Task.sleep(for: .seconds(max(0, requests.expiresAt.timeIntervalSinceNow)))
            if !Task.isCancelled { requests.expire() }
        }
        .task(id: requests.stage) {
            guard requests.stage == .approved else { return }
            try? await Task.sleep(for: .seconds(1.8))
            if !Task.isCancelled { await requests.close() }
        }
    }

    private var isAsking: Bool { requests.stage == .asking || requests.stage == .sending }
    /// Na velkém displeji je panel karta uprostřed, na telefonu vyrůstá ze spodního okraje.
    private var isCard: Bool { width == .regular && height == .regular }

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
        case .denied: requests.request?.afterPassword == true ? "Heslo sice znal, ale přes tebe se nedostal." : "Dveře drží. A já taky."
        case .late: "Číslo už neplatí. Zazvoň znovu."
        }
    }

    // MARK: Vrátný

    /// Kouká přes hranu panelu. Koho nepustil, toho přistihl.
    @ViewBuilder
    private func doorman(_ size: CGFloat) -> some View {
        switch requests.stage {
        case .asking, .sending, .late: AgentMascot(size: size, hasBadge: false)
        case .approved: AgentMascot(size: size, feeling: .happy, hasBadge: false)
        case .wrong: AgentMascot(size: size, feeling: .puzzled, hasBadge: false)
        case .denied: ThiefMascot(size: size, hue: .degrees(120), look: CGSize(width: 0, height: 16), isCaught: true)
        }
    }

    // MARK: Panel

    private var panel: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.system(size: min(headline, 48), weight: .black).width(.expanded))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text(message)
                .font(.body.weight(.medium))
                .opacity(0.74)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
            Group {
                if isAsking { keys } else { result }
            }
            .padding(.top, 24)
            if isAsking { notes }
            if requests.stage != .approved { action.padding(.top, 24) }
        }
        .foregroundStyle(SkrblaTheme.ink)
        .frame(maxWidth: 480)
        .padding(.horizontal, 24)
        .padding(.top, 28)
        .padding(.bottom, isCard ? 24 : 12)
        .frame(maxWidth: .infinity)
        .background {
            if isCard {
                RoundedRectangle(cornerRadius: 40, style: .continuous).fill(SkrblaTheme.lime)
            } else {
                UnevenRoundedRectangle(topLeadingRadius: 40, topTrailingRadius: 40, style: .continuous)
                    .fill(SkrblaTheme.lime)
                    .padding(.bottom, -600)
            }
        }
    }

    /// Stejná tmavá dlaždice, na jaké svítí číslo na webu.
    private func tile(_ content: some View, height: CGFloat = 120) -> some View {
        content
            .font(.system(size: min(digits, 64), weight: .black))
            .monospacedDigit()
            .minimumScaleFactor(0.5)
            .lineLimit(1)
            .frame(maxWidth: .infinity, minHeight: height)
            .foregroundStyle(SkrblaTheme.lime)
            .background(SkrblaTheme.ink, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private var keys: some View {
        HStack(spacing: 10) {
            ForEach(requests.request?.choices ?? [], id: \.self) { number in
                Button {
                    picked = number
                    Task { await requests.choose(number) }
                } label: {
                    tile(Text(String(number)))
                        .opacity(requests.stage == .sending && picked != number ? 0.3 : 1)
                }
                .buttonStyle(SkrblaPressStyle())
            }
        }
        .disabled(requests.stage == .sending)
    }

    private var result: some View {
        Group {
            switch requests.stage {
            case .wrong:
                // Čára v barvě číslic by s nimi splynula.
                tile(Text(picked.map(String.init) ?? "")
                    .foregroundStyle(SkrblaTheme.lime.opacity(0.45))
                    .strikethrough(color: SkrblaTheme.lime))
            case .denied: tile(Image(systemName: "lock.fill"))
            case .late: tile(Image(systemName: "bell.slash.fill"))
            default: tile(Image(systemName: "lock.open.fill"), height: 202)
            }
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var notes: some View {
        timeLeft.padding(.top, 14)
        if requests.request?.known == false, requests.request?.target == "web" {
            Label("Tenhle prohlížeč vidím poprvé.", systemImage: "eye.fill")
                .font(.subheadline.weight(.semibold))
                .padding(.top, 16)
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

    /// Kolik ze dvou minut zbývá.
    private var timeLeft: some View {
        ProgressView(
            timerInterval: requests.expiresAt.addingTimeInterval(-Self.lifetime)...requests.expiresAt,
            countsDown: true,
            label: { EmptyView() },
            currentValueLabel: { EmptyView() }
        )
        .tint(SkrblaTheme.ink)
        .padding(.horizontal, 8)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var action: some View {
        switch requests.stage {
        case .asking, .sending:
            button("To nejsem já", color: Color(hex: 0xA3262A), background: .white) {
                picked = nil
                Task { await requests.deny() }
            }
            .disabled(requests.stage == .sending)
        default:
            button("Zavřít", color: .white, background: SkrblaTheme.ink) {
                Task { await requests.close() }
            }
        }
    }

    private func button(_ title: String, color: Color, background: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.headline)
                .foregroundStyle(color)
                .frame(maxWidth: .infinity, minHeight: 58)
                .background(background, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(SkrblaPressStyle())
    }
}

// MARK: - Okno

/// Žádost má vlastní okno, aby ležela i nad otevřenými panely. Kryt obsahu (`PrivacyCover`) je ještě nad ní.
@MainActor
final class LoginRequestWindow {
    static let shared = LoginRequestWindow()

    private var window: UIWindow?

    /// Zámek ji schová hned, jinak se rozplyne.
    func setVisible(_ isVisible: Bool, animated: Bool) {
        guard isVisible else {
            guard let closing = window else { return }
            window = nil
            guard animated else {
                closing.isHidden = true
                return
            }
            closing.isUserInteractionEnabled = false
            UIView.animate(withDuration: 0.25) { closing.alpha = 0 } completion: { _ in closing.isHidden = true }
            return
        }
        guard window == nil,
              let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first
        else { return }

        // Klávesnice by ležela přes tlačítka.
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        let opened = UIWindow(windowScene: scene)
        opened.overrideUserInterfaceStyle = scene.keyWindow?.traitCollection.userInterfaceStyle ?? .unspecified
        opened.windowLevel = .alert
        let host = UIHostingController(rootView: LoginRequestView(requests: .shared))
        host.view.accessibilityViewIsModal = true
        opened.rootViewController = host
        opened.alpha = 0
        opened.isHidden = false
        UIView.animate(withDuration: 0.25) { opened.alpha = 1 }
        UIAccessibility.post(notification: .screenChanged, argument: nil)
        window = opened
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
