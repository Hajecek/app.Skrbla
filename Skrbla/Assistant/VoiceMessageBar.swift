//
//  VoiceMessageBar.swift
//  Skrbla
//
//  Obsah pole pro zprávu při nahrávání hlasovky a bublina se zámkem nad ním.
//  Rozměry a časy jsou odměřené z předlohy.
//

import SwiftUI

// MARK: - Obsah pole

struct VoiceMessageBar: View {
    @ObservedObject var recorder: VoiceRecorder
    /// O kolik prst odtáhl mikrofon doleva.
    let drag: CGFloat
    let onDelete: () -> Void

    /// Nápověda zmizí, jakmile k ní vlna doroste.
    private static let hintDuration: Double = 0.95
    @State private var isHintShown = true

    private var phase: VoiceRecorder.Phase { recorder.phase }

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            ZStack {
                recording(size)
                if phase == .preview {
                    preview(size)
                }
                if phase == .deleting {
                    DeletingWave(
                        samples: recorder.samples,
                        duration: recorder.duration,
                        size: size,
                        showsBinEntrance: recorder.isDeletedByDrag
                    )
                }
            }
            .frame(width: size.width, height: size.height)
        }
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .task(id: recorder.isRecording) {
            guard recorder.isRecording else { return }
            isHintShown = true
            try? await Task.sleep(for: .seconds(Self.hintDuration))
            if !Task.isCancelled { isHintShown = false }
        }
    }

    // MARK: Nahrávání

    @ViewBuilder
    private func recording(_ size: CGSize) -> some View {
        let isShown = recorder.isRecording

        ZStack {
            if isShown {
                TimelineView(.animation) { timeline in
                    let elapsed = max(0, timeline.date.timeIntervalSince(recorder.startedAt))
                    ZStack {
                        Circle()
                            .fill(Color(hex: 0xF5495A))
                            .frame(width: 8, height: 8)
                            .opacity((cos((elapsed - 0.25) * .pi) + 1) / 2)
                            .position(x: 20, y: size.height / 2)

                        Text(voiceTime(elapsed))
                            .font(.system(size: 15))
                            .monospacedDigit()
                            .foregroundStyle(Color.primary.opacity(0.75))
                            .fixedSize()
                            .position(x: 57, y: size.height / 2)
                            .accessibilityLabel("Nahrávám \(voiceTime(elapsed))")

                        LiveWave(samples: recorder.samples, elapsed: elapsed)
                            .frame(width: max(0, size.width - 63 - 83), height: size.height)
                            .position(x: (83 + size.width - 63) / 2, y: size.height / 2)
                            .opacity(isHintShown ? 0 : 1)
                            .animation(.linear(duration: 0.1), value: isHintShown)
                    }
                }

                HStack(spacing: 8) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 11, weight: .semibold))
                    Text("Zrušte přejetím")
                        .font(.system(size: 16))
                }
                .foregroundStyle(Color.primary.opacity(0.75))
                .position(x: size.width / 2 - 4 + drag * 0.5, y: size.height / 2)
                .opacity(isHintShown ? max(0, 1 + drag / 90) : 0)
                .animation(.easeOut(duration: 0.18), value: isHintShown)
                .transition(.opacity)
            }
        }
        // Přichází až po zmizení pole pro zprávu, odchází skoro hned.
        .transaction(value: isShown) { transaction in
            transaction.animation = isShown ? .easeOut(duration: 0.15).delay(0.1) : .easeOut(duration: 0.06)
        }
    }

    // MARK: Náhled

    private func preview(_ size: CGSize) -> some View {
        PreviewContent(recorder: recorder, size: size, onDelete: onDelete)
            .transition(.identity)
    }
}

private struct PreviewContent: View {
    @ObservedObject var recorder: VoiceRecorder
    let size: CGSize
    let onDelete: () -> Void

