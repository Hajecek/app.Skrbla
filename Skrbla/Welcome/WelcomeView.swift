//
//  WelcomeView.swift
//  Skrbla
//
//  První obrazovka bez účtu: nahoře scéna s maskoty ze dvou dob, dole přihlášení. Po startu
//  aplikace přebírá maskota z úvodní obrazovky, přihlášení vyjede, až ho díra protáhne tunelem.
//

import SwiftUI

struct WelcomeView: View {
    /// Přihlášeno a maskoti se doradovali, obrazovka se může odebrat.
    let onFinished: () -> Void

    @EnvironmentObject private var authState: AuthState
    @Environment(\.launchCoverShown) private var launchCoverShown
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver

    @State private var director = WelcomeDirector()
    @State private var page = WelcomePanel.Page.providers
    @State private var area = CGRect.zero
    @State private var panelHeight: CGFloat = 0
    @State private var showsPanel = false
    /// Obrazovka se objevila pod úvodem, tedy hned po startu aplikace.
    @State private var isLaunch = false

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            WelcomePanel(
                page: $page,
                maxHeight: area.height * 0.68,
                onPrivate: { director.isCovered = $0 },
                onBusy: { director.isBusy = $0 },
                onFailure: { director.refuse() }
            )
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: {
                panelHeight = $0
                placeFloor()
            }
            // Vyjede zespodu, okraj navíc schová i jeho stín.
            .offset(y: showsPanel || reduceMotion ? 0 : panelHeight + 120)
            .opacity(showsPanel || !reduceMotion ? 1 : 0)
            .accessibilityHidden(!showsPanel)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: {
            // Klávesnice výšku zmenší, takže panel vždy nechá místo i maskotům.
            area = $0
            director.top = $0.minY
            placeFloor()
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
            if isCovered { isLaunch = true }
            // Bez pohybu se úvod rozplyne rovnou do hotové scény.
            if !isCovered || reduceMotion { begin() }
        }
        .task(id: launchCoverShown) {
            // Kdyby se scéna z nějakého důvodu zasekla, přihlásit se jde i tak.
            guard !launchCoverShown else { return }
            try? await Task.sleep(for: .seconds(9))
            if !Task.isCancelled { showsPanel = true }
        }
        .task(id: authState.isLoggedIn) {
            guard authState.isLoggedIn else { return director.settle() }
            director.celebrate()
            try? await Task.sleep(for: .milliseconds(reduceMotion ? 250 : 950))
            if !Task.isCancelled { onFinished() }
        }
        .allowsHitTesting(!authState.isLoggedIn)
    }

    /// Podlaha scény je horní hrana panelu, i když ještě čeká pod obrazovkou.
    private func placeFloor() {
        // Než panel změří obsah, má nulovou výšku.
        if panelHeight > 1 { director.targetFloor = area.maxY - panelHeight }
    }

    private func begin() {
        director.onReady = {
            // Volá se uprostřed kreslení snímku, stav se smí změnit až po něm.
            Task { @MainActor in
                withAnimation(reduceMotion ? .easeInOut(duration: 0.3) : .spring(response: 0.5, dampingFraction: 0.72)) {
                    showsPanel = true
                }
            }
        }
        // Kdo obrazovku nevidí, na úvod čekat nemusí.
        let afterLaunch = isLaunch && !voiceOver
        guard !reduceMotion else { return director.start(afterLaunch: afterLaunch) }
        Task {
            // Maskot zatím stojí stejně jako na úvodní obrazovce. Po odhlášení se nečeká.
            if afterLaunch { await WelcomeWarmUp.run() }
            director.start(afterLaunch: afterLaunch)
        }
    }
}

#Preview {
    WelcomeView {}
        .environmentObject(AuthState())
}
