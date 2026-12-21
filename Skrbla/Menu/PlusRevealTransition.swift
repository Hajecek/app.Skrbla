//
//  PlusRevealTransition.swift
//  Skrbla
//
//  Obrazovka přidání se rozvine v kruhu z pluska ve spodní liště a při zavření se do něj stáhne.
//  Napřed jede limetková vlna z tlačítka a obrazovka se odkrývá těsně za ní.
//

import SwiftUI
import UIKit

enum PlusButton {
    static let size = CGSize(width: 58, height: 42)
    static let gradient = [Color(red: 0.90, green: 1.0, blue: 0.42), SkrblaTheme.lime]
    static let arm: CGFloat = 8.5
    static let lineWidth: CGFloat = 2.8
}

/// Odkud okno vyroste a jak velký displej zaplní.
struct PlusOrigin {
    var button = CGRect(origin: .zero, size: PlusButton.size)
    var screen: CGSize = .zero
    var safeArea = EdgeInsets()

    /// Polohu čte přímo z lišty: kvůli různě dlouhým popiskům neleží plus přesně uprostřed
    /// a při scrollování se lišta zmenšuje.
    @MainActor
    static func current(icon: UIImage) -> PlusOrigin {
        let windows = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
        for window in windows {
            guard let tabBar = firstView(in: window, where: { $0 is UITabBar }) else { continue }
            let bounds = window.bounds
            var origin = PlusOrigin(
                button: CGRect(
                    x: bounds.midX - PlusButton.size.width / 2,
                    y: bounds.maxY - 52 - PlusButton.size.height / 2,
                    width: PlusButton.size.width,
                    height: PlusButton.size.height
                ),
                screen: bounds.size,
                safeArea: EdgeInsets(
                    top: window.safeAreaInsets.top,
                    leading: window.safeAreaInsets.left,
                    bottom: window.safeAreaInsets.bottom,
                    trailing: window.safeAreaInsets.right
                )
            )
            if let image = firstView(in: tabBar, where: { ($0 as? UIImageView)?.image?.size == icon.size }) {
                let frame = image.layer.convert(image.layer.bounds, to: window.layer)
                if frame.width > 0, bounds.contains(frame) { origin.button = frame }
            }
            return origin
        }
        return PlusOrigin()
    }

    @MainActor
    private static func firstView(in view: UIView, where matches: (UIView) -> Bool) -> UIView? {
        if matches(view) { return view }
        for subview in view.subviews {
            if let found = firstView(in: subview, where: matches) { return found }
        }
        return nil
    }
}

private struct PlusGlyph: Shape {
    func path(in rect: CGRect) -> Path {
        let arm = PlusButton.arm * rect.width / PlusButton.size.width
        var path = Path()
        path.move(to: CGPoint(x: rect.midX - arm, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.midX + arm, y: rect.midY))
        path.move(to: CGPoint(x: rect.midX, y: rect.midY - arm))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.midY + arm))
        return path
    }
}

struct PlusReveal: ViewModifier, Animatable {
    var progress: CGFloat
    let origin: PlusOrigin
    /// Při omezeném pohybu se obrazovka jen prolne.
    let onlyFades: Bool

    private var source: CGRect { origin.button }
    private var screen: CGSize { origin.screen }

    /// Počká, až hlavní vlákno dokončí stavbu obrazovky a dvakrát po sobě stihne snímek.
    /// Obvykle to trvá dva až tři snímky, déle než půl vteřiny se nečeká nikdy.
    @MainActor
    static func waitForSteadyFrames() async {
        let clock = ContinuousClock()
        let start = clock.now
        var steady = 0
        while steady < 2, clock.now - start < .milliseconds(500), !Task.isCancelled {
            let before = clock.now
            try? await Task.sleep(for: .milliseconds(16))
            steady = clock.now - before < .milliseconds(28) ? steady + 1 : 0
        }
    }

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    private var clamped: CGFloat { min(1, max(0, progress)) }

    private var center: CGPoint { CGPoint(x: source.midX, y: source.midY) }

    /// O kolik limetková vlna přerostla tlačítko. Rozjíždí se pozvolna a stejně měkce dosedá.
    private var growth: CGFloat {
        let farthestCorner = hypot(max(center.x, screen.width - center.x), max(center.y, screen.height - center.y))
        return (farthestCorner + 60) * pow(clamped, 1.35)
    }

    /// Obrazovka se odkrývá za vlnou, na začátku je v plusku schovaná celá.
    private var contentRadius: CGFloat {
        // Malý kruh je čistě limetkový, velkou obrazovku už lemuje jen tenký proužek.
        growth < 400 ? max(0, growth - 60) * 390 / 340 : growth - 10
    }

    func body(content: Content) -> some View {
        let scale = onlyFades ? 1 : 1.08 - 0.08 * clamped
        let anchor = UnitPoint(
            x: screen.width > 0 ? center.x / screen.width : 0.5,
            y: screen.height > 0 ? center.y / screen.height : 1
        )

        content
            .visualEffect { view, _ in view.scaleEffect(scale, anchor: anchor) }
            .clipShape(RevealCircle(center: center, radius: onlyFades ? .infinity : contentRadius))
            .opacity(onlyFades ? clamped : 1)
            .background(alignment: .topLeading) {
                // Pod hotovou obrazovkou by vlna jen zbytečně ležela.
                if !onlyFades, clamped < 1 {
                    wave
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
    }

    /// Tlačítko, které se rozpíná do kruhu. Samotné plus zůstává na místě.
    private var wave: some View {
        let frame = source.insetBy(dx: -growth, dy: -growth)
        return ZStack {
            Capsule()
                .fill(LinearGradient(
                    colors: PlusButton.gradient,
                    startPoint: .topLeading,
                    endPoint: UnitPoint(x: 0.6, y: 1)
                ))
                .frame(width: frame.width, height: frame.height)
            PlusGlyph()
                .stroke(
                    SkrblaTheme.ink,
                    style: StrokeStyle(
                        lineWidth: PlusButton.lineWidth * source.width / PlusButton.size.width,
                        lineCap: .round
                    )
                )
                .frame(width: source.width, height: source.height)
        }
        .frame(width: frame.width, height: frame.height)
        .offset(x: frame.minX, y: frame.minY)
    }
}

private struct RevealCircle: Shape {
    let center: CGPoint
    let radius: CGFloat

    func path(in rect: CGRect) -> Path {
        guard radius.isFinite else { return Path(rect) }
        return Path(ellipseIn: CGRect(
            x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2
        ))
    }
}

extension Animation {
    static let plusOpen = Animation.spring(response: 0.58, dampingFraction: 1)
    /// Za jak dlouho po otevření okno zakryje celý displej.
    static let plusOpenDuration: TimeInterval = 0.75
    static let plusClose = Animation.spring(response: 0.5, dampingFraction: 1)
}