    @State private var isShown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private func pop(_ delay: Double) -> Animation {
        reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.34, dampingFraction: 0.62).delay(delay)
    }

    var body: some View {
        let width = StaticWave.width(in: size.width)

        ZStack {
            Button(action: onDelete) {
                OutlinedBin()
                    .frame(width: 44, height: size.height)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Smazat nahrávku")
            .scaleEffect(isShown ? 1 : 0.01)
            .animation(pop(0.12), value: isShown)
            .position(x: StaticWave.binX, y: size.height / 2)

            Button(action: recorder.togglePlayback) {
                Image(systemName: recorder.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 19))
                    .contentTransition(.symbolEffect(.replace))
                    .foregroundStyle(Color.primary.opacity(0.75))
                    .frame(width: 36, height: size.height)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(recorder.isPlaying ? "Pozastavit" : "Přehrát nahrávku")
            .scaleEffect(isShown ? 1 : 0.01)
            .animation(pop(0.14), value: isShown)
            .position(x: 60, y: size.height / 2)

            TimelineView(.animation(paused: !recorder.isPlaying)) { _ in
                ZStack {
                    StaticWave(samples: recorder.samples, progress: recorder.playbackProgress)
                        .frame(width: width, height: size.height)
                        .scaleEffect(x: isShown ? 1 : 0.6, y: 1)
                        .position(x: StaticWave.centerX(in: size.width), y: size.height / 2)

                    Text(voiceTime(recorder.playbackTime > 0 ? recorder.playbackTime : recorder.duration))
                        .font(.system(size: 15))
                        .monospacedDigit()
                        .foregroundStyle(Color.primary.opacity(0.75))
                        .fixedSize()
                        .scaleEffect(isShown ? 1 : 0.6)
                        .position(x: size.width - 78, y: size.height / 2)
                }
                .opacity(isShown ? 1 : 0)
                .animation(pop(0.05), value: isShown)
            }
        }
        .buttonStyle(BinPressStyle())
        .onAppear { isShown = true }
    }
}

/// Ikona při stisku zešedne, lišta kolem se rozsvítí sama.
private struct BinPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.45 : 1)
    }
}

func voiceTime(_ seconds: TimeInterval) -> String {
    let total = Int(seconds)
    return "\(total / 60):" + String(format: "%02d", total % 60)
}

// MARK: - Vlna

private enum WaveMetrics {
    static let spacing: CGFloat = 4
    static let bar: CGFloat = 2

    static func height(_ level: CGFloat) -> CGFloat { bar + 22 * level }

    static func draw(_ level: CGFloat, x: CGFloat, in context: GraphicsContext, size: CGSize, opacity: Double) {
        let height = height(level)
        let rect = CGRect(x: x - bar / 2, y: (size.height - height) / 2, width: bar, height: height)
        context.fill(Path(roundedRect: rect, cornerRadius: bar / 2), with: .color(.primary.opacity(opacity)))
    }
}

/// Roste zprava doleva, starší sloupečky odjíždějí a na okrajích mizí.
private struct LiveWave: View {
    let samples: [CGFloat]
    let elapsed: TimeInterval

    var body: some View {
        Canvas { context, size in
            let head = elapsed * VoiceRecorder.sampleRate
            for index in stride(from: samples.count - 1, through: 0, by: -1) {
                let x = size.width - (head - Double(index)) * WaveMetrics.spacing
                if x < -WaveMetrics.bar { break }
                WaveMetrics.draw(samples[index], x: x, in: context, size: size, opacity: 0.5)
            }
        }
        .mask {
            HStack(spacing: 0) {
                LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing).frame(width: 16)
                Color.black
                LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing).frame(width: 16)
            }
        }
        .accessibilityHidden(true)
    }
}

private struct StaticWave: View {
    let samples: [CGFloat]
    var progress: Double = 0

    static let binX: CGFloat = 20.4

    /// Místo mezi přehráváním a časem.
    static func width(in bar: CGFloat) -> CGFloat { max(0, bar - 88 - 108) }
    static func centerX(in bar: CGFloat) -> CGFloat { (88 + bar - 108) / 2 }

