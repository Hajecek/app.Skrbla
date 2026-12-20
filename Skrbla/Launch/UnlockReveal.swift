//
//  UnlockReveal.swift
//  Skrbla
//
//  Příchod stránky po odemčení. Vlny na pozadí tečou dál ze zámku beze změny,
//  obsah na nich po částech vyjede zdola.
//

import SwiftUI

private struct UnlockReveal: ViewModifier {
    let order: Int
    let distance: CGFloat

    @Environment(\.sessionUnlocked) private var sessionUnlocked
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let moves = !sessionUnlocked && !reduceMotion
        content
            .scaleEffect(moves ? 0.94 : 1)
            .offset(y: moves ? distance : 0)
            .blur(radius: moves ? 10 : 0)
            .opacity(sessionUnlocked ? 1 : 0)
            // Při zamčení se obsah schová hned, animuje se jen odemčení.
            .animation(sessionUnlocked ? reveal : nil, value: sessionUnlocked)
    }

    private var reveal: Animation {
        reduceMotion
            ? .easeOut(duration: 0.3)
            : .spring(response: 0.6, dampingFraction: 0.78).delay(Double(order) * 0.07)
    }
}

extension View {
    /// Část stránky, která se po odemčení objeví jako `order`-tá v pořadí.
    func revealsOnUnlock(_ order: Int, distance: CGFloat = 70) -> some View {
        modifier(UnlockReveal(order: order, distance: distance))
    }
}

/// Částka, která se po odemčení dopočítá na svou hodnotu. Pozdější změny ukáže rovnou.
struct UnlockCounter<Content: View>: View {
    var start: Double = 0
    let value: Double
    let order: Int
    @ViewBuilder let content: (Double) -> Content

    @Environment(\.sessionUnlocked) private var sessionUnlocked
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        CountingContent(
            progress: sessionUnlocked || reduceMotion ? 1 : 0,
            start: start,
            value: value,
            content: content
        )
        .animation(
            sessionUnlocked ? .easeOut(duration: 0.9).delay(0.1 + Double(order) * 0.07) : nil,
            value: sessionUnlocked
        )
    }
}

private struct CountingContent<Content: View>: View, Animatable {
    var progress: Double
    let start: Double
    let value: Double
    let content: (Double) -> Content

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        content(progress >= 1 ? value : start + (value - start) * progress)
    }
}
