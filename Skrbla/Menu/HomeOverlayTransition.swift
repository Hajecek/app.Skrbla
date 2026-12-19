//
//  HomeOverlayTransition.swift
//  Skrbla
//
//  Profil a analýzy se rozvinou ze svého tlačítka v hlavičce: kopie tlačítka roste
//  a prolne se do okna, které se zvětšuje ze stejného místa. Vyhledávání roztáhne
//  pole z hlavičky, asistent se prolne. Pozadí se mezitím rozostří a ztmaví.
//

import SwiftUI

/// Rozměr celého displeje a horní okraj bezpečné oblasti.
nonisolated struct ScreenMetrics: Equatable, Sendable {
    var size: CGSize = .zero
    var safeTop: CGFloat = 0
}

/// Rozměry hlavičky domovské obrazovky, ze kterých přechody vycházejí.
enum HomeHeader {
    static let height: CGFloat = 44
    static let margin: CGFloat = 16
    static let spacing: CGFloat = 12
    static let avatarSize: CGFloat = 42
    /// Okraje vyhledávacího pole: vlevo je avatar, vpravo analýzy (při hledání křížek).
    static let searchLeading = margin + avatarSize + spacing
    static let searchTrailing = margin + height + spacing
}

/// Tlačítko, ze kterého se okno rozvine.
struct ZoomSource {
    enum Content {
        case avatar(LocalUser?)
        case symbol(String)
    }

    let content: Content
    let size: CGFloat
    let centerX: CGFloat

    static func avatar(_ user: LocalUser?) -> ZoomSource {
        ZoomSource(
            content: .avatar(user),
            size: HomeHeader.avatarSize,
            centerX: HomeHeader.margin + HomeHeader.avatarSize / 2
        )
    }

    /// Poslední tlačítko hlavičky.
    static func analytics(screen: ScreenMetrics) -> ZoomSource {
        ZoomSource(
            content: .symbol("chart.bar.fill"),
            size: HomeHeader.height,
            centerX: screen.size.width - HomeHeader.margin - HomeHeader.height / 2
        )
    }
}

private struct ZoomSourceCopy: View {
    let content: ZoomSource.Content
    let size: CGFloat

    var body: some View {
        switch content {
        case .avatar(let user):
            UserAvatarView(user: user, size: size, showsBorder: false)
        case .symbol(let name):
            Image(systemName: name)
                .font(.system(size: size * 18 / HomeHeader.height, weight: .semibold))
                .foregroundStyle(.primary)
                .frame(width: size, height: size)
                .background(.primary.opacity(0.14), in: Circle())
        }
    }
}

private struct OverlayZoom: ViewModifier, Animatable {
    var progress: CGFloat
    let screen: ScreenMetrics
    let source: ZoomSource
    /// V jakém rozmezí průběhu se kopie tlačítka ztratí.
    let copyFade: ClosedRange<CGFloat>

    private static let renderedCopySize: CGFloat = 160

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    private var width: CGFloat {
        source.size + (screen.size.width - source.size) * progress
    }

    /// Střed rozvíjeného okna v souřadnicích displeje.
    private var center: CGPoint {
        let start = CGPoint(
            x: source.centerX,
            y: screen.safeTop + HomeHeader.height / 2
        )
        // Dráha není přímka, ale mírný oblouk dolů a do středu.
        let arc = progress * (1 - progress)
        return CGPoint(
            x: start.x + (screen.size.width / 2 - start.x) * progress + (start.x < screen.size.width / 2 ? 36 : -36) * arc,
            y: start.y + (screen.size.height / 2 - start.y) * progress + 76 * arc
        )
    }

    private var copyOpacity: CGFloat {
        let span = copyFade.upperBound - copyFade.lowerBound
        return min(1, max(0, (copyFade.upperBound - progress) / span))
    }