    var body: some View {
        Canvas { context, size in
            let count = max(1, Int(size.width / WaveMetrics.spacing))
            for (index, level) in resampledWave(samples, count: count).enumerated() {
                let isPlayed = progress > 0 && Double(index) / Double(count) <= progress
                let x = (CGFloat(index) + 0.5) * size.width / CGFloat(count)
                WaveMetrics.draw(level, x: x, in: context, size: size, opacity: isPlayed ? 1 : 0.5)
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Smazání

/// Průběh smazání. Čas běží od puštění koše, souřadnice jsou od středu lišty.
enum DeleteTimeline {
    static let duration: Double = 1.62

    struct Wave: Equatable {
        /// 1 je původní místo vlny, 0 svislice nad košem.
        var travel: Double
        var y: Double
        var scale: Double
        var angle: Double
    }

    /// Vlna se stáhne, stočí po směru hodin a obloukem doletí nad koš, pak do něj spadne.
    static let wave: [(time: Double, value: Wave)] = [
        (0.000, Wave(travel: 1.000, y: 0, scale: 1.00, angle: 0)),
        (0.050, Wave(travel: 1.000, y: 0, scale: 0.97, angle: 0)),
        (0.075, Wave(travel: 1.000, y: 0, scale: 0.91, angle: 0)),
        (0.100, Wave(travel: 1.000, y: 0, scale: 0.80, angle: 0)),
        (0.125, Wave(travel: 0.995, y: 0, scale: 0.73, angle: 0)),
        (0.150, Wave(travel: 0.968, y: -0.5, scale: 0.60, angle: 3)),
        (0.175, Wave(travel: 0.906, y: -1.4, scale: 0.57, angle: 8.5)),
        (0.200, Wave(travel: 0.774, y: -3.5, scale: 0.50, angle: 20)),
        (0.225, Wave(travel: 0.706, y: -4.7, scale: 0.45, angle: 27)),
        (0.250, Wave(travel: 0.586, y: -5.0, scale: 0.34, angle: 39)),
        (0.275, Wave(travel: 0.518, y: -5.4, scale: 0.28, angle: 46)),
        (0.300, Wave(travel: 0.379, y: -7.0, scale: 0.21, angle: 58)),
        (0.325, Wave(travel: 0.314, y: -8.5, scale: 0.175, angle: 63)),
        (0.350, Wave(travel: 0.198, y: -11, scale: 0.135, angle: 73)),
        (0.375, Wave(travel: 0.146, y: -13, scale: 0.12, angle: 77)),
        (0.400, Wave(travel: 0.075, y: -16, scale: 0.10, angle: 84)),
        (0.425, Wave(travel: 0.045, y: -17.5, scale: 0.09, angle: 87)),
        (0.450, Wave(travel: 0.012, y: -18, scale: 0.08, angle: 90)),
        (0.550, Wave(travel: 0, y: -18, scale: 0.08, angle: 90)),
        (0.600, Wave(travel: 0, y: -17.5, scale: 0.08, angle: 90)),
        (0.650, Wave(travel: 0, y: -16, scale: 0.08, angle: 90)),
        (0.800, Wave(travel: 0, y: -10.5, scale: 0.08, angle: 90)),
        (0.850, Wave(travel: 0, y: -9.0, scale: 0.08, angle: 90)),
        (0.950, Wave(travel: 0, y: -7.5, scale: 0.08, angle: 90))
    ]

    /// Víko se odklopí doleva, počká na vlnu a zaklapne.
    static let lid: [(time: Double, value: Double)] = [
        (0.20, 0), (0.25, -4), (0.30, -35), (0.35, -72), (0.40, -91), (0.45, -99), (0.50, -101),
        (0.70, -101), (0.75, -99), (0.80, -90), (0.85, -68), (0.90, -32), (0.95, -10), (1.00, -2), (1.05, 0)
    ]

    /// Koš se pod zaklapnutým víkem zhoupne.
    static let binY: [(time: Double, value: Double)] = [
        (0.75, 0), (0.95, 1.2), (1.05, 1.4), (1.15, 0.6), (1.25, 0)
    ]

    static let binScale: [(time: Double, value: Double)] = [
        (1.22, 1), (1.30, 0.86), (1.35, 0.6), (1.40, 0.36), (1.45, 0.12), (1.49, 0)
    ]

    static func wave(at time: Double) -> Wave {
        Wave(
            travel: value(wave.map { ($0.time, $0.value.travel) }, at: time),
            y: value(wave.map { ($0.time, $0.value.y) }, at: time),
            scale: value(wave.map { ($0.time, $0.value.scale) }, at: time),
            angle: value(wave.map { ($0.time, $0.value.angle) }, at: time)
        )
    }

    /// Lineárně mezi sousedními klíči, mimo rozsah drží krajní hodnotu.
    static func value(_ keys: [(time: Double, value: Double)], at time: Double) -> Double {
        guard let first = keys.first, let last = keys.last else { return 0 }
        if time <= first.time { return first.value }
        if time >= last.time { return last.value }
        let next = keys.firstIndex { $0.time > time } ?? keys.count - 1
        let (from, to) = (keys[next - 1], keys[next])
        return from.value + (to.value - from.value) * (time - from.time) / (to.time - from.time)
    }
}

private struct DeletingWave: View {
    let samples: [CGFloat]
    let duration: TimeInterval
    let size: CGSize
    let showsBinEntrance: Bool

    @State private var start = Date()

    var body: some View {
        TimelineView(.animation) { timeline in
            content(at: timeline.date.timeIntervalSince(start))
        }
        .accessibilityHidden(true)
    }

    private func content(at time: Double) -> some View {
        let wave = DeleteTimeline.wave(at: time)
        let home = StaticWave.centerX(in: size.width)
        let glow = 1 - 0.25 * min(1, max(0, time - 0.1) / 0.25)
        let entrance = showsBinEntrance ? min(1, max(0.01, time / 0.14)) : 1

        return ZStack {
            StaticWave(samples: samples)
                .frame(width: StaticWave.width(in: size.width), height: size.height)
                .scaleEffect(wave.scale)
                .rotationEffect(.degrees(wave.angle))
                .position(
                    x: StaticWave.binX + (home - StaticWave.binX) * wave.travel,
                    y: size.height / 2 + wave.y
                )
                .opacity(min(1, max(0, (0.97 - time) / 0.06)))

            if !showsBinEntrance {
                Image(systemName: "play.fill")
                    .font(.system(size: 19))
                    .scaleEffect(max(0.001, 1 - time / 0.17))
                    .opacity(time < 0.17 ? 1 : 0)
                    .position(x: 60, y: size.height / 2)

                Text(voiceTime(duration))
                    .font(.system(size: 15))
                    .monospacedDigit()
                    .fixedSize()
                    .foregroundStyle(Color.primary.opacity(0.75 * max(0, 1 - time / 0.2)))
                    .position(x: size.width - 78, y: size.height / 2)
            }

            Bin(lidAngle: DeleteTimeline.value(DeleteTimeline.lid, at: time))
                .foregroundStyle(Color.primary.opacity(glow))
                .offset(y: DeleteTimeline.value(DeleteTimeline.binY, at: time))
                .scaleEffect(max(0.001, DeleteTimeline.value(DeleteTimeline.binScale, at: time)) * entrance)
                .position(x: StaticWave.binX, y: size.height / 2)
                .opacity(time < 1.49 ? 1 : 0)
        }
    }
}

// MARK: - Koš

/// Plný koš s víkem na pantu vlevo.
private struct Bin: View {
    let lidAngle: Double

    var body: some View {
        ZStack {
            BinBody(slots: false)
                .fill(style: FillStyle(eoFill: true))
                .frame(width: 12.6, height: 12)
                .offset(y: 3.2)
            BinLid(thickness: 2.8)
                .frame(width: 14.6, height: 5.8)
                .rotationEffect(.degrees(lidAngle), anchor: .bottomLeading)
                .offset(y: -6.4)
        }
        .frame(width: 24, height: 24)
    }
}

/// Koš v klidu, s drážkami.
private struct OutlinedBin: View {
    var body: some View {
        ZStack {
            BinBody(slots: true)
                .fill(style: FillStyle(eoFill: true))
                .frame(width: 12.2, height: 12.2)
                .offset(y: 2.8)
            BinLid(thickness: 1.7)
                .frame(width: 15.6, height: 5.2)
                .offset(y: -6.9)
        }
        .foregroundStyle(Color.primary.opacity(0.75))
        .frame(width: 24, height: 24)
    }
}

private struct BinBody: Shape {
    let slots: Bool

    func path(in rect: CGRect) -> Path {
        let inset = rect.width * 0.11
        let radius: CGFloat = 2.4
        let bottomLeft = CGPoint(x: rect.minX + inset, y: rect.maxY)
        let bottomRight = CGPoint(x: rect.maxX - inset, y: rect.maxY)

        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addArc(tangent1End: bottomRight, tangent2End: bottomLeft, radius: radius)
        path.addArc(tangent1End: bottomLeft, tangent2End: CGPoint(x: rect.minX, y: rect.minY), radius: radius)
        path.closeSubpath()

        if slots {
            for side in [-1.0, 1.0] {
                let slot = CGRect(x: rect.midX + side * 1.95 - 0.75, y: rect.minY + 1.6, width: 1.5, height: rect.height - 4)
                path.addRoundedRect(in: slot, cornerSize: CGSize(width: 0.75, height: 0.75))
            }
        }
        return path
    }
}

private struct BinLid: Shape {
    let thickness: CGFloat

    func path(in rect: CGRect) -> Path {
        let plate = CGRect(x: rect.minX, y: rect.maxY - thickness, width: rect.width, height: thickness)
        var path = Path(roundedRect: plate, cornerRadius: thickness / 2)

        var handle = Path()
        let half: CGFloat = 2.9
        let top = rect.minY + 0.75
        handle.move(to: CGPoint(x: rect.midX - half, y: plate.minY + 0.4))
        handle.addCurve(
            to: CGPoint(x: rect.midX + half, y: plate.minY + 0.4),
            control1: CGPoint(x: rect.midX - half, y: top - 0.9),
            control2: CGPoint(x: rect.midX + half, y: top - 0.9)
        )
        path.addPath(handle.strokedPath(StrokeStyle(lineWidth: 1.5)))
        return path
    }
}

// MARK: - Tlačítko vpravo

/// Mikrofon, který se drží, a bílé kolečko na odeslání. Jedno se zmenší, pak naskočí druhé.
struct VoiceTrailingButton: View {
    let showsSend: Bool
    let isHolding: Bool
    /// Při mazání přetažením zůstává mikrofon, ale nejde stisknout.
    let isMicrophoneEnabled: Bool
    let onPress: () -> Void
    let onDrag: (CGFloat) -> Void
    let onRelease: () -> Void
    let onStartLocked: () -> Void
    let onSend: () -> Void

    @State private var isPressed = false
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            Image(systemName: "microphone.fill")
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(Color.primary.opacity(isHolding ? 0.55 : 0.7))
                .scaleEffect(showsSend ? 0.01 : isHolding ? 1.25 : 1)
                .opacity(showsSend ? 0 : 1)
                .animation(
                    showsSend ? .easeIn(duration: 0.12) : .spring(response: 0.28, dampingFraction: 0.75).delay(isHolding ? 0 : 0.1),
                    value: showsSend
                )
                .animation(.spring(response: 0.28, dampingFraction: 0.75), value: isHolding)
                .frame(width: 48, height: 48)
                .contentShape(Rectangle())
                // Prst drží i po zmizení mikrofonu, proto gesto zůstává připojené.
                .gesture(press, isEnabled: isMicrophoneEnabled || isPressed)
                .allowsHitTesting(!showsSend)
                .accessibilityElement()
                .accessibilityLabel("Nahrát hlasovou zprávu")
                .accessibilityAddTraits(.isButton)
                .accessibilityAction(.default, onStartLocked)
                .accessibilityHidden(showsSend)

            Button(action: onSend) {
                ZStack {
                    // Pevné barvy, systémovou by sklo ztlumilo do šeda.
                    Circle()
                        .fill(colorScheme == .dark ? Color.white : Color.black)
                        .frame(width: 32, height: 32)
                    Image(systemName: "arrow.up")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(colorScheme == .dark ? Color.black : Color.white)
                }
                .frame(width: 48, height: 48)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .scaleEffect(showsSend ? 1 : 0.01)
            .opacity(showsSend ? 1 : 0)
            .animation(
                showsSend ? .spring(response: 0.28, dampingFraction: 0.75).delay(0.1) : .easeIn(duration: 0.12),
                value: showsSend
            )
            .allowsHitTesting(showsSend)
            .accessibilityHidden(!showsSend)
            .accessibilityLabel("Odeslat")
        }
        .frame(width: 48, height: 48)
    }

    private var press: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                if !isPressed {
                    isPressed = true
                    onPress()
                }
                onDrag(min(0, value.translation.width))
            }
            .onEnded { _ in
                isPressed = false
                onRelease()
            }
    }
}

// MARK: - Zámek a stop

/// Po puštění mikrofonu vyskočí otevřený zámek, zaklapne a promění se ve stop.
struct VoiceLockBubble: View {
    let isShown: Bool
    let onStop: () -> Void

