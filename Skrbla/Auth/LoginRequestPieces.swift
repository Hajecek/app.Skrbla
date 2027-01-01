//
//  LoginRequestPieces.swift
//  Skrbla
//
//  Z čeho se skládá panel potvrzení: klávesy s čísly, tlačítko se zlodějíčkem, zámek a zápis vrátného.
//

import SwiftUI

/// Klávesa s hranou, pod prstem se opravdu zmáčkne. Je tmavá jako dlaždice s číslem na webu.
struct LoginKeyStyle: ButtonStyle {
    /// Zůstane zmáčknutá, dokud server neodpoví.
    let isHeld: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let travel: CGFloat = 8

    func makeBody(configuration: Configuration) -> some View {
        let isDown = configuration.isPressed || isHeld
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        configuration.label
            .background {
                shape
                    .fill(LinearGradient(
                        colors: [Color(hex: 0x25332D), SkrblaTheme.ink], startPoint: .top, endPoint: .bottom
                    ))
                    .overlay { shape.strokeBorder(.white.opacity(0.1), lineWidth: 1) }
            }
            .offset(y: isDown ? Self.travel - 2 : 0)
            .padding(.bottom, Self.travel)
            .background {
                shape.fill(SkrblaTheme.ink.mix(with: SkrblaTheme.limeDeep, by: 0.42)).padding(.top, Self.travel)
            }
            .contentShape(shape)
            // Jen stisk. Roztažení vybrané klávesy řídí obrazovka, jinak by šířka předběhla polohu.
            .animation(reduceMotion ? nil : .spring(response: 0.22, dampingFraction: 0.6), value: configuration.isPressed)
            .sensoryFeedback(.impact(weight: .medium), trigger: configuration.isPressed) { _, isPressed in isPressed }
    }
}

/// „To nejsem já“: za tlačítkem vykukuje zlodějíček a pod prstem se schová.
struct StrangerButtonStyle: ButtonStyle {
    let isBusy: Bool
    let isUp: Bool

    /// Kolik ze zlodějíčka kouká nad tlačítko.
    private static let peek: CGFloat = 52

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        let isHiding = configuration.isPressed || isBusy
        HStack(spacing: 12) {
            Image(systemName: "hand.raised.fill")
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 38, height: 38)
                .background(Color(hex: 0xC8303E), in: Circle())
                .rotationEffect(.degrees(isHiding && !reduceMotion ? -14 : 0))
            configuration.label
            Spacer(minLength: 8)
            if isBusy {
                ProgressView().tint(SkrblaTheme.ink)
            } else {
                Image(systemName: "chevron.right").font(.subheadline.weight(.bold)).opacity(0.35)
            }
        }
        .padding(.leading, 11)
        .padding(.trailing, 20)
        .frame(maxWidth: .infinity, minHeight: 60)
        .foregroundStyle(SkrblaTheme.ink)
        .background(.white, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .background(alignment: .topTrailing) {
            ThiefMascot(size: 92, hue: .degrees(120), look: CGSize(width: -18, height: 14))
                .modifier(Sneak(isOn: !reduceMotion && !isHiding))
                .rotationEffect(.degrees(7))
                .offset(y: isHiding || !isUp ? Self.peek + 6 : 0)
                // Pod tlačítkem už by z něj koukal spodek.
                .frame(width: 110, height: Self.peek + 30, alignment: .top)
                .clipped()
                .offset(x: -26, y: -Self.peek)
                .animation(reduceMotion ? nil : .spring(duration: 0.4, bounce: 0.4), value: isHiding)
                .animation(reduceMotion ? nil : .spring(duration: 0.6, bounce: 0.45).delay(0.9), value: isUp)
                .accessibilityHidden(true)
        }
        .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
        .animation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.7), value: configuration.isPressed)
    }

    /// Občas se přikrčí a zase vykoukne.
    private struct Sneak: ViewModifier {
        let isOn: Bool

        func body(content: Content) -> some View {
            content.phaseAnimator([CGFloat(0), 0, 13, 0]) { view, dip in
                view.offset(y: isOn ? dip : 0)
            } animation: { dip in dip > 0 ? .easeIn(duration: 0.18) : .spring(duration: 1.3, bounce: 0.35) }
        }
    }
}

/// Zavřený zámek na klávese cvakne a otevře se.
struct LoginLock: View {
    @State private var isOpen = false

    var body: some View {
        Image(systemName: isOpen ? "lock.open.fill" : "lock.fill")
            .font(.system(size: 64, weight: .black))
            .contentTransition(.symbolEffect(.replace))
            .symbolEffect(.bounce, value: isOpen)
            .task {
                try? await Task.sleep(for: .seconds(0.3))
                withAnimation { isOpen = true }
            }
            .accessibilityHidden(true)
    }
}

/// Zatřese hlavou, když číslo nesedí.
struct Jolt: ViewModifier {
    let trigger: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.keyframeAnimator(initialValue: CGFloat.zero, trigger: trigger) { view, shift in
            view.offset(x: shift)
        } keyframes: { _ in
            let reach: CGFloat = trigger && !reduceMotion ? 12 : 0
            CubicKeyframe(-reach, duration: 0.07)
            CubicKeyframe(reach, duration: 0.09)
            CubicKeyframe(-reach * 0.6, duration: 0.09)
            CubicKeyframe(reach * 0.4, duration: 0.08)
            SpringKeyframe(0, duration: 0.3, spring: .snappy)
        }
    }
}

/// Zápis vrátného: kdo zvonil, kdy, a jak dopadl.
struct LoginLogCard: View {
    let device: String
    let verdict: String
    /// Barva panelu, na kterém karta leží.
    let color: Color
    let onStamp: () -> Void

    @State private var isStamped = false
    @State private var time = Date.now
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                Image(systemName: Self.symbol(for: device))
                    .font(.system(size: 22, weight: .semibold))
                    .frame(width: 46, height: 46)
                    .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(device).font(.headline).lineLimit(2)
                    Text("Dnes v \(time.formatted(.dateTime.hour().minute().locale(Locale(identifier: "cs_CZ"))))")
                        .font(.subheadline)
                        .opacity(0.65)
                }
            }
            .foregroundStyle(.white)
            stamp.frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(SkrblaTheme.ink, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(device), \(verdict)")
        .task {
            try? await Task.sleep(for: .seconds(reduceMotion ? 0 : 0.85))
            guard !Task.isCancelled else { return }
            withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .easeIn(duration: 0.16)) { isStamped = true }
            try? await Task.sleep(for: .seconds(0.15))
            if !Task.isCancelled { onStamp() }
        }
    }

    private var stamp: some View {
        Text(verdict.uppercased())
            .font(.system(size: 21, weight: .black).width(.expanded))
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .foregroundStyle(color)
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .overlay { RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(color, lineWidth: 3.5) }
            .rotationEffect(.degrees(-4))
            .scaleEffect(isStamped || reduceMotion ? 1 : 2.6)
            .opacity(isStamped ? 1 : 0)
            .dynamicTypeSize(.large)
    }

    /// Web posílá „Safari na Macu“ nebo „Chrome na Windows“.
    static func symbol(for device: String) -> String {
        let name = device.lowercased()
        if name.contains("iphone") { return "iphone" }
        if name.contains("ipad") { return "ipad" }
        if name.contains("android") { return "smartphone" }
        if name.contains("mac") { return "macbook" }
        return "desktopcomputer"
    }
}