    func body(content: Content) -> some View {
        let screen = screen
        let scale = screen.size.width > 0 ? max(width / screen.size.width, 0.01) : 1
        let shift = CGSize(
            width: center.x - screen.size.width / 2,
            height: center.y - screen.size.height / 2
        )

        content
            .clipShape(ScreenShape(screen: screen, cornerRadius: 44 * min(1, max(0, 1 - progress) * 6)))
            .visualEffect { view, proxy in
                let frame = proxy.frame(in: .global)
                return view
                    .scaleEffect(scale, anchor: UnitPoint(
                        x: 0.5,
                        y: frame.height > 0 ? (screen.size.height / 2 - frame.minY) / frame.height : 0.5
                    ))
                    .offset(shift)
            }
            .opacity(min(1, max(0, progress * 1.1)))
            .overlay(alignment: .topLeading) {
                if copyOpacity > 0 {
                    ZoomSourceCopy(content: source.content, size: Self.renderedCopySize)
                        .scaleEffect(width / Self.renderedCopySize)
                        .opacity(copyOpacity)
                        .position(x: center.x, y: center.y - screen.safeTop)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
    }
}

/// Obdélník celého displeje v souřadnicích obsahu, který začíná až pod stavovým řádkem.
private struct ScreenShape: Shape {
    let screen: ScreenMetrics
    let cornerRadius: CGFloat

    func path(in rect: CGRect) -> Path {
        Path(
            roundedRect: CGRect(origin: CGPoint(x: 0, y: -screen.safeTop), size: screen.size),
            cornerRadius: cornerRadius,
            style: .continuous
        )
    }
}

/// Zavírání asistenta: celé okno se zmenší k bodu v horní části displeje a zmizí.
private struct AssistantShrink: ViewModifier, Animatable {
    /// 0 = otevřené okno, 1 = zmenšené a neviditelné.
    var progress: CGFloat
    let screen: ScreenMetrics

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        let screen = screen
        // Pružina vystřelí hned, okno se ale má rozjet pozvolna a teprve pak zrychlit.
        let eased = pow(min(1, max(0, progress)), 2.6)
        let scale = 1 - 0.85 * eased

        content
            .clipShape(ScreenShape(screen: screen, cornerRadius: 44 * min(1, eased * 20)))
            .visualEffect { view, proxy in
                let frame = proxy.frame(in: .global)
                return view.scaleEffect(scale, anchor: UnitPoint(
                    x: 0.5,
                    y: frame.height > 0 ? (screen.size.height * 0.204 - frame.minY) / frame.height : 0.2
                ))
            }
            .opacity(max(0, 1 - 1.35 * eased))
    }
}

extension AnyTransition {
    /// Otevření počká, až se domovská obrazovka rozostří.
    static func assistant(screen: ScreenMetrics) -> AnyTransition {
        .asymmetric(
            insertion: .opacity.animation(.easeInOut(duration: 0.46).delay(0.2)),
            removal: .modifier(
                active: AssistantShrink(progress: 1, screen: screen),
                identity: AssistantShrink(progress: 0, screen: screen)
            )
        )
    }

    static func overlayZoom(screen: ScreenMetrics, source: ZoomSource) -> AnyTransition {
        func zoom(fade: ClosedRange<CGFloat>) -> AnyTransition {
            .modifier(
                active: OverlayZoom(progress: 0, screen: screen, source: source, copyFade: fade),
                identity: OverlayZoom(progress: 1, screen: screen, source: source, copyFade: fade)
            )
        }
        return .asymmetric(insertion: zoom(fade: 0.35...0.66), removal: zoom(fade: 0.2...0.42))
    }

    static var searchReveal: AnyTransition {
        .modifier(active: SearchReveal(progress: 0), identity: SearchReveal(progress: 1))
    }
}

extension EnvironmentValues {
    /// 0 = pole má podobu z hlavičky, 1 = vyhledávání je otevřené.
    @Entry var searchRevealProgress: CGFloat = 1
}

/// Průběh jen předá dovnitř, SearchView podle něj roztáhne pole a prolne obsah.
private struct SearchReveal: ViewModifier, Animatable {
    var progress: CGFloat

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        content.environment(\.searchRevealProgress, min(1, max(0, progress)))
    }
}

extension Animation {
    static let homeOverlay = Animation.spring(response: 0.4, dampingFraction: 1)
}

/// Rozostření a ztmavení obrazovky pod otevřeným oknem.
struct OverlayBackdrop: ViewModifier, Animatable {
    var progress: CGFloat
    let tint: Color
    /// Pod vyhledáváním obsah nejdřív zhasne a až pak se rozostří.
    let fadesFirst: Bool

    private var clamped: CGFloat { min(1, max(0, progress)) }

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        content
            .blur(radius: 30 * (fadesFirst ? pow(clamped, 3) : clamped))
            .overlay {
                // Ztmavení nabíhá rychleji než rozostření.
                let strength = 1 - pow(1 - clamped, fadesFirst ? 1.4 : 2.5)
                tint
                    .opacity((fadesFirst ? 0.86 : 0.8) * strength)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
            }
    }
}

/// Avatar se při stisku zvětší jako interaktivní sklo.
struct AvatarPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 1.16 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

/// Odcházející vrstva hned přestane přijímat dotyky, aby při dobíhání animace neblokovala lištu.
private struct InertOnExit: Transition {
    func body(content: Content, phase: TransitionPhase) -> some View {
        content.allowsHitTesting(phase != .didDisappear)
    }
}

extension AnyTransition {
    func inertOnExit() -> AnyTransition {
        combined(with: AnyTransition(InertOnExit()))
    }
}
