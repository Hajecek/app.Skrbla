//
//  ReceiptScanningView.swift
//  Skrbla
//
//  Čtení účtenky: maskot v brýlích kouká přes okraj fotky a svítí na ni paprskem.
//

import SwiftUI

struct ReceiptScanningView: View {
    /// Jak sken dopadl.
    enum Outcome: Equatable {
        /// Počet přečtených položek.
        case found(Int)
        case failed(ReceiptProblem)
    }

    /// Prázdné, dokud se fotky připravují.
    let photos: [ReceiptScanPhoto]
    /// `nil` = server ještě čte.
    let outcome: Outcome?

    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var started = Date()
    /// Kdy sken skončil, fotka se pak už nevymění.
    @State private var ended: Date?

    private var isDone: Bool { if case .found = outcome { true } else { false } }
    private var problem: ReceiptProblem? { if case .failed(let problem) = outcome { problem } else { nil } }

    var body: some View {
        GeometryReader { space in
            let aspects = photos.isEmpty ? [BlankReceipt.aspect] : photos.map(\.aspect)
            let stage = ReceiptScanStage(size: space.size, aspects: aspects)
            TimelineView(.animation) { timeline in
                scene(stage, size: space.size, time: max(0, timeline.date.timeIntervalSince(started)))
            }
            // Vedle velkého písma by z maskota zbyla tečka.
            .opacity(space.size.height < 120 ? 0 : 1)
        }
        .padding(.top, 8)
        .padding(.bottom, 24)
        .onChange(of: photos.count) { started = Date() }
        .onChange(of: outcome) { _, outcome in
            ended = outcome == nil ? nil : Date()
            // Další pokus se stejnou fotkou jede zase odshora.
            if outcome == nil { started = Date() }
        }
        .sensoryFeedback(trigger: outcome) { _, outcome in
            switch outcome {
            case .found: .success
            case .failed(.unclear): .warning
            case .failed: .error
            case nil: nil
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityHidden(problem != nil)
    }

    private var label: String {
        if case .found(let count) = outcome { return "Mám to, \(ExpenseItem.countText(count))" }
        return "Čtu účtenku. Dlouhá účtenka může trvat i půl minuty."
    }

    // MARK: - Scéna

    private func scene(_ stage: ReceiptScanStage, size: CGSize, time: Double) -> some View {
        let moment = moment(stage, time: time)
        let photo = photos.isEmpty ? nil : photos[moment.photo % photos.count]
        let paper = stage.photo(photo?.aspect ?? BlankReceipt.aspect)
        let lamp = CGPoint(x: size.width / 2, y: stage.top + stage.mascot * 0.5)
        let beamY = stage.photoTop + paper.window.height * moment.beam
        // Paprsek zhasne, když je konec nebo když pod ním zrovna není fotka.
        let light = outcome != nil ? 0 : (1 - abs(moment.slide)) * (reduceMotion ? 0.75 + 0.25 * sin(time * 2) : 1)

        return ZStack(alignment: .top) {
            self.paper(photo, size: paper, moment: moment)
                .grayscale(problem == nil ? 0 : 1)
                .rotationEffect(.degrees(problem == nil ? -1.5 : -5))
                .opacity(problem == nil ? 1 : 0.5)
                .opacity(reduceMotion ? 1 - abs(moment.slide) : 1)
                .offset(x: reduceMotion ? 0 : moment.slide * size.width, y: stage.photoTop)
            LightCone(source: lamp, opening: stage.mascot * 0.42, floor: beamY, spread: paper.window.width + 20)
                .fill(LinearGradient(
                    colors: [SkrblaTheme.lime.opacity(0.6), SkrblaTheme.lime.opacity(0.08)],
                    startPoint: UnitPoint(x: 0.5, y: lamp.y / max(1, size.height)), endPoint: UnitPoint(x: 0.5, y: beamY / max(1, size.height))
                ))
                .opacity(light)
            Capsule()
                .fill(SkrblaTheme.lime)
                .overlay { Capsule().fill(.white.opacity(0.7)).padding(1.5) }
                .frame(width: paper.window.width + 20, height: 5)
                .shadow(color: SkrblaTheme.lime.opacity(0.9), radius: 10)
                .opacity(light)
                .offset(y: beamY - 2.5)
            mascot(stage, moment: moment, time: time)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private func moment(_ stage: ReceiptScanStage, time: Double) -> ReceiptScanMoment {
        let time = ended.map { min(time, $0.timeIntervalSince(started)) } ?? time
        let moment = ReceiptScanMotion(photos: photos.count, sweep: stage.sweep).moment(at: time)
        switch outcome {
        case .found:
            var finished = ReceiptScanMoment.finished
            finished.photo = moment.photo
            return finished
        case .failed:
            return (reduceMotion ? moment.still() : moment).stopped()
        case nil:
            return reduceMotion ? moment.still() : moment
        }
    }

    private func paper(_ photo: ReceiptScanPhoto?, size: ReceiptScanStage.Photo, moment: ReceiptScanMoment) -> some View {
        ZStack {
            if let photo {
                Image(uiImage: photo.image).resizable()
            } else {
                BlankReceipt().transition(.opacity)
            }
            RowLights(rows: photo?.rows ?? BlankReceipt.rows, read: moment.read, glow: moment.glow)
                .blendMode(.multiply)
        }
        .frame(width: size.content.width, height: size.content.height)
        .compositingGroup()
        .offset(y: size.scroll(at: moment.beam))
        .frame(width: size.window.width, height: size.window.height, alignment: .top)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .shadow(color: .black.opacity(scheme == .dark ? 0.5 : 0.18), radius: 16, y: 8)
    }

    private func mascot(_ stage: ReceiptScanStage, moment: ReceiptScanMoment, time: Double) -> some View {
        let motion = reduceMotion ? 0.0 : 1.0
        var pose = CostumePose(feeling: isDone ? .happy : problem?.feeling ?? .calm)
        // Očima jde za paprskem a přitom přejíždí po řádku.
        pose.look = outcome != nil ? .zero : CGPoint(x: sin(time * 2.6) * 0.7 * motion, y: moment.beam * 1.3 - 0.2)
        pose.isBlinking = outcome == nil && motion > 0 && time.truncatingRemainder(dividingBy: 3.7) > 3.58
        // Na konci nadskočí radostí, nebo zavrtí hlavou a svěsí ji.
        let shake = problem == nil ? 0 : ReceiptScanMotion.shake(after: ended.map { time - $0.timeIntervalSince(started) } ?? 0)
        let lift = isDone ? -0.06 : problem == nil ? 0 : 0.05
        return ScannerMascot(size: stage.mascot, pose: pose, light: problem?.light ?? SkrblaTheme.lime)
            .rotationEffect(.degrees(sin(time * 1.6) * 3 * motion + (problem == nil ? 0 : 7)))
            .scaleEffect(isDone && !reduceMotion ? 1.1 : 1)
            .offset(
                x: shake * stage.mascot * 0.1 * motion,
                y: stage.top + sin(time * 2.9) * 2 * motion + lift * stage.mascot * motion
            )
    }
}

// MARK: - Maskot

/// Náš zelený maskot, kterému svítí brýle.
private struct ScannerMascot: View {
    let size: CGFloat
    let pose: CostumePose
    let light: Color

    private static let ink = Color(hex: 0x1E1931)

    var body: some View {
        PlushMascot(size: size) {
            MascotMouth(feeling: pose.feeling)
                .offset(x: pose.look.x * 10, y: 6)
            // Pásek kolem hlavy.
            Capsule()
                .fill(Self.ink)
                .frame(width: 790, height: 70)
                .offset(y: -16)
            goggles
        }
    }

    private var goggles: some View {
        let glass = VisorGlass()
        return ZStack {
            glass
                .fill(LinearGradient(colors: [Color(hex: 0x24361B), Color(hex: 0x0C140D)], startPoint: .top, endPoint: .bottom))
                .overlay {
                    LedEyes(pose: pose, light: light)
                        .offset(x: pose.look.x * 34, y: pose.look.y * 22)
                }
                .overlay {
                    // Odlesk skla.
                    HStack(spacing: 22) {
                        Rectangle().frame(width: 58)
                        Rectangle().frame(width: 20)
                    }
                    .foregroundStyle(.white.opacity(0.18))
                    .frame(height: 400)
                    .rotationEffect(.degrees(28))
                    .offset(x: 176)
                }
                .clipShape(glass)
            glass.stroke(Self.ink, lineWidth: 34)
            glass.stroke(light, lineWidth: 16)
        }
        .frame(width: 610, height: 262)
        .offset(y: 4)
    }
}

// MARK: - Světlo a papír

/// Kužel světla z brýlí k paprsku.
private struct LightCone: Shape {
    let source: CGPoint
    /// Šířka u brýlí.
    let opening: CGFloat
    /// Kde kužel dopadá.
    var floor: CGFloat
    /// Šířka dole.
    var spread: CGFloat

    /// Na konci skenu sjede dolů spolu s paprskem.
    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(floor, spread) }
        set { (floor, spread) = (newValue.first, newValue.second) }
    }

    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: source.x - opening / 2, y: source.y))
            path.addLine(to: CGPoint(x: source.x + opening / 2, y: source.y))
            path.addLine(to: CGPoint(x: source.x + spread / 2, y: floor))
            path.addLine(to: CGPoint(x: source.x - spread / 2, y: floor))
            path.closeSubpath()
        }
    }
}

