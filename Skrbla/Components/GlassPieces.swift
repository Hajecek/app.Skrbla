//
//  GlassPieces.swift
//  Skrbla
//
//  Sdílené prvky domovské obrazovky a jejích překryvných oken.
//

import SwiftUI

enum HomeOverlay: Hashable {
    case profile
    case analytics
    case search
    case assistant
}

extension EnvironmentValues {
    @Entry var openExpense: ((Expense) -> Void)?
    @Entry var openHomeOverlay: ((HomeOverlay) -> Void)?
    @Entry var openSubscriptions: (() -> Void)?
    /// Vyhledávací pole právě zastupuje pole z domovské hlavičky.
    @Entry var isSearchFieldActive: Binding<Bool> = .constant(false)
    @Entry var setTabBarCollapsed: ((Bool) -> Void)?
}

struct GlassIconButton: View {
    let systemImage: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.primary)
                .frame(width: 44, height: 44)
                .glassEffect(.regular.interactive(), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

struct IconCircle: View {
    let systemImage: String
    let color: Color

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 40, height: 40)
            .background(color, in: Circle())
    }
}

struct PageDots: View {
    let count: Int
    let current: Int

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<count, id: \.self) { index in
                Circle()
                    .fill(.primary.opacity(index == current ? 0.5 : 0.25))
                    .frame(width: index == current ? 6 : 5, height: index == current ? 6 : 5)
            }
        }
        .animation(.default, value: current)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Stránka \(current + 1) z \(count)")
    }
}

private struct CardBackground: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    let isTranslucent: Bool

    func body(content: Content) -> some View {
        content.background(
            isTranslucent && colorScheme == .dark
                ? Color.white.opacity(0.09)
                : SkrblaTheme.surface(colorScheme),
            in: RoundedRectangle(cornerRadius: 28, style: .continuous)
        )
    }
}

private struct TabBarCollapse: ViewModifier {
    @Environment(\.setTabBarCollapsed) private var setCollapsed
    let isEnabled: Bool
    @State private var isDragging = false

    func body(content: Content) -> some View {
        content
            .onScrollPhaseChange { _, phase in
                isDragging = phase == .interacting
            }
            .onScrollGeometryChange(for: CGFloat.self) { geometry in
                geometry.contentOffset.y + geometry.contentInsets.top
            } action: { old, new in
                guard isEnabled else { return }
                if new < 12 {
                    setCollapsed?(false)
                } else if isDragging {
                    // Jen tah prstem; odpružení na konci obsahu lištu měnit nemá.
                    if new - old > 2 { setCollapsed?(true) }
                    if new - old < -2 { setCollapsed?(false) }
                }
            }
    }
}

extension View {
    /// Při scrollování dolů zmenší spodní lištu, při scrollování nahoru ji vrátí.
    func collapsesTabBar(_ isEnabled: Bool = true) -> some View {
        modifier(TabBarCollapse(isEnabled: isEnabled))
    }

    func homeCard(translucent: Bool = false) -> some View {
        modifier(CardBackground(isTranslucent: translucent))
    }
}
