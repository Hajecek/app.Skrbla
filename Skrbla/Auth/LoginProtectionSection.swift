//
//  LoginProtectionSection.swift
//  Skrbla
//
//  Nastavení: přihlášení heslem ještě potvrzuje telefon.
//

import SwiftUI

struct LoginProtectionSection: View {
    @State private var protection = LoginProtection.shared
    @EnvironmentObject private var appDelegate: AppDelegate

    var body: some View {
        // Účet přes Apple nebo Google heslo nemá, není co chránit.
        if protection.isAvailable {
            Section {
                Toggle(isOn: Binding(
                    get: { protection.isOn },
                    set: { isOn in Task { isOn ? await protection.turnOn() : await protection.turnOff() } }
                )) {
                    Label("Potvrzovat v telefonu", systemImage: "lock.iphone")
                }
                .disabled(protection.isBusy)
                .sheet(item: Binding(
                    get: { protection.recoveryCode.map(RecoveryCode.init) },
                    set: { protection.recoveryCode = $0?.text }
                )) { code in
                    RecoveryCodeView(code: code.text).hiddenWhenLocked()
                }
                .alert("Nejde to přepnout", isPresented: Binding(
                    get: { protection.failure != nil }, set: { if !$0 { protection.failure = nil } }
                )) {
                    Button("OK", role: .cancel) {}
                } message: {
                    Text(protection.failure ?? "")
                }

                if protection.isOn {
                    Button("Nový záchranný kód") { Task { await protection.turnOn() } }
                        .disabled(protection.isBusy)
                }
            } header: {
                Text("Přihlášení heslem")
            } footer: {
                Text(protection.isOn && !appDelegate.areNotificationsOn
                    ? "Oznámení máš vypnutá, žádost o přihlášení najdeš až tady ve Skrble."
                    : "Ukradené heslo pak zloději nestačí. Musel by ti vzít i telefon.")
            }
        }
    }
}

private struct RecoveryCode: Identifiable {
    let text: String
    var id: String { text }
}

/// Podruhé už se kód zobrazit nedá, server z něj zná jen otisk.
struct RecoveryCodeView: View {
    let code: String

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @State private var isCopied = false

    var body: some View {
        VStack(spacing: 20) {
            VStack(spacing: 10) {
                Text("Schovej si klíč")
                    .font(.system(size: 28, weight: .black).width(.expanded))
                    .accessibilityAddTraits(.isHeader)
                Text("Až ztratíš telefon, pustí tě dovnitř jen tenhle kód. Podruhé ho neukážu.")
                    .foregroundStyle(SkrblaTheme.text(scheme).opacity(0.7))
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)

            Text(code)
                .font(.system(size: 28, weight: .bold, design: .monospaced))
                .minimumScaleFactor(0.5)
                .lineLimit(1)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, minHeight: 88)
                .padding(.horizontal, 16)
                .foregroundStyle(SkrblaTheme.ink)
                .background(SkrblaTheme.lime, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                .accessibilityLabel(code.map(String.init).joined(separator: " "))

            Button(isCopied ? "Zkopírováno" : "Zkopírovat", systemImage: isCopied ? "checkmark" : "doc.on.doc") {
                // Ze schránky sám zmizí.
                UIPasteboard.general.setItems(
                    [[UIPasteboard.typeAutomatic: code]], options: [.expirationDate: Date.now.addingTimeInterval(600)]
                )
                isCopied = true
            }
            .font(.headline)
            .frame(minHeight: 44)
            .sensoryFeedback(.success, trigger: isCopied)

            SkrblaPrimaryButton(title: "Mám ho schovaný", symbol: "checkmark") { dismiss() }
        }
        .padding(24)
        .frame(maxWidth: 440)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .skrblaBackground()
        .presentationDetents([.medium, .large])
        .interactiveDismissDisabled()
    }
}

#Preview {
    RecoveryCodeView(code: "K7QM-3XWA-9TRB")
}
