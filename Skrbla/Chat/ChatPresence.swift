//
//  ChatPresence.swift
//  Skrbla
//
//  Kdy byl druhý aktivní a že právě píše.
//

import SwiftUI

/// Fotka se zelenou tečkou, když má druhý aplikaci právě otevřenou.
struct PresenceAvatar: View {
    let person: ChatPerson
    var size: CGFloat
    let isActive: Bool

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        PersonAvatar(person: person, size: size)
            .overlay(alignment: .bottomTrailing) {
                if isActive {
                    Circle()
                        .fill(.green)
                        .padding(2)
                        .background(SkrblaTheme.background(colorScheme), in: Circle())
                        .frame(width: max(12, size * 0.3), height: max(12, size * 0.3))
                        .transition(.scale.combined(with: .opacity))
                        .accessibilityElement()
                        .accessibilityLabel("Aktivní teď")
                }
            }
            .animation(.snappy, value: isActive)
    }
}

/// Řádek pod jménem v hlavičce: píše, kdy byl aktivní, jinak uživatelské jméno.
struct PresenceLabel: View {
    let person: ChatPerson
    let conversation: ChatConversation?

    var body: some View {
        // Čas „před 5 min“ se musí posouvat, i když ze serveru nic nového nepřijde.
        TimelineView(.everyMinute) { _ in
            HStack(spacing: 4) {
                if conversation?.isTyping == true {
                    Text("píše").foregroundStyle(.green)
                    TypingDots(color: .green, size: 3.5)
                } else if conversation?.isActive == true {
                    Text("Aktivní teď").foregroundStyle(.green)
                } else if let date = conversation?.lastActiveAt {
                    Text(ChatDate.lastActive(date))
                } else {
                    Text("@\(person.username)")
                }
            }
            .lineLimit(1)
        }
        .font(.caption2.weight(.medium))
        .foregroundStyle(.secondary)
    }
}

/// Bublina s tečkami na místě příští zprávy.
struct TypingBubble: View {
    let person: ChatPerson
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            PersonAvatar(person: person, size: 28)
            TypingDots(color: .primary, size: 7)
                .padding(.horizontal, 16)
                .padding(.vertical, 13)
                .background(SkrblaTheme.surface(colorScheme), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement()
        .accessibilityLabel("\(person.name) píše")
    }
}

/// Tři tečky, po kterých běží vlna zleva doprava.
struct TypingDots: View {
    let color: Color
    let size: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { context in
            HStack(spacing: size * 0.55) {
                ForEach(0..<3, id: \.self) { index in
                    let lift = reduceMotion ? 0 : Self.lift(context.date.timeIntervalSinceReferenceDate, index)
                    Circle()
                        .fill(color.opacity(0.4 + 0.6 * lift))
                        .frame(width: size, height: size)
                        .offset(y: -lift * size * 0.6)
                }
            }
            .padding(.top, size * 0.6)
        }
        .accessibilityHidden(true)
    }

    /// Půl vlny tečka skáče, půl stojí. Každá další je o kousek pozadu.
    private static func lift(_ time: Double, _ index: Int) -> Double {
        let phase = (time / 1.1 - Double(index) * 0.16).truncatingRemainder(dividingBy: 1)
        return max(0, sin(phase * 2 * .pi))
    }
}
