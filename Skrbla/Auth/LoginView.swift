//
//  LoginView.swift
//  Skrbla
//

import SwiftUI

struct LoginView: View {
    @EnvironmentObject private var authState: AuthState

    @State private var email = ""
    @State private var password = ""
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var touched = false
    @State private var showRegistration = false
    @State private var showReset = false

    private var canSubmit: Bool {
        !isLoading
            && !authState.isBusy
            && !email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && password.count >= 4
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 28) {
                    SkrblaMark(size: 64)
                        .padding(.top, 28)

                    AuthProviderButtons()

                    SkrblaOrDivider(title: "nebo")

                    VStack(spacing: 14) {
                        HStack(spacing: 12) {
                            Image(systemName: "envelope").foregroundStyle(.secondary)
                            TextField("E-mail", text: $email)
                                .textContentType(.username)
                                .keyboardType(.emailAddress)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .onChange(of: email) { _, _ in touched = true }
                        }
                        .skrblaField()

                        SkrblaPasswordField(title: "Heslo", text: $password)

                        if touched && email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Text("Zadej e-mail.")
                                .font(.caption)
                                .foregroundStyle(SkrblaTheme.danger)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        if let errorMessage {
                            SkrblaFailureNote(message: errorMessage)
                        }
                        if let authError = authState.authError, !authError.isEmpty {
                            SkrblaFailureNote(message: authError)
                        }

                        SkrblaPrimaryButton(
                            title: "Přihlásit se",
                            symbol: "arrow.right",
                            busy: isLoading,
                            enabled: canSubmit
                        ) {
                            performLogin()
                        }

                        Button("Zapomněl jsem heslo") { showReset = true }
                            .font(.subheadline.weight(.medium))
                            .frame(minHeight: 44)
                    }

                    VStack(spacing: 4) {
                        Button("Vytvořit účet") { showRegistration = true }
                            .font(.headline)
                            .foregroundStyle(SkrblaTheme.primaryDeep)
                            .frame(minHeight: 44)
                        Button("Pokračovat bez přihlášení") {
                            authState.continueAsGuest()
                        }
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .frame(minHeight: 44)
                    }
                    .padding(.bottom, 12)
                }
                .padding(.horizontal, 24)
                .frame(maxWidth: 440)
                .frame(maxWidth: .infinity)
            }
            .skrblaBackground()
            .scrollDismissesKeyboard(.interactively)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden, for: .navigationBar)
            .disabled(authState.isBusy || isLoading)
            .sheet(isPresented: $showRegistration) {
                RegisterView()
                    .environmentObject(authState)
            }
            .sheet(isPresented: $showReset) {
                PasswordResetView(email: email)
            }
        }
    }

    private func performLogin() {
        touched = true
        isLoading = true
        errorMessage = nil
        authState.authError = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            let ok = authState.logIn(email: email, password: password)
            isLoading = false
            if !ok {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.82)) {
                    errorMessage = "Zadej e-mail a heslo (min. 4 znaky)."
                }
            }
        }
    }
}

struct PasswordResetView: View {
    @Environment(\.dismiss) private var dismiss
    @State var email: String
    @State private var sent = false

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                Text("Zadej e-mail účtu. Heslo je zatím jen v tomhle zařízení, obnovení e-mailem přijde s účtem na serveru.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                TextField("E-mail", text: $email)
                    .textContentType(.username)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .skrblaField()
                if sent {
                    Text("Až bude účet propojený se serverem, pošleme na tenhle e-mail odkaz. Teď se přihlas heslem, které jsi zvolil při registraci.")
                        .font(.subheadline)
                }
                SkrblaPrimaryButton(title: "Pokračovat", symbol: "arrow.right", enabled: email.contains("@")) {
                    sent = true
                }
                Spacer()
            }
            .padding(24)
            .skrblaBackground()
            .navigationTitle("Zapomenuté heslo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Zavřít") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

#Preview {
    LoginView()
        .environmentObject(AuthState())
}
