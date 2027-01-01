//
//  ChatBubble.swift
//  Skrbla
//
//  Jedna zpráva: text, příloha, citace a tah prstem na stav doručení nebo odpověď.
//

import SwiftUI

struct ChatBubble: View {
    let item: ChatModel.Item
    let otherName: String
    var isHighlighted = false
    let onOpenMedia: () -> Void
    let onOpenQuote: (String) -> Void
    let onAnswerSplit: (Bool) async -> Void

    @Environment(\.colorScheme) private var colorScheme

    private var message: ChatMessage { item.message }
    private var isMine: Bool { message.isMine }
    private var shape: RoundedRectangle {
        message.split != nil && !message.isDeleted ? SplitCard.shape : RoundedRectangle(cornerRadius: 20, style: .continuous)
    }

    var body: some View {
        content
            .contentShape(.contextMenuPreview, shape)
            .scaleEffect(isHighlighted ? 1.04 : 1, anchor: isMine ? .trailing : .leading)
            .shadow(color: SkrblaTheme.lime.opacity(isHighlighted ? 0.7 : 0), radius: 10)
    }

    @ViewBuilder
    private var content: some View {
        if message.isDeleted {
            Text(message.summary)
                .font(.subheadline)
                .italic()
                .foregroundStyle(.secondary)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .overlay(shape.strokeBorder(.primary.opacity(0.15)))
        } else {
            switch message.kind {
            case .split where message.split != nil:
                if let split = message.split {
                    SplitCard(split: split, isMine: isMine, otherName: otherName, onAnswer: onAnswerSplit)
                }
            case .text, .unknown, .split:
                VStack(alignment: .leading, spacing: 6) {
                    if let quote = message.replyTo { QuoteView(quote: quote, otherName: otherName, isOnLime: isMine, onOpen: onOpenQuote) }
                    Text(message.kind == .text ? message.body : message.summary)
                        .accessibilityLabel("\(author): \(message.summary)")
                }
                .modifier(BubbleBackground(isMine: isMine))
                .opacity(item.status == .sent ? 1 : 0.6)
            case .photo, .video:
                VStack(alignment: isMine ? .trailing : .leading, spacing: 4) {
                    quoteAbove
                    Button(action: onOpenMedia) {
                        ChatMediaTile(message: message, local: item.outgoing?.preview, progress: item.progress)
                    }
                    .buttonStyle(SkrblaPressStyle())
                    .accessibilityLabel("\(author): \(message.summary)")
                    if !message.body.isEmpty {
                        Text(message.body).modifier(BubbleBackground(isMine: isMine)).accessibilityHidden(true)
                    }
                }
            case .voice:
                VStack(alignment: isMine ? .trailing : .leading, spacing: 4) {
                    quoteAbove
                    ChatVoiceBubble(
                        id: item.id,
                        voice: ChatVoice(
                            messageID: message.id, file: item.outgoing?.file,
                            durationMs: message.media?.durationMs ?? 0, waveform: message.media?.waveform ?? []
                        ),
                        mine: isMine,
                        uploading: item.progress
                    )
                }
            }
        }
    }

    private var author: String { isMine ? "Ty" : otherName }

    /// U přílohy stojí citace nad ní.
    @ViewBuilder
    private var quoteAbove: some View {
        if let quote = message.replyTo {
            QuoteView(quote: quote, otherName: otherName, isOnLime: false, onOpen: onOpenQuote)
                .frame(maxWidth: ChatMediaTile.width)
        }
    }
}

