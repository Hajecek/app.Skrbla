//
//  EntryStyle.swift
//  Skrbla
//
//  Společné prvky launch / onboarding / přihlášení (stejná skladba jako Privofit, barvy Skrbla).
//

import SwiftUI

struct SkrblaMark: View {
    @Environment(\.colorScheme) private var scheme
    var size: CGFloat = 44

    var body: some View {
        Image(scheme == .dark ? "LogoDark" : "Logo")
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
            .accessibilityLabel("Skrbla")
    }
}

struct SkrblaPrimaryButton: View {
    let title: String
    var symbol: String = "arrow.right"
    var busy = false
    var enabled = true
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                if busy { ProgressView().tint(SkrblaTheme.slate) }
                Text(title).font(.headline)
                Spacer(minLength: 8)
                Image(systemName: symbol)
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 19)
            .frame(minHeight: 58)
            .frame(maxWidth: .infinity)
            .foregroundStyle(SkrblaTheme.slate)
            .background(
                (enabled ? SkrblaTheme.primary : SkrblaTheme.primary.opacity(0.38)),
                in: RoundedRectangle(cornerRadius: 20, style: .continuous)
            )
        }
        .buttonStyle(SkrblaPressStyle())
        .disabled(busy || !enabled)
    }
}

struct SkrblaFieldStyle: ViewModifier {
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        content
            .padding(16)
            .frame(minHeight: 52)
            .background(SkrblaTheme.surface(scheme), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(SkrblaTheme.text(scheme).opacity(0.12))
            )
    }
}

struct SkrblaScreenBackground: ViewModifier {
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        content
            .background(SkrblaTheme.background(scheme).ignoresSafeArea())
            .foregroundStyle(SkrblaTheme.text(scheme))
    }
}

extension View {
    func skrblaField() -> some View { modifier(SkrblaFieldStyle()) }
    func skrblaBackground() -> some View { modifier(SkrblaScreenBackground()) }
}

struct SkrblaCard<Content: View>: View {
    @Environment(\.colorScheme) private var scheme
    let content: Content

    init(@ViewBuilder content: () -> Content) { self.content = content() }

    var body: some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(SkrblaTheme.surface(scheme), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(SkrblaTheme.text(scheme).opacity(0.06))
            )
    }
}

struct SkrblaStatusBadge: View {
    let title: String
    var symbol = "checkmark.seal"

    var body: some View {
        Label(title, systemImage: symbol)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(SkrblaTheme.primary.opacity(0.18), in: Capsule())
    }
}

struct SkrblaFailureNote: View {
    let message: String

    var body: some View {
        Label(message, systemImage: "exclamationmark.circle")
            .font(.subheadline)
            .foregroundStyle(SkrblaTheme.danger)
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(SkrblaTheme.danger.opacity(0.12), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

struct SkrblaPasswordField: View {
    @Environment(\.colorScheme) private var scheme
    let title: String
    @Binding var text: String
    var isNew = false
    /// Heslo je zrovna vidět jako text.
    var onReveal: (Bool) -> Void = { _ in }
    @State private var reveal = false

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "lock").foregroundStyle(.secondary)
            Group {
                if reveal {
                    TextField(title, text: $text)
                } else {
                    SecureField(title, text: $text)
                }
            }
            .textContentType(isNew ? .newPassword : .password)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            Button {
                reveal.toggle()
                onReveal(reveal)
            } label: {
                Image(systemName: reveal ? "eye.slash" : "eye")
                    .frame(width: 44, height: 44)
                    .foregroundStyle(.secondary)
            }
            .accessibilityLabel(reveal ? "Skrýt heslo" : "Zobrazit heslo")
        }
        .padding(.leading, 16)
        .padding(.trailing, 6)
        .padding(.vertical, 5)
        .background(SkrblaTheme.surface(scheme), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(SkrblaTheme.text(scheme).opacity(0.12))
        )
    }
}

struct SkrblaOrDivider: View {
    var title: String

    var body: some View {
        HStack(spacing: 14) {
            Rectangle().fill(.secondary.opacity(0.18)).frame(height: 1)
            Text(title).font(.caption).foregroundStyle(.secondary)
            Rectangle().fill(.secondary.opacity(0.18)).frame(height: 1)
        }
    }
}

struct AuthProviderButtons: View {
    @EnvironmentObject private var authState: AuthState
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(spacing: 12) {
            Button {
                Task { await authState.signInWithApple() }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "apple.logo")
                    Text("Pokračovat s Apple")
                }
                .font(.headline)
                .frame(maxWidth: .infinity, minHeight: 52)
                .foregroundStyle(scheme == .dark ? SkrblaTheme.slate : Color.white)
                .background(scheme == .dark ? Color.white : SkrblaTheme.slate, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Pokračovat s Apple")

            Button {
                Task { await authState.signInWithGoogle() }
            } label: {
                HStack(spacing: 10) {
                    Text("G").font(.title3.weight(.bold))
                    Text("Pokračovat s Google").font(.headline)
                }
                .frame(maxWidth: .infinity, minHeight: 52)
                .foregroundStyle(SkrblaTheme.text(scheme))
                .background(SkrblaTheme.surface(scheme), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(SkrblaTheme.text(scheme).opacity(0.12))
                )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Pokračovat s Google")
        }
        .disabled(authState.isBusy)
    }
}

struct SkrblaPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(!reduceMotion && configuration.isPressed ? 0.98 : 1)
            .animation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.7), value: configuration.isPressed)
    }
}
