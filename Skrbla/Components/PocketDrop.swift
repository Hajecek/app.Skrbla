//
//  PocketDrop.swift
//  Skrbla
//
//  Automatické spoření po výdaji: vyjede kapsička z webu, spadnou do ní drobné a nit kolem ní se došije.
//

import SwiftUI

struct PocketDrop: View {
    /// Než mince dopadne a dá se přečíst, kolik v kapsičce je.
    static let duration = 2.7

    let deposit: PocketDeposit
    /// Odkud mince vyletí, měřeno od středu horního okraje kapsičky.
    let origin: CGSize
    let isLeaving: Bool

    @State private var step = Step.hidden
    @AppStorage("home.hideBalances") private var hideBalances = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private enum Step: Int, Comparable {
        case hidden, shown, tossed, caught

        static func < (a: Step, b: Step) -> Bool { a.rawValue < b.rawValue }
    }

    private static let size = CGSize(width: 174, height: 160)

    private var hasCaught: Bool { step == .caught }
    private var pocket: AutoSaving.Pocket { hasCaught ? deposit.to : deposit.from }
    private var isFull: Bool { deposit.to.saved >= deposit.to.target }

    var body: some View {
        ZStack(alignment: .top) {
            // Vnitřek kapsy, mince padá mezi něj a přední díl.
            PocketCloth()
                .fill(SkrblaTheme.limeDeep.mix(with: .black, by: 0.35))
                .scaleEffect(x: 0.95, anchor: .top)
                .offset(y: -8)
            if !reduceMotion {
                PennyFlight(progress: step >= .tossed ? 1 : 0, origin: origin)
                    .animation(.timingCurve(0.3, 0, 0.75, 0.9, duration: 0.65), value: step >= .tossed)
            }
            front
                .keyframeAnimator(initialValue: 1.0, trigger: hasCaught) { view, scale in
                    view.scaleEffect(x: 2 - scale, y: scale, anchor: .bottom)
                } keyframes: { _ in
                    CubicKeyframe(reduceMotion ? 1 : 0.93, duration: 0.09)
                    SpringKeyframe(1, duration: 0.5, spring: .bouncy(duration: 0.35, extraBounce: 0.2))
                }
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .overlay(alignment: .bottom) { tag }
        .rotationEffect(.degrees(reduceMotion ? 0 : step == .hidden ? 9 : -3))
        .offset(y: reduceMotion || (step >= .shown && !isLeaving) ? 0 : 420)
        .opacity(reduceMotion && (step == .hidden || isLeaving) ? 0 : 1)
        .animation(reduceMotion ? .easeOut(duration: 0.3) : .spring(duration: 0.6, bounce: 0.3), value: step >= .shown)
        .animation(.easeIn(duration: 0.35), value: isLeaving)
        .sensoryFeedback(.impact(weight: .medium), trigger: hasCaught)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.spokenText(deposit))
        .task {
            step = .shown
            try? await Task.sleep(for: .seconds(0.5))
            step = .tossed
            try? await Task.sleep(for: .seconds(0.55))
            withAnimation(.snappy(duration: 0.5)) { step = .caught }
        }
    }

    static func spokenText(_ deposit: PocketDeposit) -> String {
        "\(SkrblaTheme.formatCurrency(deposit.amount)) jde do kapsičky \(deposit.to.name)"
    }

    private var front: some View {
        ZStack {
            PocketCloth().fill(SkrblaTheme.lime)
            PocketHem().stroke(SkrblaTheme.ink.opacity(0.16), lineWidth: 1)
            // Dírky po celém obvodu, nit jen tam, kam už úspory dosáhly.
            PocketSeam().stroke(SkrblaTheme.ink.opacity(0.24), style: Self.stitch)
            PocketSeam()
                .trim(from: 0, to: step == .hidden ? 0 : min(1, pocket.saved / max(1, pocket.target)))
                .stroke(SkrblaTheme.ink, style: Self.stitch)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.7), value: step)
            PocketHemStitch().stroke(SkrblaTheme.ink, style: Self.stitch)
            PocketRivets().fill(SkrblaTheme.mustard)
            PocketRivets().stroke(SkrblaTheme.ink.opacity(0.5), lineWidth: 1)
            VStack(spacing: 3) {
                Image(systemName: pocket.systemImage)
                    .font(.system(size: 18, weight: .semibold))
                    .padding(.bottom, 2)
                Text(pocket.name)
                    .font(.footnote.weight(.semibold))
                Text(hideBalances ? "••••" : SkrblaTheme.formatCurrency(pocket.saved))
                    .font(.system(size: 21, weight: .bold).width(.expanded))
                    .monospacedDigit()
                    .contentTransition(.numericText(value: pocket.saved))
                if !hideBalances {
                    Text(hasCaught && isFull ? "našetřeno" : "z \(SkrblaTheme.formatCurrency(pocket.target))")
                        .font(.caption)
                        .opacity(0.7)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.55)
            .foregroundStyle(SkrblaTheme.ink)
            .padding(.horizontal, 24)
            .padding(.top, 14)
        }
        // Velikost písma drží střih kapsy, celou větu řekne VoiceOver.
        .dynamicTypeSize(.large)
    }

    /// Kolik právě přibylo, jako visačka na webu.
    private var tag: some View {
        Text("+\(SkrblaTheme.formatCurrency(deposit.amount))")
            .font(.system(size: 17, weight: .bold))
            .foregroundStyle(SkrblaTheme.ink)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 14)
            .frame(height: 34)
            .background(Color(hex: 0xD9D3F7), in: Capsule())
            .rotationEffect(.degrees(-3))
            .scaleEffect(hasCaught || reduceMotion ? 1 : 0.2)
            .opacity(hasCaught ? 1 : 0)
            .offset(y: 16)
            .animation(.spring(duration: 0.45, bounce: 0.45), value: hasCaught)
            .dynamicTypeSize(.large)
    }

    private static let stitch = StrokeStyle(lineWidth: 2.2, lineCap: .butt, dash: [7.4, 4.8])
}

