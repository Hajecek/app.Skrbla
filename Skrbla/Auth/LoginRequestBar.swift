//
//  LoginRequestBar.swift
//  Skrbla
//
//  Shrnutá žádost o přihlášení: čeká v liště nad taby a obrazovka se do ní stáhne i zpátky rozvine.
//

import SwiftUI

struct LoginRequestBar: View {
    let requests: LoginRequests

    private var isLate: Bool { requests.stage == .late }

    var body: some View {
        Button { requests.restore() } label: {
            HStack(spacing: 10) {
                doorman
                VStack(alignment: .leading, spacing: 0) {
                    Text(isLate ? "Zvonek utichl" : "Jsi to ty?")
                        .font(.subheadline.weight(.bold))
                    Text(isLate ? "Číslo už neplatí" : requests.request?.device ?? "")
                        .font(.caption)
                        // Šedá by se na skle nad barevnou kartou ztratila.
                        .opacity(0.75)
                }
                .lineLimit(1)
                Spacer(minLength: 8)
                if !isLate {
                    LoginClock(expiresAt: requests.expiresAt, calm: SkrblaTheme.lime)
                        .font(.system(size: 15, weight: .black).width(.expanded))
                        .padding(.horizontal, 12)
                        .frame(height: 30)
                        .background(SkrblaTheme.ink, in: Capsule())
                }
            }
            .padding(.leading, 6)
            .padding(.trailing, 10)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        // Konec tahu si vezme lišta tabů, proto už během něj.
        .highPriorityGesture(DragGesture(minimumDistance: 8, coordinateSpace: .global).onChanged { drag in
            if requests.isMinimized, drag.translation.height < -16 { requests.restore() }
        })
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { LoginRequestWindow.shared.barFrame = $0 }
        .task(id: requests.stage) {
            guard isLate else { return }
            try? await Task.sleep(for: .seconds(4))
            if !Task.isCancelled { await requests.close() }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(isLate ? "Zvonek utichl, číslo už neplatí" : "Čeká přihlášení, \(requests.request?.device ?? "")")
        .accessibilityHint("Otevře potvrzení přihlášení")
        .accessibilityAddTraits(.isButton)
    }

    /// Vrátný v kroužku, který se s časem uzavírá.
    private var doorman: some View {
        ZStack {
            Circle().fill(Color(hex: 0x15231F))
            AgentMascot(size: 30, hasBadge: false)
                .offset(y: 4)
                .saturation(isLate ? 0 : 1)
                .clipShape(Circle())
            if !isLate {
                TimelineView(.periodic(from: .now, by: 1)) { line in
                    let left = requests.expiresAt.timeIntervalSince(line.date)
                    Circle()
                        .trim(from: 0, to: min(1, max(0, left / LoginRequests.lifetime)))
                        .stroke(
                            left <= LoginDoor.hurry ? SkrblaTheme.coral : SkrblaTheme.lime,
                            style: StrokeStyle(lineWidth: 3, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                        .animation(.linear(duration: 1), value: left)
                }
            }
        }
        .frame(width: 36, height: 36)
    }
}

/// Lišta nad taby. iOS 26.0 prázdnou neumí schovat, tam ji zastoupí `LoginRequestFallbackBar`.
struct LoginRequestAccessory: ViewModifier {
    @State private var requests = LoginRequests.shared

    func body(content: Content) -> some View {
        if #available(iOS 26.1, *) {
            content.tabViewBottomAccessory(isEnabled: requests.isMinimized) { LoginRequestBar(requests: requests) }
        } else {
            content
        }
    }
}

struct LoginRequestFallbackBar: View {
    @State private var requests = LoginRequests.shared

    static let height: CGFloat = 48

    var body: some View {
        if #unavailable(iOS 26.1), requests.isMinimized {
            LoginRequestBar(requests: requests)
                .frame(height: Self.height)
                .glassEffect(.regular.interactive(), in: Capsule())
                .padding(.horizontal, 21)
                .padding(.bottom, 58)
                .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}

// MARK: - Stažení do lišty

extension Animation {
    static let barDocking = Animation.spring(response: 0.46, dampingFraction: 0.84)
}

/// Obrazovka se za prstem zmenší na kartu a po puštění dosedne do lišty nad taby.
struct BarDocking: ViewModifier, Animatable {
    var progress: CGFloat
    var pull: CGFloat
    let screen: CGSize
    let bar: CGRect
    /// Při omezeném pohybu se obrazovka jen prolne.
    let onlyFades: Bool

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(progress, pull) }
        set { (progress, pull) = (newValue.first, newValue.second) }
    }

    private var docked: CGFloat { min(1, max(0, progress)) }
    private var isWhole: Bool { progress <= 0 && pull <= 0 }

    /// Karta pod prstem: čím níž, tím menší.
    private var card: CGRect {
        let share = min(1, max(0, pull) / max(1, screen.height))
        let scale = 1 - 0.34 * share
        return CGRect(
            x: screen.width * (1 - scale) / 2, y: pull * 0.9, width: screen.width * scale, height: screen.height * scale
        )
    }

    private var frame: CGRect {
        func mix(_ a: CGFloat, _ b: CGFloat, _ share: CGFloat) -> CGFloat { a + (b - a) * share }
        return CGRect(
            x: mix(card.minX, bar.minX, docked), y: mix(card.minY, bar.minY, docked),
            width: mix(card.width, bar.width, docked), height: mix(card.height, bar.height, docked)
        )
    }

    func body(content: Content) -> some View {
        let frame = onlyFades ? CGRect(origin: .zero, size: screen) : frame
        let scale = frame.width / max(1, screen.width)
        // V nízkém okně zůstane vidět vrátný, ne prázdný horní okraj.
        let lift = -0.24 * screen.height * scale * docked
        let radius = isWhole || onlyFades ? 0 : 52 + (bar.height / 2 - 52) * docked

        content
            .scaleEffect(scale, anchor: .topLeading)
            .offset(y: onlyFades ? 0 : lift)
            .frame(width: frame.width, height: frame.height, alignment: .topLeading)
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            // Pod ní už stojí skutečná lišta.
            .opacity(onlyFades ? 1 - docked : 1 - min(1, max(0, (docked - 0.6) / 0.36)))
            .shadow(color: .black.opacity(isWhole ? 0 : 0.28), radius: 28, y: 10)
            .offset(x: frame.minX, y: frame.minY)
            .frame(width: screen.width, height: screen.height, alignment: .topLeading)
            .background {
                Color.black
                    .opacity(isWhole || onlyFades ? 0 : 0.4 * (1 - docked) * (1 - min(1, pull / 500)))
                    .allowsHitTesting(false)
            }
    }
}
