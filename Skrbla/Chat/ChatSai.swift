//
//  ChatSai.swift
//  Skrbla
//
//  SAI hlídá zprávy: varování u zprávy a co se stane, když zpráva neodejde.
//  Rozhoduje server, aplikace jen ukazuje, co z toho vyšlo.
//

import SwiftUI

/// Čeho si SAI u zprávy všimla.
struct ChatCaution: Decodable, Equatable {
    enum Kind: String, Decodable {
        case link, scam
        /// Druh z novějšího serveru, ukáže se jen text.
        case unknown

        init(from decoder: Decoder) throws {
            self = Kind(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .unknown
        }
    }

    var kind: Kind
    var text: String
}

/// Řádek pod bublinou. U cizí podezřelé zprávy jde rovnou nahlásit.
struct SaiCautionNote: View {
    let caution: ChatCaution
    var onReport: (() -> Void)?

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: "exclamationmark.shield.fill")
                .foregroundStyle(SkrblaTheme.mustard)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text(caution.text)
                    .foregroundStyle(onReport != nil ? AnyShapeStyle(SkrblaTheme.text(colorScheme)) : AnyShapeStyle(.secondary))
                    .fixedSize(horizontal: false, vertical: true)
                if let onReport {
                    Button("Nahlásit", action: onReport)
                        .fontWeight(.bold)
                        .foregroundStyle(SkrblaTheme.danger)
                        .frame(minHeight: 32)
                        .contentShape(Rectangle())
                        .buttonStyle(.plain)
                }
            }
        }
        .font(.caption.weight(.medium))
        .padding(.horizontal, 4)
        .padding(.top, 1)
    }
}

/// Zpráva neodešla, protože porušuje pravidla. Znovu poslat nejde, jen upravit nebo zahodit.
struct SaiRefusalNote: View {
    let reason: String
    var onEdit: (() -> Void)?
    let onDiscard: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Image(systemName: "hand.raised.fill")
                    .foregroundStyle(SkrblaTheme.danger)
                    .accessibilityHidden(true)
                Text(reason)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .font(.footnote.weight(.semibold))
            HStack(spacing: 18) {
                if let onEdit { Button("Upravit", action: onEdit) }
                Button("Zahodit", action: onDiscard).foregroundStyle(.secondary)
            }
            .font(.footnote.weight(.bold))
            .buttonStyle(.plain)
            .frame(minHeight: 36)
            .padding(.leading, 24)
        }
        .padding(.horizontal, 12)
        .padding(.top, 10)
        .padding(.bottom, 2)
        .background(SkrblaTheme.danger.opacity(colorScheme == .dark ? 0.2 : 0.1), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .contain)
    }
}

/// Příloha je na serveru a SAI ji čte.
struct SaiCheckingNote: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Label("SAI to kontroluje…", systemImage: "shield.lefthalf.filled")
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .symbolEffect(.pulse, options: .repeating, isActive: !reduceMotion)
            .padding(.horizontal, 4)
            .frame(minHeight: 24)
            .transition(.opacity)
    }
}

/// Souhlas s tím, že přílohy si před doručením přečte externí umělá inteligence. Patří k účtu, ne k telefonu.
/// Bez něj přílohy poslat nejde, psát ano.
@MainActor
enum SaiConsent {
    private static let key = "Skrbla.saiConsent"

    static var isGiven: Bool {
        guard let id = ServerSession.shared.user?.id else { return false }
        return UserDefaults.standard.string(forKey: key) == id
    }

    static func give() { UserDefaults.standard.set(ServerSession.shared.user?.id, forKey: key) }
    static func withdraw() { UserDefaults.standard.removeObject(forKey: key) }
}

/// Co SAI čte a kde. Otevírá se z chatu a před první přílohou, tam rovnou s otázkou na souhlas.
struct SaiInfoSheet: View {
    var onAgree: (() -> Void)?

    @State private var isGiven = SaiConsent.isGiven
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(spacing: 14) {
            Image("Mascot")
                .resizable()
                .scaledToFit()
                .frame(width: 104, height: 104)
                .accessibilityHidden(true)
            Text(onAgree == nil ? "SAI hlídá s tebou" : "Než to odejde, mrkne na to SAI")
                .font(.title2.weight(.bold))
                .multilineTextAlignment(.center)
            Text("Podvody, sprosťárny, výhrůžky ani nahotu nepustí. Fotky, videa a\u{00A0}hlasovky si kvůli tomu před odesláním přečte externí umělá inteligence, bez tvého jména.")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Text(onAgree == nil ? "Všechno ale nezachytí. Spletla se? Napiš na [support@skrbla.cz](mailto:support@skrbla.cz)." : "Souhlas vezmeš zpátky v\u{00A0}nabídce chatu pod „Co\u{00A0}hlídá SAI“.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .tint(.primary)
            VStack(spacing: 2) {
                Button {
                    if let onAgree {
                        SaiConsent.give()
                        onAgree()
                    }
                    dismiss()
                } label: {
                    Text(onAgree == nil ? "Dobře" : "Souhlasím")
                        .font(.body.weight(.bold))
                        .foregroundStyle(SkrblaTheme.ink)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(SkrblaTheme.lime, in: Capsule())
                }
                .buttonStyle(SkrblaPressStyle())
                if onAgree != nil {
                    quietButton("Teď ne") { dismiss() }
                } else if isGiven {
                    quietButton("Odvolat souhlas s přílohami") {
                        SaiConsent.withdraw()
                        withAnimation(.snappy) { isGiven = false }
                    }
                }
            }
            .padding(.top, 6)
        }
        .padding(.horizontal, 24)
        .padding(.top, 28)
        .padding(.bottom, 8)
        .presentationDetents([.height(480), .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(PanelStyle.background(colorScheme))
    }

    private func quietButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.secondary)
            .buttonStyle(.plain)
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
    }
}
