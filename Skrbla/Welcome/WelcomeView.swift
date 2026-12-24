//
//  WelcomeView.swift
//  Skrbla
//
//  První obrazovka bez účtu: nahoře scéna se strojem času, dole přihlášení.
//

import SwiftUI

struct WelcomeView: View {
    /// Přihlášeno a maskoti se doradovali, obrazovka se může odebrat.
    let onFinished: () -> Void

    @EnvironmentObject private var authState: AuthState
    @Environment(\.launchCoverShown) private var launchCoverShown
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var director = WelcomeDirector()
    @State private var page = WelcomePanel.Page.providers
    @State private var available: CGFloat = 0

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            WelcomePanel(
                page: $page,
                maxHeight: available * 0.68,
                onPrivate: { director.isCovered = $0 },
                onBusy: { director.isBusy = $0 },
                onFailure: { director.refuse() }
            )
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: {
                // Než panel změří obsah, má nulovou výšku.
                if $0.height > 1 { director.targetFloor = $0.minY }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: {
            // Klávesnice výšku zmenší, takže panel vždy nechá místo i maskotům.
            available = $0.height
            director.top = $0.minY
        }
        .background {
            WelcomeScene(director: director)
                .onGeometryChange(for: CGSize.self) { $0.size } action: { director.size = $0 }
                .ignoresSafeArea()
        }
        .overlay(alignment: .top) {
            // Scéna je pro VoiceOver skrytá, název ale zazní.
            Color.clear.frame(height: 44)
                .accessibilityElement()
                .accessibilityLabel("Vítej ve Skrble")
                .accessibilityAddTraits(.isHeader)
                .allowsHitTesting(false)
        }
        .onChange(of: reduceMotion, initial: true) { director.isCalm = reduceMotion }
        .onChange(of: launchCoverShown, initial: true) { _, isCovered in
            if !isCovered { director.start() }
        }
        .task(id: authState.isLoggedIn) {
            guard authState.isLoggedIn else { return director.settle() }
            director.celebrate()
            try? await Task.sleep(for: .milliseconds(reduceMotion ? 250 : 950))
            if !Task.isCancelled { onFinished() }
        }
        .allowsHitTesting(!authState.isLoggedIn)
    }
}

#Preview {
    WelcomeView {}
        .environmentObject(AuthState())
}