/// Zvýrazní řádky, přes které už paprsek přejel.
private struct RowLights: View, Animatable {
    let rows: [CGRect]
    var read: Double
    var glow: Double

    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(read, glow) }
        set { (read, glow) = (newValue.first, newValue.second) }
    }

    var body: some View {
        Canvas { canvas, size in
            for row in rows {
                let strength = max(0, min(1, (read - row.midY) / 0.02)) * glow
                guard strength > 0 else { continue }
                let marked = CGRect(
                    x: row.minX * size.width, y: row.minY * size.height, width: row.width * size.width, height: row.height * size.height
                ).insetBy(dx: -4, dy: -1)
                canvas.fill(Path(roundedRect: marked, cornerRadius: 4), with: .color(SkrblaTheme.lime.opacity(0.75 * strength)))
            }
        }
    }
}

/// Papír s čárkami místo textu, než je připravená fotka.
private struct BlankReceipt: View {
    static let aspect: CGFloat = 0.66
    static let rows: [CGRect] = (0..<9).map { CGRect(x: 0.1, y: 0.2 + Double($0) * 0.08, width: 0.8, height: 0.045) }

    private static let paper = Color(hex: 0xEFECE4)
    private static let print = Color(hex: 0x2A2926).opacity(0.22)

    var body: some View {
        Canvas { canvas, size in
            func bar(_ x: Double, _ y: Double, _ width: Double) {
                let bar = CGRect(x: x * size.width, y: y * size.height, width: width * size.width, height: 0.022 * size.height)
                canvas.fill(Path(roundedRect: bar, cornerRadius: bar.height / 2), with: .color(Self.print))
            }
            canvas.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Self.paper))
            bar(0.3, 0.09, 0.4)
            for (index, row) in Self.rows.enumerated() {
                let y = row.midY - 0.011
                bar(row.minX + 0.02, y, [0.42, 0.3, 0.5, 0.36][index % 4])
                bar(row.maxX - 0.17, y, 0.15)
            }
        }
    }
}

#Preview("Bez fotky") {
    ReceiptScanningView(photos: [], outcome: nil)
}

#Preview("Hotovo") {
    ReceiptScanningView(photos: [], outcome: .found(7)).preferredColorScheme(.dark)
}
