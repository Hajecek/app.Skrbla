//
//  ApprovalWaitView.swift
//  Skrbla
//
//  Heslo sedí, ale účet si přihlášení potvrzuje v telefonu, kde už Skrbla je. Nový telefon ukáže číslo a čeká.
//

import SwiftUI

struct ApprovalWaitView: View {
    let approval: PhoneApproval

    @EnvironmentObject private var authState: AuthState
    @Environment(\.colorScheme) private var scheme
    @State private var asksForCode = false
    @State private var code = ""
    @State private var isSending = false
    @State private var errorMessage: String?
    @FocusState private var isCodeFocused: Bool

    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 4) {
                Button { authState.cancelApproval() } label: {
                    Image(systemName: "chevron.backward")
                        .font(.body.weight(.semibold))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Zpět na přihlášení")
                Text(asksForCode ? "Záchranný kód" : "Mrkni na starý telefon").font(.headline)
                Spacer(minLength: 0)
            }
            .padding(.leading, -12)

            if asksForCode { recovery } else { number }
        }
        .disabled(isSending)
        .onAppear { asksForCode = !approval.hasPhone }
        .task(id: approval.id) { await wait() }
    }

    private var number: some View {
        VStack(spacing: 14) {
            Text("Zvoním na něj. Otevři v něm Skrblu a klepni na stejné číslo.")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(String(approval.number))
                .font(.system(size: 76, weight: .black))
                .monospacedDigit()
                .foregroundStyle(SkrblaTheme.ink)
                .frame(maxWidth: .infinity, minHeight: 128)
                .background(SkrblaTheme.lime, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            Button("Nemám ho u sebe") {
                asksForCode = true
                isCodeFocused = true
            }
            .font(.subheadline.weight(.medium))
            .foregroundStyle(.secondary)
            .frame(minHeight: 44)
        }
    }

    private var recovery: some View {
        VStack(spacing: 14) {
            Text("Platí jednou a potvrzování v telefonu vypne.")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            TextField("XXXX-XXXX-XXXX", text: $code)
                .font(.body.monospaced())
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                .focused($isCodeFocused)
                .submitLabel(.go)
                .onSubmit(sendCode)
                .skrblaField()
                .accessibilityLabel("Záchranný kód")
            if let errorMessage { SkrblaFailureNote(message: errorMessage) }
            SkrblaPrimaryButton(title: "Přihlásit se kódem", busy: isSending, enabled: canSend, action: sendCode)
        }
    }

    private var canSend: Bool { !isSending && !code.trimmingCharacters(in: .whitespaces).isEmpty }

    /// Ptá se, dokud starý telefon neodpoví.
    private func wait() async {
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            switch await authState.checkApproval() {
            case .waiting: continue
            case .done: return
            case .refused(let message):
                // Kdo opisuje záchranný kód, má na něj čtvrt hodiny.
                if !asksForCode { authState.cancelApproval(because: message) }
                return
            }
        }
    }

    private func sendCode() {
        guard canSend else { return }
        isSending = true
        errorMessage = nil
        Task {
            errorMessage = await authState.recover(with: code)
            isSending = false
        }
    }
}
