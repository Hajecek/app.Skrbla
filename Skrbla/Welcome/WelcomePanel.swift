//
//  WelcomePanel.swift
//  Skrbla
//
//  Přihlášení dole na uvítací obrazovce. Tlačítka se na místě promění ve formulář s e-mailem.
//

import SwiftUI

struct WelcomePanel: View {
    enum Page { case providers, email }

    @Binding var page: Page
    /// Kolik místa smí panel zabrat, víc se posouvá.
    let maxHeight: CGFloat
    /// Uživatel píše heslo a nikdo se nemá dívat.
    let onPrivate: (Bool) -> Void
    let onBusy: (Bool) -> Void
    let onFailure: () -> Void

    @EnvironmentObject private var authState: AuthState
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private enum Field { case email, password }

    @State private var email = ""
    @State private var password = ""
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var isPasswordShown = false
    @State private var showsRegistration = false
    @State private var showsReset = false
    @State private var contentHeight: CGFloat = 0
    @FocusState private var focus: Field?

    private var isBusy: Bool { isLoading || authState.isBusy }
    private var cleanEmail: String { email.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var canSubmit: Bool { !isBusy && !cleanEmail.isEmpty && !password.isEmpty }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                if let approval = authState.approval {
                    ApprovalWaitView(approval: approval).transition(swap(from: .trailing))
                } else {
                    switch page {
                    case .providers: providers.transition(swap(from: .leading))
                    case .email: form.transition(swap(from: .trailing))
                    }
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 22)
            .padding(.bottom, 8)
            .frame(maxWidth: 440)
            .frame(maxWidth: .infinity)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollIndicators(.hidden)
        .frame(height: min(contentHeight, maxHeight))
        .background {
            let shape = UnevenRoundedRectangle(topLeadingRadius: 30, topTrailingRadius: 30, style: .continuous)
            shape
                .fill(SkrblaTheme.surface(scheme))
                .overlay { shape.strokeBorder(SkrblaTheme.text(scheme).opacity(0.08)) }
                .shadow(color: .black.opacity(0.28), radius: 18, y: -4)
                // Přesah pod okraj, při odskoku panelu by tam prosvítala scéna.
                .padding(.bottom, -80)
                .ignoresSafeArea(edges: .bottom)
        }
        .foregroundStyle(SkrblaTheme.text(scheme))
        .disabled(isBusy)
        .animation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.86), value: page)
        .animation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.86), value: authState.approval)
        .onChange(of: isBusy) { _, busy in onBusy(busy) }
        .onChange(of: focus == .password && !isPasswordShown) { _, isPrivate in onPrivate(isPrivate) }
        .onChange(of: authState.authError) { _, error in
            if error?.isEmpty == false { onFailure() }
        }
        .sheet(isPresented: $showsRegistration) {
            RegisterView().environmentObject(authState)
        }
        .sheet(isPresented: $showsReset) { PasswordResetView() }
    }

    private func swap(from edge: Edge) -> AnyTransition {
        reduceMotion ? .opacity : .opacity.combined(with: .offset(x: edge == .leading ? -40 : 40))
    }

    // MARK: - Apple, Google a e-mail

    private var providers: some View {
        VStack(spacing: 4) {
            AuthProviderButtons()
            Button {
                authState.authError = nil
                page = .email
            } label: {
                Label("Pokračovat e-mailem", systemImage: "envelope")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .contentShape(Rectangle())
            }
            .buttonStyle(SkrblaPressStyle())
            .opacity(isBusy ? 0.4 : 1)
            .padding(.top, 4)

            if let error = authState.authError, !error.isEmpty { SkrblaFailureNote(message: error) }

            Button("Pokračovat bez účtu") { authState.continueAsGuest() }
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .frame(minHeight: 44)
        }
    }

    // MARK: - Formulář

    private var form: some View {
        VStack(spacing: 12) {
            HStack(spacing: 4) {
                Button {
                    focus = nil
                    errorMessage = nil
                    authState.authError = nil
                    page = .providers
                } label: {
                    Image(systemName: "chevron.backward")
                        .font(.body.weight(.semibold))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Zpět na výběr přihlášení")
                Text("Přihlášení e-mailem").font(.headline)
                Spacer(minLength: 0)
            }
            .padding(.leading, -12)

            HStack(spacing: 12) {
                Image(systemName: "envelope").foregroundStyle(.secondary).accessibilityHidden(true)
                TextField("E-mail", text: $email)
                    .textContentType(.username)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .focused($focus, equals: .email)
                    .submitLabel(.next)
                    .onSubmit { focus = .password }
            }
            .skrblaField()

            SkrblaPasswordField(title: "Heslo", text: $password) { isPasswordShown = $0 }
                .focused($focus, equals: .password)
                .submitLabel(.go)
                .onSubmit { if canSubmit { logIn() } }

            // Druhá chyba je od starého telefonu, který přihlášení nepustil.
            if let error = errorMessage ?? authState.authError { SkrblaFailureNote(message: error) }

            SkrblaPrimaryButton(title: "Přihlásit se", busy: isLoading, enabled: canSubmit) { logIn() }

            // S velkým písmem se vedle sebe nevejdou.
            ViewThatFits(in: .horizontal) {
                HStack {
                    registration
                    Spacer(minLength: 12)
                    forgotten
                }
                VStack(spacing: 0) {
                    registration
                    forgotten
                }
            }
            .font(.subheadline.weight(.medium))
        }
    }

    private var registration: some View {
        Button("Vytvořit účet") { showsRegistration = true }
            .foregroundStyle(SkrblaTheme.positive(scheme))
            .frame(minHeight: 44)
    }

    private var forgotten: some View {
        Button("Zapomenuté heslo") { showsReset = true }
            .foregroundStyle(.secondary)
            .frame(minHeight: 44)
    }

    private func logIn() {
        focus = nil
        isLoading = true
        errorMessage = nil
        authState.authError = nil
        Task {
            let error = await authState.logIn(email: cleanEmail, password: password)
            isLoading = false
            withAnimation(.spring(response: 0.35, dampingFraction: 0.82)) { errorMessage = error }
            if error != nil { onFailure() }
        }
    }
}
