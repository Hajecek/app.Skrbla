//
//  LoginRequestView.swift
//  Skrbla
//
//  Někdo se přihlašuje na web a čeká, jestli ho telefon pustí. Správné je to číslo, které na webu svítí.
//

import SwiftUI

struct LoginRequestView: View {
    let requests: LoginRequests

    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var picked: Int?
    @ScaledMetric(relativeTo: .largeTitle) private var digits = 40

    var body: some View {
        GeometryReader { area in
            ScrollView {
                VStack(spacing: 0) {
                    Spacer(minLength: 16)
                    AgentMascot(size: 190)
                        .accessibilityHidden(true)
                    VStack(spacing: 10) {
                        Text(title)
                            .font(.system(size: 30, weight: .black).width(.expanded))
                            .accessibilityAddTraits(.isHeader)
                        Text(message)
                            .font(.body.weight(.medium))
                            .foregroundStyle(SkrblaTheme.text(scheme).opacity(0.7))
                    }
                    .multilineTextAlignment(.center)
                    .padding(.top, 20)
                    if isAsking { question.padding(.top, 28) }
                    Spacer(minLength: 28)
                    footer
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 12)
                .frame(maxWidth: 440)
                .frame(maxWidth: .infinity, minHeight: area.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.hidden)
        }
        .skrblaBackground()
        .animation(reduceMotion ? nil : .spring(response: 0.4, dampingFraction: 0.86), value: requests.stage)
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

    private var title: String {
        switch requests.stage {
        case .asking, .sending: "Jsi to ty?"
        case .approved: "Jen pojď dál"
        case .wrong: "Tohle tam nesvítí"
        case .denied: "Nikdo neprošel"
        case .late: "Už je pozdě"
        }
    }

    private var message: String {
        switch requests.stage {
        case .asking, .sending: "\(requests.request?.device ?? "") chce dovnitř.\nJaké číslo tam svítí?"
        case .approved: "Vrať se, dveře jsou otevřené."
        case .wrong: "Radši jsem nikoho nepustil. Zkus to znovu."
        case .denied: requests.request?.afterPassword == true ? "Ani se správným heslem." : "Dveře zůstaly zavřené."
        case .late: "Žádost už neplatí. Pošli si novou."
        }
    }

    private var question: some View {
        VStack(spacing: 16) {
            HStack(spacing: 12) {
                ForEach(requests.request?.choices ?? [], id: \.self) { number in
                    Button {
                        picked = number
                        Task { await requests.choose(number) }
                    } label: {
                        Text(String(number))
                            .font(.system(size: min(digits, 60), weight: .black))
                            .monospacedDigit()
                            .minimumScaleFactor(0.5)
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, minHeight: 104)
                            .foregroundStyle(SkrblaTheme.ink)
                            .background(SkrblaTheme.lime, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                            .opacity(requests.stage == .sending && picked != number ? 0.35 : 1)
                    }
                    .buttonStyle(SkrblaPressStyle())
                }
            }
            .disabled(requests.stage == .sending)

            if requests.request?.known == false, requests.request?.target == "web" {
                Label("Tenhle prohlížeč vidím poprvé.", systemImage: "eye")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(SkrblaTheme.text(scheme).opacity(0.7))
            }
            if let failure = requests.failure { SkrblaFailureNote(message: failure) }
        }
    }

    @ViewBuilder
    private var footer: some View {
        switch requests.stage {
        case .asking, .sending:
            Button {
                picked = nil
                Task { await requests.deny() }
            } label: {
                Text("To nejsem já")
                    .font(.headline)
                    .foregroundStyle(SkrblaTheme.danger)
                    .frame(maxWidth: .infinity, minHeight: 58)
                    .background(SkrblaTheme.danger.opacity(0.12), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            }
            .buttonStyle(SkrblaPressStyle())
            .disabled(requests.stage == .sending)
        case .approved:
            Color.clear.frame(height: 58)
        case .wrong, .denied, .late:
            SkrblaPrimaryButton(title: "Zavřít", symbol: "xmark") {
                Task { await requests.close() }
            }
        }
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
