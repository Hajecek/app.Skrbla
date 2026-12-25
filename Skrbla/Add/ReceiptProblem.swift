//
//  ReceiptProblem.swift
//  Skrbla
//
//  Proč se účtenka nepřečetla a co s tím jde dělat. Ukazuje se pod maskotem místo skenu.
//

import SwiftUI

enum ReceiptProblem: Equatable {
    /// Server neodpověděl nebo skončil chybou, stejnou fotku jde poslat znovu.
    case failed(String)
    /// Fotku nejde otevřít.
    case unopened(String)
    /// Server si ceny ze špatné fotky domýšlí, nebo žádné položky nenašel.
    case unclear(ReceiptRead)

    /// `nil` = účtenka je v pořádku.
    init?(_ receipt: ReceiptRead) {
        if receipt.isLegible, !receipt.items.isEmpty { return nil }
        self = .unclear(receipt)
    }

    init(_ error: Error) {
        if let problem = error as? ChatMediaProblem {
            self = .unopened(problem.detail)
        } else {
            self = .failed(error.localizedDescription)
        }
    }

    var title: String {
        switch self {
        case .failed: "Sken se nepovedl"
        case .unopened: "Fotku nejde otevřít"
        case .unclear(let receipt): receipt.isLegible ? "Na fotce nejsou položky" : "Fotka je špatně čitelná"
        }
    }

    var detail: String {
        switch self {
        case .failed(let message), .unopened(let message): message
        case .unclear(let receipt):
            if receipt.isLegible {
                "Vyfoť celou účtenku, nebo položky přidej ručně."
            } else if receipt.items.isEmpty {
                "Vyfoť účtenku zblízka, rovně a na světle."
            } else {
                "Některé ceny můžou být špatně. Vyfoť účtenku znovu, nebo položky projdi."
            }
        }
    }

    /// Jak se u toho maskot tváří.
    var feeling: Feeling {
        if case .unclear = self { .puzzled } else { .beaten }
    }

    /// Čím mu svítí brýle.
    var light: Color {
        if case .unclear = self { SkrblaTheme.mustard } else { SkrblaTheme.coral }
    }
}

/// Vysvětlení a tlačítka pod scénou.
struct ReceiptProblemPanel: View {
    let problem: ReceiptProblem
    let onRetry: () -> Void
    let onShoot: () -> Void
    let onPick: () -> Void
    /// Pokračovat s tím, co se přečetlo.
    let onContinue: (ReceiptRead) -> Void

    @Environment(\.verticalSizeClass) private var height
    @AccessibilityFocusState private var isFocused: Bool

    var body: some View {
        // Na šířku by tlačítka pod sebou nenechala místo textu.
        let isLow = height == .compact
        let row = isLow ? AnyLayout(HStackLayout(spacing: 12)) : AnyLayout(VStackLayout(spacing: 12))
        VStack(spacing: 24) {
            // Velké písmo se na nízký displej nevejde celé.
            ViewThatFits(in: .vertical) {
                texts
                ScrollView { texts }
            }
            row { buttons }
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 16)
        .frame(maxWidth: isLow ? 640 : 440)
        .onAppear { isFocused = true }
    }

    private var texts: some View {
        VStack(spacing: 8) {
            Text(problem.title)
                .font(.title2.weight(.bold))
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused($isFocused)
            Text(problem.detail).foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private var buttons: some View {
        switch problem {
        case .failed:
            ReceiptButton(title: "Zkusit znovu", systemImage: "arrow.clockwise", action: onRetry)
            another(isProminent: false)
        case .unopened:
            pick(isProminent: true)
        case .unclear(let receipt):
            another(isProminent: true)
            ReceiptButton(
                title: receipt.items.isEmpty ? "Přidat položky ručně" : "Projít položky",
                systemImage: receipt.items.isEmpty ? "plus" : "list.bullet", isProminent: false
            ) { onContinue(receipt) }
        }
    }

    /// Nová fotka, v simulátoru jen z galerie.
    @ViewBuilder
    private func another(isProminent: Bool) -> some View {
        if ReceiptCamera.isSupported {
            ReceiptButton(title: "Vyfotit znovu", systemImage: "camera.fill", isProminent: isProminent, action: onShoot)
        } else {
            pick(isProminent: isProminent)
        }
    }

    private func pick(isProminent: Bool) -> some View {
        ReceiptButton(title: "Vybrat jinou fotku", systemImage: "photo", isProminent: isProminent, action: onPick)
    }
}
