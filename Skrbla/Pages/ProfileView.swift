//
//  ProfileView.swift
//  Skrbla
//

import PhotosUI
import SwiftUI

struct ProfileView: View {
    /// Vyplněné, když se profil otevře jako překryvné okno z domovské obrazovky.
    var onClose: (() -> Void)?

    @EnvironmentObject private var authState: AuthState
    @EnvironmentObject private var financeStore: FinanceStore
    @Environment(\.openHomeOverlay) private var openHomeOverlay
    @Environment(\.selectAppTab) private var selectAppTab
    @Environment(\.openSubscriptions) private var openSubscriptions
    @Environment(\.colorScheme) private var colorScheme
    @State private var isShowingEdit = false
    @State private var showLogoutConfirm = false
    @State private var protection = LoginProtection.shared

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 16) {
                identity
                    .padding(.bottom, 20)
                budgetCard
                menuCard
                logoutCard
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
            .padding(.bottom, 24)
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
        .collapsesTabBar()
        .safeAreaBar(edge: .top) { topBar }
        .background {
            if onClose == nil {
                SkrblaTheme.background(colorScheme).ignoresSafeArea()
            }
        }
        .toolbarVisibility(.hidden, for: .navigationBar)
        .sheet(isPresented: $isShowingEdit) {
            NavigationStack {
                EditProfileView()
            }
        }
        .alert("Opravdu se chcete odhlásit?", isPresented: $showLogoutConfirm) {
            Button("Zrušit", role: .cancel) {}
            Button("Odhlásit", role: .destructive) {
                authState.logOut()
            }
        } message: {
            Text("Budete odhlášeni z vašeho účtu. Výdaje zůstanou v zařízení a uvidíte je zase po přihlášení ke stejnému účtu."
                + (protection.isOn ? " Když nemáte Skrblu v jiném telefonu, vypne se i potvrzování přihlášení." : ""))
        }
        .task { await protection.load() }
    }

    private var topBar: some View {
        HStack {
            if let onClose {
                GlassIconButton(systemImage: "xmark", label: "Zavřít", action: onClose)
            }
            Spacer()
            Button {
                isShowingEdit = true
            } label: {
                Label("Upravit", systemImage: "pencil")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 16)
                    .frame(height: 44)
                    .glassEffect(.regular.interactive(), in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Upravit profil")
        }
        .padding(.horizontal, 16)
    }

    private var identity: some View {
        VStack(spacing: 8) {
            ProfilePhotoButton(user: authState.currentUser, size: 98)
                .padding(.bottom, 10)
            Text(authState.currentUser?.displayName ?? "Uživatel")
                .font(.system(size: 30, weight: .bold))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
            if let email = authState.currentUser?.email, !email.isEmpty {
                Text(email)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var budgetTitle: String {
        let finance = DashboardFinance(store: financeStore)
        if finance.webPlan == nil { return "Měsíční rozpočet" }
        return finance.awaitsPayday ? "Rozpočet" : "Rozpočet \(finance.deadline)"
    }

    private var budgetText: String {
        let finance = DashboardFinance(store: financeStore)
        if finance.awaitsPayday { return "Čeká na výplatu" }
        guard let budget = finance.budget else { return "Nastavit limit útraty" }
        return "Utraceno \(SkrblaTheme.formatCurrency(finance.budgetSpent)) z \(SkrblaTheme.formatCurrency(budget))"
    }

    private var budgetCard: some View {
        NavigationLink {
            SettingsView()
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(budgetTitle)
                        .font(.title3.weight(.bold))
                    Text(budgetText)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.subheadline.weight(.semibold))
                    .frame(width: 40, height: 40)
                    .background(.primary.opacity(0.08), in: Circle())
            }
            .padding(16)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .homeCard(translucent: onClose != nil)
    }

    private var menuCard: some View {
        VStack(spacing: 0) {
            NavigationLink {
                SettingsView()
            } label: {
                menuRow("Nastavení", "gearshape.fill", detail: "Vzhled, oznámení, rozpočet, data")
            }
            Button {
                openHomeOverlay?(.analytics)
            } label: {
                menuRow("Analýzy", "chart.bar.fill")
            }
            Button {
                go(to: .history)
            } label: {
                menuRow("Historie", "clock.fill", badge: financeStore.expenses.count)
            }
            Button {
                openSubscriptions?()
            } label: {
                menuRow("Předplatné", "repeat", badge: financeStore.activeSubscriptions.count)
            }
        }
        .buttonStyle(.plain)
        .padding(.vertical, 6)
        .homeCard(translucent: onClose != nil)
    }

    private var logoutCard: some View {
        Button {
            showLogoutConfirm = true
        } label: {
            menuRow("Odhlásit se", "rectangle.portrait.and.arrow.right")
                .foregroundStyle(SkrblaTheme.danger)
        }
        .buttonStyle(.plain)
        .homeCard(translucent: onClose != nil)
    }

    private func go(to tab: AppTab) {
        onClose?()
        selectAppTab?(tab)
    }

    private func menuRow(_ title: String, _ systemImage: String, detail: String? = nil, badge: Int = 0) -> some View {
        HStack(spacing: 16) {
            Image(systemName: systemImage)
                .font(.system(size: 18, weight: .semibold))
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.body.weight(.medium))
                if let detail {
                    Text(detail)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 8)
            if badge > 0 {
                Text("\(badge)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(SkrblaTheme.background(colorScheme))
                    .padding(.horizontal, 9)
                    .frame(height: 24)
                    .background(.primary, in: Capsule())
            }
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 56)
        .contentShape(Rectangle())
    }
}

/// Profilová fotka, kterou uvidí ostatní ve Zprávách. Bez účtu na serveru se měnit nedá.
private struct ProfilePhotoButton: View {
    let user: LocalUser?
    let size: CGFloat

    @ObservedObject private var session = ServerSession.shared
    @State private var isPicking = false
    @State private var picked: PhotosPickerItem?
    @State private var isSaving = false
    @State private var error: String?
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        if let account = session.user {
            Menu {
                Button("Vybrat fotku", systemImage: "photo") { isPicking = true }
                if account.avatarUrl != nil {
                    Button("Odebrat fotku", systemImage: "trash", role: .destructive) { save { nil } }
                }
            } label: {
                UserAvatarView(user: user, size: size, showsBorder: false, photo: account.avatarUrl)
                    .overlay { if isSaving { Circle().fill(.black.opacity(0.45)).overlay { ProgressView().tint(.white) } } }
                    .overlay(alignment: .bottomTrailing) {
                        Image(systemName: "camera.fill")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(SkrblaTheme.ink)
                            .frame(width: 32, height: 32)
                            .background(SkrblaTheme.lime, in: Circle())
                            .overlay { Circle().strokeBorder(SkrblaTheme.background(colorScheme), lineWidth: 2) }
                    }
            }
            .disabled(isSaving)
            .accessibilityLabel("Změnit profilovou fotku")
            .photosPicker(isPresented: $isPicking, selection: $picked, matching: .images)
            .onChange(of: picked) { _, item in
                guard let item else { return }
                picked = nil
                save {
                    guard let data = try? await item.loadTransferable(type: Data.self),
                          let jpeg = await ChatMediaPrep.photo(data, side: 1024) else { throw ChatMediaProblem.unreadable }
                    return Self.square(jpeg)
                }
            }
            .alert("Fotku se nepodařilo změnit", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(error ?? "")
            }
        } else {
            UserAvatarView(user: user, size: size, showsBorder: false)
        }
    }

    private func save(_ photo: @escaping () async throws -> Data?) {
        isSaving = true
        Task {
            do {
                try await session.setAvatar(try await photo())
            } catch {
                self.error = (error as? ChatMediaProblem)?.detail ?? error.localizedDescription
            }
            isSaving = false
        }
    }

    /// Čtverec ze středu fotky, 512 bodů.
    private static func square(_ jpeg: Data) -> Data? {
        guard let image = UIImage(data: jpeg) else { return nil }
        let side = 512.0
        let scale = side / min(image.size.width, image.size.height)
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).jpegData(withCompressionQuality: 0.85) { _ in
            image.draw(in: CGRect(origin: CGPoint(x: (side - size.width) / 2, y: (side - size.height) / 2), size: size))
        }
    }
}

struct EditProfileView: View {
    @EnvironmentObject private var authState: AuthState
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var email = ""

    var body: some View {
        Form {
            Section {
                TextField("Jméno", text: $name)
                TextField("E-mail", text: $email)
                    .textInputAutocapitalization(.never)
                    .keyboardType(.emailAddress)
                    .autocorrectionDisabled()
            } footer: {
                Text("Zatím se ukládá jen lokálně v zařízení.")
            }
        }
        .navigationTitle("Upravit profil")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Zrušit") { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Hotovo") {
                    authState.updateProfile(name: name, email: email)
                    dismiss()
                }
                .fontWeight(.semibold)
            }
        }
        .onAppear {
            name = authState.currentUser?.name ?? ""
            email = authState.currentUser?.email ?? ""
        }
    }
}

#Preview {
    NavigationStack {
        ProfileView()
    }
    .environmentObject(AuthState())
    .environmentObject(FinanceStore.shared)
}
