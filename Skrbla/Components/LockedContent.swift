//
//  LockedContent.swift
//  Skrbla
//
//  Systémový panel leží nad zámkem aplikace. Tenhle modifikátor jeho obsah po zamčení
//  zakryje a panel bez animace zavře. Mimo popředí kryje celou aplikaci PrivacyCover.
//

import SwiftUI

private struct LockedContent: ViewModifier {
    @Environment(\.sessionUnlocked) private var sessionUnlocked
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dismiss) private var dismiss

    func body(content: Content) -> some View {
        content
            .overlay {
                if !sessionUnlocked {
                    // Bez maskota: při návratu by se zdvojil s tím ze systémového snímku.
                    SkrblaTheme.background(scheme)
                        .ignoresSafeArea()
                        .transition(.identity)
                }
            }
            .onChange(of: sessionUnlocked) { _, isUnlocked in
                guard !isUnlocked else { return }
                withTransaction(\.disablesAnimations, true) { dismiss() }
            }
    }
}

extension View {
    /// Povinné pro obsah každého `sheet` s údaji uživatele.
    func hiddenWhenLocked() -> some View {
        modifier(LockedContent())
    }
}
