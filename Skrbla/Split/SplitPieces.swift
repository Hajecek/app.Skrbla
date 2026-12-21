//
//  SplitPieces.swift
//  Skrbla
//
//  Odznak rozdělené transakce a karta s podílem v chatu.
//

import SwiftUI

/// Odznak na ikoně kategorie. Dokud někdo nepotvrdil, je bílý, potom limetkový.
struct SplitBadge: View {
    let split: ExpenseSplit
    var size: CGFloat = 16

    var body: some View {
        Image(systemName: "person.2.fill")
            .font(.system(size: size * 0.48, weight: .bold))
            .foregroundStyle(.black)
            .frame(width: size, height: size)
            .background(split.pendingCount > 0 ? .white : SkrblaTheme.lime, in: Circle())
    }
}

/// Žádost o podíl v chatu.
struct SplitCard: View {
    let split: ChatSplit
    let isMine: Bool
    let otherName: String
    let onAnswer: (Bool) async -> Void

    @State private var answering: Bool?
    @Environment(\.colorScheme) private var colorScheme

    private var category: ExpenseCategory { ExpenseCategory(rawValue: split.category) ?? .other }
    private var isIncome: Bool { split.kind == "income" }

    private var isOff: Bool { split.state == .declined || split.state == .cancelled }
    /// Zamítnutý podíl už neplatí, karta proto ztratí barvu.
    private var tint: Color { isOff ? .gray : category.color }

    private var caption: String {
        if isOff { return "Podíl" }
        if isMine {
            let name = otherName.split(separator: " ").first.map(String.init) ?? otherName
            return isIncome ? "\(name) dostane" : "\(name) zaplatí"
        }
        return isIncome ? "Dostaneš" : "Tvůj podíl"
    }

    private var part: Double { split.total > 0 ? min(1, max(0, split.amount / split.total)) : 0 }

    var body: some View {
        VStack(spacing: 0) {
            hero
            share.padding(.top, 18)
            footer.padding(.top, 16)
        }
        .padding(14)
        .padding(.top, 8)
        .frame(width: Self.width)
        // Stejná záře jako v detailu položky.
        .background {
            PanelStyle.card(colorScheme)
                .overlay(alignment: .top) { CategoryGlow(color: tint, radius: 235, centerX: 0.5).opacity(isOff ? 0.5 : 1) }
        }
        .clipShape(Self.shape)
        .overlay { Self.shape.strokeBorder(.primary.opacity(0.06)) }
        .animation(.snappy, value: split.state)
        .sensoryFeedback(.success, trigger: split.state) { _, new in new == .accepted }
    }

    static let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
    private static let width: CGFloat = 272

    private var hero: some View {
        VStack(spacing: 0) {
            Image(systemName: category.systemImage)
                .font(.system(size: 23, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 54, height: 54)
                .background(tint, in: Circle())
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: "person.2.fill")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.black)
                        .frame(width: 22, height: 22)
                        .background(split.state == .accepted ? SkrblaTheme.lime : .white, in: Circle())
                        .shadow(color: .black.opacity(0.15), radius: 3, y: 1)
                        .offset(x: 5, y: 3)
                }
                .accessibilityHidden(true)
            Text(split.title)
                .font(.headline)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .padding(.top, 12)
            Text(ChatDate.day(split.occurredAt))
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.top, 1)
            Text(caption)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .padding(.top, 16)
            Text(SkrblaTheme.formatCurrency(split.amount))
                .font(.system(size: 38, weight: .bold, design: .rounded))
                .strikethrough(isOff)
                .foregroundStyle(isOff ? AnyShapeStyle(.secondary) : AnyShapeStyle(.primary))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    /// Jak velká část celku to je.
    private var share: some View {
        VStack(spacing: 7) {
            GeometryReader { proxy in
                Capsule()
                    .fill(.primary.opacity(0.09))
                    .overlay(alignment: .leading) {
                        Capsule().fill(tint).frame(width: max(8, proxy.size.width * part))
                    }
            }
            .frame(height: 8)
            HStack {
                Text(part.formatted(.percent.precision(.fractionLength(0)).locale(Locale(identifier: "cs_CZ"))))
                    .fontWeight(.semibold)
                Spacer(minLength: 8)
                Text("z celkem \(SkrblaTheme.formatCurrency(split.total))").foregroundStyle(.secondary)
            }
            .font(.caption)
            .lineLimit(1)
        }
        .padding(.horizontal, 4)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var footer: some View {
        if split.state == .pending, !isMine {
            HStack(spacing: 8) {
                answerButton("Odmítnout", accepts: false)
                answerButton("Potvrdit", accepts: true)
            }
            .disabled(answering != nil)
        } else {
            let isAccepted = split.state == .accepted
            HStack(spacing: 7) {
                Image(systemName: icon)
                    .contentTransition(.symbolEffect(.replace))
                Text(split.state == .pending ? "Čeká na potvrzení" : split.state.title)
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(isAccepted ? AnyShapeStyle(SkrblaTheme.positive(colorScheme)) : AnyShapeStyle(.secondary))
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(
                isAccepted ? AnyShapeStyle(SkrblaTheme.positive(colorScheme).opacity(0.13)) : AnyShapeStyle(.primary.opacity(0.06)), in: Capsule()
            )
            .accessibilityElement(children: .combine)
        }
    }

    private var icon: String {
        switch split.state {
        case .pending: return "clock.fill"
        case .accepted: return "checkmark.circle.fill"
        case .declined, .cancelled: return "xmark.circle.fill"
        }
    }

    private func answerButton(_ title: String, accepts: Bool) -> some View {
        Button {
            answering = accepts
            Task {
                await onAnswer(accepts)
                answering = nil
            }
        } label: {
            Text(title)
                .opacity(answering == accepts ? 0 : 1)
                .overlay { if answering == accepts { ProgressView().tint(accepts ? .black : nil) } }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(accepts ? AnyShapeStyle(SkrblaTheme.ink) : AnyShapeStyle(.primary))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity)
                .frame(height: 44)
                .background(accepts ? AnyShapeStyle(SkrblaTheme.lime) : AnyShapeStyle(.primary.opacity(0.1)), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(SkrblaPressStyle())
    }
}
