//
//  PlusRevealTransition.swift
//  Skrbla
//
//  Obrazovka přidání se rozvine v kruhu z pluska ve spodní liště a při zavření se do něj stáhne.
//

import SwiftUI

private struct PlusCircle: Shape {
    var progress: CGFloat

    /// Vzdálenost středu pluska od spodního okraje bezpečné oblasti.
    private static let plusOffset: CGFloat = 17
    private static let plusRadius: CGFloat = 20

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        // Rezerva pokryje i pozadí, které sahá mimo bezpečnou oblast.
        let fullRadius = hypot(rect.width / 2, rect.height) + 120
        let radius = max(0, Self.plusRadius + (fullRadius - Self.plusRadius) * progress)
        let center = CGPoint(x: rect.midX, y: rect.maxY - Self.plusOffset)
        return Path(ellipseIn: CGRect(
            x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2
        ))
    }
}

private struct PlusReveal: ViewModifier, Animatable {
    var progress: CGFloat

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        content
            // Začíná o kousek větší, aby se u okrajů neukázala mezera.
            .scaleEffect(1.12 - 0.12 * progress, anchor: .bottom)
            .overlay {
                // Limetkové plus se nejdřív rozroste a pak se promění v obrazovku.
                SkrblaTheme.lime
                    .ignoresSafeArea()
                    .opacity(max(0, min(1, 1.15 - progress * 2.4)))
                    .allowsHitTesting(false)
            }
            .clipShape(PlusCircle(progress: progress))
    }
}

extension AnyTransition {
    static var plusReveal: AnyTransition {
        .modifier(active: PlusReveal(progress: 0), identity: PlusReveal(progress: 1))
            // Až úplně malý kruh se prolne do pluska.
            .combined(with: .asymmetric(
                insertion: .identity,
                removal: .opacity.animation(.easeIn(duration: 0.12).delay(0.3))
            ))
    }
}
