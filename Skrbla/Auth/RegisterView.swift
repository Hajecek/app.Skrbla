//
//  RegisterView.swift
//  Skrbla
//

import SwiftUI

struct RegisterView: View {
    @EnvironmentObject private var authState: AuthState
    @Environment(\.dismiss) private var dismiss

    @State private var firstName = ""
    @State private var lastName = ""
    @State private var email = ""
    @State private var password = ""
    @State private var confirmation = ""
    @State private var errorMessage: String?
    @State private var isLoading = false
    @State private var touched = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Nový účet")
                            .font(.largeTitle.weight(.bold))
                        Text("Výdaje, předplatná a rozpočet zůstanou ve tvém zařízení.")
                            .foregroundStyle(.secondary)
                    }
                    .padding(.top, 8)

                    AuthProviderButtons()

                    SkrblaOrDivider(title: "nebo e-mailem")

                    HStack(alignment: .top, spacing: 12) {
                        TextField("Jméno", text: $firstName)
                            .textContentType(.givenName)
                            .skrblaField()
                        TextField("Příjmení", text: $lastName)
                            .textContentType(.familyName)
                            .skrblaField()
                    }

                    TextField("E-mail", text: $email)
                        .keyboardType(.emailAddress)
                        .textContentType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .skrblaField()

                    SkrblaPasswordField(title: "Heslo", text: $password, isNew: true)
                    Text("Aspoň 4 znaky.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    SkrblaPasswordField(title: "Heslo znovu", text: $confirmation, isNew: true)

                    if let message = validationMessage {
                        Text(message)
                            .font(.caption)
                            .foregroundStyle(SkrblaTheme.danger)
                    }
                    if let errorMessage {
                        SkrblaFailureNote(message: errorMessage)
                    }
                    if let authError = authState.authError, !authError.isEmpty {
                        SkrblaFailureNote(message: authError)
                    }

                    SkrblaPrimaryButton(
                        title: "Vytvořit účet",
                        symbol: "arrow.right",
                        busy: isLoading,
                        enabled: !isLoading && !authState.isBusy
                    ) {
                        touched = true
                        guard validationMessage == nil else { return }
                        register()
                    }
                    .padding(.bottom, 12)
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 32)
                .frame(maxWidth: 520)
                .frame(maxWidth: .infinity)
            }
            .skrblaBackground()
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Vytvořit účet")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Zavřít") { dismiss() }
                }
            }
            .disabled(authState.isBusy || isLoading)
            .onAppear { authState.authError = nil }
        }
        .interactiveDismissDisabled(authState.isBusy || isLoading)
    }

    private var validationMessage: String? {
        guard touched else { return nil }
        let name = firstName.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.count < 2 { return "Zadej jméno." }
        let cleanEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanEmail.contains("@") || !cleanEmail.contains(".") { return "Zadej platný e-mail." }
        if password.count < 4 { return "Heslo musí mít aspoň 4 znaky." }
        if password != confirmation { return "Hesla se neshodují." }
        return nil
    }

    private func register() {
        isLoading = true
        errorMessage = nil
        let fullName = [firstName, lastName]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            let ok = authState.logIn(email: email, password: password, name: fullName)
            isLoading = false
            if ok {
                dismiss()
            } else {
                errorMessage = "Kontrola údajů selhala. Zkus to znovu."
            }
        }
    }
}

#Preview {
    RegisterView()
        .environmentObject(AuthState())
}
