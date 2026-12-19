//
//  LockedContent.swift
//  Skrbla
//
//  Systémový panel leží nad zámkem aplikace i nad PrivacyScreen. Tenhle modifikátor
//  jeho obsah na pozadí a po zamčení zakryje a po zamčení ho bez animace zavře.
//

import SwiftUI

private struct LockedContent: ViewModifier {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.sessionUnlocked) private var sessionUnlocked
    @Environment(\.dismiss) private var dismiss

    func body(content: Content) -> some View {
        content
            .overlay {
                if scenePhase == .background || !sessionUnlocked {
                    ZStack {
                        Color.black
                        PrivacyScreen()
                    }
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