    private enum Symbol { case unlocked, locked, stop }

    @State private var symbol = Symbol.unlocked
    @State private var symbolScale: CGFloat = 1
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: onStop) {
            ZStack {
                if symbol == .stop {
                    RoundedRectangle(cornerRadius: 1.2)
                        .frame(width: 13.5, height: 13.5)
                } else {
                    Image(systemName: symbol == .locked ? "lock.fill" : "lock.open.fill")
                        .font(.system(size: 18, weight: .medium))
                        .contentTransition(.symbolEffect(.replace))
                }
            }
            .foregroundStyle(Color.primary.opacity(0.75))
            .scaleEffect(symbolScale)
            .frame(width: 48, height: 48)
            .glassEffect(.regular.interactive(), in: Circle())
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .scaleEffect(isShown ? 1 : 0.01)
        .offset(y: isShown ? 0 : -8)
        .opacity(isShown ? 1 : 0)
        .animation(
            isShown && !reduceMotion ? .spring(response: 0.38, dampingFraction: 0.52) : .easeOut(duration: 0.2),
            value: isShown
        )
        .allowsHitTesting(isShown)
        .accessibilityHidden(!isShown)
        .accessibilityLabel("Zastavit nahrávání")
        .task(id: isShown) { await play() }
    }

    private func play() async {
        // Při odchodu zůstává stop, zámek se připraví až na další nahrávku.
        guard isShown else { return }
        symbol = .unlocked
        symbolScale = 1
        do {
            try await Task.sleep(for: .milliseconds(450))
            withAnimation(.easeInOut(duration: 0.15)) { symbol = .locked }
            try await Task.sleep(for: .milliseconds(220))
            withAnimation(.easeIn(duration: 0.1)) { symbolScale = 0.01 }
            try await Task.sleep(for: .milliseconds(110))
            symbol = .stop
            withAnimation(.spring(response: 0.25, dampingFraction: 0.7)) { symbolScale = 1 }
        } catch {
            // Zastaveno dřív, než zámek doběhl.
        }
    }
}
