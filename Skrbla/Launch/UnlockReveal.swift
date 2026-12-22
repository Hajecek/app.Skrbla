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

extension View {
    /// Částka, jejíž číslice se po odemčení jedna po druhé vynoří. Hodnota je od začátku konečná,
    /// nic se nepočítá: záporný zůstatek by jinak běžel přes nulu a výdaj by od ní odtikával.
    func amountRevealsOnUnlock(_ order: Int) -> some View {
        modifier(AmountUnlockReveal(order: order))
    }
}

private struct AmountUnlockReveal: ViewModifier {
    let order: Int

    @Environment(\.sessionUnlocked) private var sessionUnlocked
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .textRenderer(DigitRiseRenderer(progress: sessionUnlocked || reduceMotion ? 1 : 0))
            .animation(
                sessionUnlocked && !reduceMotion ? .linear(duration: 0.85).delay(0.12 + Double(order) * 0.07) : nil,
                value: sessionUnlocked
            )
    }
}

/// Znaky zleva doprava vyjedou zdola, zaostří se a měkce dosednou.
private struct DigitRiseRenderer: TextRenderer, Animatable {
    /// Čas celé animace; dosednutí si každý znak počítá sám.
    var progress: Double

    /// Jakou část celkového času trvá příchod jednoho znaku.
    private static let glyphShare = 0.6

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    /// Rozjeté a rozostřené znaky přesahují řádek, bez okraje by se ořízly.
    var displayPadding: EdgeInsets { EdgeInsets(top: 16, leading: 12, bottom: 40, trailing: 12) }

    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        guard progress < 1 else {
            for line in layout { context.draw(line) }
            return
        }

        let glyphs = layout.flatMap { $0 }.flatMap { $0 }
        let step = (1 - Self.glyphShare) / Double(max(glyphs.count - 1, 1))
        for (index, glyph) in glyphs.enumerated() {
            let time = min(max((progress - Double(index) * step) / Self.glyphShare, 0), 1)
            guard time > 0 else { continue }

            var copy = context
            copy.opacity = min(time * 2.5, 1)
            copy.addFilter(.blur(radius: 6 * pow(1 - time, 3)))
            copy.translateBy(x: 0, y: glyph.typographicBounds.ascent * 0.7 * (1 - Self.settle(time)))
            copy.draw(glyph, options: .disablesSubpixelQuantization)
        }
    }

    /// Doběh s nepatrným přejetím cíle.
    private static func settle(_ time: Double) -> Double {
        let overshoot = 1.2
        let rest = time - 1
        return 1 + (overshoot + 1) * pow(rest, 3) + overshoot * pow(rest, 2)
    }
}