private struct BubbleBackground: ViewModifier {
    let isMine: Bool
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content
            .foregroundStyle(isMine ? SkrblaTheme.ink : .primary)
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(isMine ? SkrblaTheme.lime : SkrblaTheme.surface(colorScheme), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

/// Citovaná zpráva, klepnutím se na ni skočí.
private struct QuoteView: View {
    let quote: ChatQuote
    let otherName: String
    let isOnLime: Bool
    let onOpen: (String) -> Void

    var body: some View {
        let tint: Color = isOnLime ? SkrblaTheme.ink : .primary
        Button { onOpen(quote.id) } label: {
            HStack(spacing: 8) {
                Capsule().fill(isOnLime ? SkrblaTheme.ink.opacity(0.4) : SkrblaTheme.primaryDeep).frame(width: 3)
                VStack(alignment: .leading, spacing: 1) {
                    Text(quote.isMine ? "Ty" : otherName).font(.caption.weight(.bold))
                    Text(quote.summary)
                        .font(.caption)
                        .italic(quote.isDeleted)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
                .foregroundStyle(tint.opacity(0.75))
                if !quote.isDeleted, quote.kind == .photo || quote.kind == .video {
                    ChatPicture(message: ChatMessage(
                        id: quote.id, cursor: 0, clientId: quote.id, isMine: quote.isMine, kind: quote.kind,
                        body: "", isDeleted: false, createdAt: .distantPast
                    ))
                    .frame(width: 34, height: 34)
                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, 6)
            .padding(.horizontal, 8)
            .background(tint.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(quote.isDeleted)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Odpověď na: \(quote.isMine ? "Ty" : otherName), \(quote.summary)")
        .accessibilityHint("Přejde na původní zprávu.")
    }
}

/// Bublinka stavu za mou zprávou. Hladina v ní stoupá s tahem až po výšku podle stavu:
/// odesílá se = kousek, odesláno = půlka, doručeno = plná, přečteno = plná barevná.
private struct DeliveryBubble: View {
    let delivery: ChatModel.Delivery
    /// Průběh nahrávání přílohy.
    let progress: Double?
    /// Jak moc je odkrytá, 0 až 1.
    let reveal: CGFloat

    @Environment(\.colorScheme) private var colorScheme
    private static let size: CGFloat = 18

    var body: some View {
        let isRead = delivery == .read
        let tint = isRead ? SkrblaTheme.positive(colorScheme) : Color.secondary
        VStack(spacing: 3) {
            Circle()
                .fill(tint.opacity(0.15))
                .overlay(alignment: .bottom) {
                    Rectangle().fill(tint).frame(height: Self.size * level * reveal)
                }
                .clipShape(Circle())
                .overlay(Circle().strokeBorder(tint, lineWidth: 1.4))
                .frame(width: Self.size, height: Self.size)
                .scaleEffect(isRead && reveal >= 1 ? 1.15 : 1)
                .animation(.spring(response: 0.3, dampingFraction: 0.5), value: reveal >= 1)
            Text(delivery.title)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(isRead ? AnyShapeStyle(tint) : AnyShapeStyle(.secondary))
                .fixedSize()
        }
        .scaleEffect(0.5 + 0.5 * reveal)
        .opacity(reveal)
        .animation(.snappy, value: delivery)
    }

    private var level: CGFloat {
        switch delivery {
        case .sending, .checking: return 0.15 + 0.3 * (progress ?? 0)
        case .sent: return 0.5
        case .delivered, .read: return 1
        }
    }
}

// MARK: - Tah bublinou

/// Cizí zpráva se táhne doprava na odpověď. Moje doleva: nejdřív odkryje stav doručení, dál založí odpověď.
struct BubbleSwipe: ViewModifier {
    let isMine: Bool
    let canReply: Bool
    let delivery: ChatModel.Delivery?
    let progress: Double?
    let onReply: () -> Void

    @State private var pull: CGFloat = 0
    private static let revealWidth: CGFloat = 64

    /// Od kolika bodů puštění znamená odpověď.
    private var replyDistance: CGFloat { isMine ? 104 : 56 }
    private var willReply: Bool { canReply && pull >= replyDistance }

    func body(content: Content) -> some View {
        // Kam jde táhnout volně, dál jde tah ztuha.
        let limit = canReply ? replyDistance : Self.revealWidth
        content
            .offset(x: isMine ? -pull : pull)
            .background(alignment: isMine ? .trailing : .leading) {
                if isMine, pull > 0, let delivery {
                    DeliveryBubble(delivery: delivery, progress: progress, reveal: min(1, pull / Self.revealWidth))
                        .frame(width: Self.revealWidth)
                        .accessibilityHidden(true)
                }
            }
            .background(alignment: isMine ? .trailing : .leading) {
                let start = isMine ? Self.revealWidth : 0
                if canReply, pull > start {
                    Image(systemName: "arrowshape.turn.up.left.fill")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(.secondary)
                        .scaleEffect(willReply ? 1.2 : 0.8)
                        .opacity(min(1, (pull - start) / (replyDistance - start)))
                        .frame(width: replyDistance - start)
                        .padding(.trailing, start)
                        .animation(.snappy, value: willReply)
                        .accessibilityHidden(true)
                }
            }
            .gesture(HorizontalPan(isEnabled: isMine ? delivery != nil : canReply, isLeftward: isMine) { distance in
                pull = distance <= limit ? distance : limit + (distance - limit) * 0.2
            } onEnded: { isCompleted in
                if isCompleted, willReply { onReply() }
                withAnimation(.snappy) { pull = 0 }
            })
            .sensoryFeedback(.impact(weight: .light), trigger: willReply) { _, isPast in isPast }
    }
}

/// Vodorovný tah po bublině, který nebere svislé posouvání ani návrat od okraje. Stejné řešení jako v Dartiqu.
private struct HorizontalPan: UIGestureRecognizerRepresentable {
    var isEnabled: Bool
    var isLeftward: Bool
    var onChanged: (CGFloat) -> Void
    var onEnded: (_ isCompleted: Bool) -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.delegate = context.coordinator
        pan.maximumNumberOfTouches = 1
        updateUIGestureRecognizer(pan, context: context)
        return pan
    }

    func updateUIGestureRecognizer(_ recognizer: UIPanGestureRecognizer, context: Context) {
        context.coordinator.isEnabled = isEnabled
        context.coordinator.isLeftward = isLeftward
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        switch recognizer.state {
        case .began, .changed:
            let distance = recognizer.translation(in: recognizer.view).x
            onChanged(max(0, isLeftward ? -distance : distance))
        case .ended: onEnded(true)
        case .cancelled, .failed: onEnded(false)
        default: break
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var isEnabled = true
        var isLeftward = false

        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard isEnabled, let pan = recognizer as? UIPanGestureRecognizer else { return false }
            // Levý okraj patří systémovému návratu.
            if let window = pan.view?.window, pan.location(in: window).x < 28 { return false }
            let velocity = pan.velocity(in: pan.view)
            return abs(velocity.x) > abs(velocity.y) * 2 && (velocity.x < 0) == isLeftward
        }

        /// Posouvání seznamu a návrat tahem po obsahu počkají, až se tady rozhodne.
        func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
            if other === navigationController(of: recognizer.view)?.interactiveContentPopGestureRecognizer { return true }
            return other is UIPanGestureRecognizer && other.view is UIScrollView && !(other is UIScreenEdgePanGestureRecognizer)
        }

        private func navigationController(of view: UIView?) -> UINavigationController? {
            var responder: UIResponder? = view
            while let current = responder {
                if let controller = current as? UIViewController {
                    return controller as? UINavigationController ?? controller.navigationController
                }
                responder = current.next
            }
            return nil
        }
    }
}