/// Drobné vyskočí z částky a obloukem spadnou za přední díl kapsy.
private struct PennyFlight: View, Animatable {
    var progress: Double
    let origin: CGSize

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    private static let size: CGFloat = 46

    var body: some View {
        let rest = 1 - progress
        // Kvadratická křivka: z částky nahoru a do středu kapsy.
        let lift = CGSize(width: origin.width * 0.75, height: origin.height - 130)
        let x = rest * rest * origin.width + 2 * rest * progress * lift.width
        let y = rest * rest * origin.height + 2 * rest * progress * lift.height + progress * progress * 54
        ZStack {
            Circle().fill(SkrblaTheme.mustard)
            Circle().strokeBorder(SkrblaTheme.ink, lineWidth: 2.5)
            Circle().strokeBorder(SkrblaTheme.ink.opacity(0.35), lineWidth: 1).padding(5.5)
            Text("Kč")
                .font(.system(size: 14, weight: .black))
                .foregroundStyle(SkrblaTheme.ink)
        }
        .frame(width: Self.size, height: Self.size)
        .rotation3DEffect(.degrees(progress * 720), axis: (1, 0.25, 0), perspective: 0.4)
        .scaleEffect(min(1, 0.3 + progress * 4))
        .opacity(progress >= 1 ? 0 : min(1, progress * 14))
        .offset(x: x, y: y - Self.size / 2)
        .accessibilityHidden(true)
    }
}

// MARK: - Střih kapsy

/// Stejné křivky jako na webu (`views/plan/pocket.php`), kreslené do plátna 200 × 184.
private extension Path {
    func fitted(_ rect: CGRect) -> Path {
        applying(CGAffineTransform(translationX: rect.minX, y: rect.minY).scaledBy(x: rect.width / 200, y: rect.height / 184))
    }

    mutating func line(_ x: CGFloat, _ y: CGFloat) { addLine(to: CGPoint(x: x, y: y)) }

    mutating func curve(_ controlX: CGFloat, _ controlY: CGFloat, _ x: CGFloat, _ y: CGFloat) {
        addQuadCurve(to: CGPoint(x: x, y: y), control: CGPoint(x: controlX, y: controlY))
    }
}

private struct PocketCloth: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: 14, y: 0))
            path.line(186, 0)
            path.curve(200, 0, 200, 14)
            path.line(200, 134)
            path.curve(200, 144, 191, 148)
            path.line(107, 182)
            path.curve(100, 185, 93, 182)
            path.line(9, 148)
            path.curve(0, 144, 0, 134)
            path.line(0, 14)
            path.curve(0, 0, 14, 0)
            path.closeSubpath()
        }.fitted(rect)
    }
}

private struct PocketSeam: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: 11, y: 40))
            path.line(11, 131)
            path.curve(11, 137, 17, 140)
            path.line(95, 171)
            path.curve(100, 173, 105, 171)
            path.line(183, 140)
            path.curve(189, 137, 189, 131)
            path.line(189, 40)
        }.fitted(rect)
    }
}

private struct PocketHem: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: 0, y: 31))
            path.line(200, 31)
        }.fitted(rect)
    }
}

private struct PocketHemStitch: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: 27, y: 20))
            path.line(173, 20)
        }.fitted(rect)
    }
}

private struct PocketRivets: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            for x in [14.0, 186.0] {
                path.addEllipse(in: CGRect(x: x - 4.5, y: 15.5, width: 9, height: 9))
            }
        }.fitted(rect)
    }
}

extension AutoSaving.Pocket {
    /// Ikony z webu (`App\Plan\Catalog::ICONS`) v systémovém písmu.
    var systemImage: String {
        switch icon {
        case "star": return "star.fill"
        case "sun": return "sun.max.fill"
        case "watch": return "applewatch"
        case "car": return "car.fill"
        case "phone": return "iphone"
        case "laptop": return "laptopcomputer"
        case "house": return "house.fill"
        case "sofa": return "sofa.fill"
        case "ticket": return "ticket.fill"
        case "heart": return "heart.fill"
        case "gift": return "gift.fill"
        case "ball": return "basketball.fill"
        case "book": return "book.fill"
        case "paw": return "pawprint.fill"
        case "shield": return "shield.fill"
        default: return "calendar"
        }
    }
}
