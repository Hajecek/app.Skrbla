//
//  ChatVoice.swift
//  Skrbla
//
//  Hlasové zprávy: nahrávání, přehrávání, bublina s vlnou a lišta při nahrávání.
//

import AVFoundation
import SwiftUI

// MARK: - Nahrávání

/// Nahrávání hlasové zprávy (AAC v M4A, mono). Za nahrávání sbírá hlasitost: `level` pro živou animaci
/// tlačítka, `recent` pro běžící vlnu v liště a celý průběh pro vlnu v odeslané bublině.
@MainActor
@Observable
final class ChatVoiceRecorder {
    static let maxDuration: TimeInterval = 300
    static let minDuration: TimeInterval = 0.5
    /// Kolik sloupců má vlna v bublině.
    static let bars = 48
    /// Kolik posledních vzorků ukazuje lišta při nahrávání.
    static let recentCount = 40

    private(set) var recording = false
    private(set) var elapsed: TimeInterval = 0
    /// Vyhlazená hlasitost 0–1.
    private(set) var level: CGFloat = 0
    private(set) var recent: [CGFloat] = Array(repeating: 0, count: recentCount)
    /// Nahrávka došla na limit (5 min): pohled ji pošle.
    private(set) var reachedLimit = 0

    /// Hlasitost v dB za celé nahrávání (30× za sekundu) pro vlnu v bublině.
    private var samples: [CGFloat] = []
    /// Odhad šumu místnosti v dB: drží se nejtiššího místa a jen pomalu stoupá.
    private var noiseFloor: CGFloat = -50
    private var recorder: AVAudioRecorder?
    private var timer: Timer?
    private var url: URL?
    private var deactivateTask: Task<Void, Never>?

    enum Permission { case granted, undetermined, denied }

    static var permission: Permission {
        switch AVAudioApplication.shared.recordPermission {
        case .granted: .granted
        case .denied: .denied
        default: .undetermined
        }
    }

    static func requestPermission() async -> Bool {
        await AVAudioApplication.requestRecordPermission()
    }

    /// Začne nahrávat (oprávnění musí být povolené). `false`, když se mikrofon nepodařilo spustit.
    func start() -> Bool {
        guard !recording, Self.permission == .granted else { return false }
        // Mikrofon se po předchozí nahrávce nebo přehrávání někdy hned nechytí: jeden pokus navíc.
        return begin() || begin()
    }

    private func begin() -> Bool {
        deactivateTask?.cancel()
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetoothHFP])
            try session.setActive(true)
        } catch {
            return false
        }
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("voice-\(UUID().uuidString).m4a")
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: 22_050,
            AVNumberOfChannelsKey: 1,
            AVEncoderBitRateKey: 32_000,
            AVEncoderAudioQualityKey: AVAudioQuality.medium.rawValue,
        ]
        guard let next = try? AVAudioRecorder(url: file, settings: settings) else { return false }
        next.isMeteringEnabled = true
        guard next.prepareToRecord(), next.record(forDuration: Self.maxDuration) else {
            try? FileManager.default.removeItem(at: file)
            return false
        }
        recorder = next
        url = file
        samples = []
        noiseFloor = -50
        recent = Array(repeating: 0, count: Self.recentCount)
        elapsed = 0
        level = 0
        recording = true
        let timer = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        return true
    }

    private func tick() {
        guard let recorder else { return }
        recorder.updateMeters()
        // Ticho = šum místnosti (+6 dB); řeč nad ním. Šum se počítá průběžně, takže v hlučné
        // místnosti pauzy pořád vypadají jako pauzy.
        let db = CGFloat(recorder.averagePower(forChannel: 0))
        noiseFloor = db < noiseFloor ? db : min(noiseFloor + 0.02, -28)
        let raw = Self.loudness(db, floor: noiseFloor)
        level += (raw - level) * (raw > level ? 0.55 : 0.2)
        samples.append(db)
        recent.removeFirst()
        recent.append(level)
        elapsed = recorder.currentTime
        if !recorder.isRecording || elapsed >= Self.maxDuration - 0.05 {
            elapsed = Self.maxDuration
            reachedLimit += 1
        }
    }

    /// Ukončí nahrávání a vrátí soubor, délku a vlnu; příliš krátkou nahrávku zahodí (`nil`).
    func finish() -> (url: URL, durationMs: Int, waveform: [Int])? {
        guard recording, let recorder, let url else { return nil }
        let duration = min(recorder.currentTime > 0 ? recorder.currentTime : elapsed, Self.maxDuration)
        stopRecorder()
        guard duration >= Self.minDuration else {
            try? FileManager.default.removeItem(at: url)
            return nil
        }
        return (url, Int(duration * 1000), Self.waveform(samples))
    }

    /// Zahodí rozdělanou nahrávku.
    func cancel() {
        guard recording else { return }
        let file = url
        stopRecorder()
        if let file { try? FileManager.default.removeItem(at: file) }
    }

    private func stopRecorder() {
        timer?.invalidate()
        timer = nil
        recorder?.stop()
        recorder = nil
        url = nil
        recording = false
        level = 0
        // Zvuk se vypne až za chvíli (a jen když se mezitím nenahrává znovu): okamžité vypnutí hned
        // po zastavení nahrávání umí zablokovat další start mikrofonu.
        deactivateTask?.cancel()
        deactivateTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            // Mezitím puštěnou hlasovku nesmí umlčet.
            let player = ChatVoicePlayer.shared
            guard !Task.isCancelled, self?.recording == false, player.currentId == nil else { return }
            try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
        }
    }

    /// Hlasitost 0–1 nad šumem: do šumu + 6 dB ticho, pak 30 dB rozsah s mírnou křivkou.
    static func loudness(_ db: CGFloat, floor: CGFloat) -> CGFloat {
        pow(max(0, min(1, (db - floor - 6) / 30)), 1.25)
    }

    /// Vlna do bubliny z hlasitostí v dB, zhuštěná na `bars` sloupců (0–100).
    /// Šum a hlasitá místa se berou z celé nahrávky (10. a 99,5. percentil): pauzy vyjdou jako 0
    /// (v bublině tečky), řeč se roztáhne přes celou výšku, i když se mluvilo potichu, a křivka
    /// nechá vyniknout důrazy (sloupce nejsou všechny stejně vysoké).
    static func waveform(_ db: [CGFloat]) -> [Int] {
        guard !db.isEmpty else { return [] }
        let sorted = db.sorted()
        let floor = sorted[Int(Double(sorted.count - 1) * 0.1)]
        let peak = sorted[Int(Double(sorted.count - 1) * 0.995)]
        let gate = floor + max(4, (peak - floor) * 0.35)
        let span = max(8, peak - gate)
        let count = min(bars, db.count)
        return (0..<count).map { i in
            let from = i * db.count / count
            let to = max(from + 1, (i + 1) * db.count / count)
            let slice = db[from..<to]
            // Špička úseku, trochu srovnaná průměrem, ať jeden lupnutí neudělá plný sloupec.
            let value = 0.5 * (slice.max() ?? floor) + 0.5 * (slice.reduce(0, +) / CGFloat(slice.count))
            let level = pow(max(0, min(1, (value - gate) / span)), 2)
            let out = Int((level * 100).rounded())
            return out < 6 ? 0 : out
        }
    }
}

/// Co přehrát: vlastní nahrávka ještě v telefonu, nebo soubor zprávy ze serveru.
struct ChatVoice {
    var messageID: String
    var file: URL?
    var durationMs: Int
    var waveform: [Int]
}

// MARK: - Přehrávání

/// Přehrávač hlasových zpráv: hraje vždy jen jedna. Pamatuje si rychlost a které příchozí hlasovky už
/// zazněly (tečka „nepřehráno“ v bublině).
@MainActor
@Observable
final class ChatVoicePlayer: NSObject, AVAudioPlayerDelegate {
    static let shared = ChatVoicePlayer()

    private(set) var currentId: String?
    private(set) var playing = false
    /// Průběh přehrávané zprávy 0–1.
    private(set) var progress: Double = 0
    private(set) var loadingId: String?
    private(set) var failedId: String?
    private(set) var rate: Float = UserDefaults.standard.object(forKey: "Skrbla.voiceRate") as? Float ?? 1
    private(set) var played: [String] = UserDefaults.standard.stringArray(forKey: "Skrbla.voicePlayed") ?? []
    /// Jak nahlas to teď hraje (0–1), vyhlazené; vlna podle toho poskakuje u hlavy.
    private(set) var level: CGFloat = 0

    private var player: AVAudioPlayer?
    private var timer: Timer?

    func progress(for id: String) -> Double { currentId == id ? progress : 0 }
    func isPlaying(_ id: String) -> Bool { currentId == id && playing }

    /// Přehrát / pozastavit. Jiná zpráva se zastaví.
    func toggle(id: String, voice: ChatVoice) {
        if currentId == id, let player {
            if playing { pause() } else { resume(player) }
            return
        }
        start(id: id, voice: voice, at: 0)
    }

    /// Posun na `fraction` (0–1). U jiné než přehrávané zprávy ji rovnou pustí odtamtud.
    func seek(id: String, voice: ChatVoice, fraction: Double) {
        let fraction = max(0, min(1, fraction))
        if currentId == id, let player {
            player.currentTime = player.duration * fraction
            progress = fraction
            return
        }
        start(id: id, voice: voice, at: fraction)
    }

    /// 1× → 1,5× → 2× → 1×.
    func cycleRate() {
        rate = rate < 1.25 ? 1.5 : (rate < 1.75 ? 2 : 1)
        UserDefaults.standard.set(rate, forKey: "Skrbla.voiceRate")
        player?.rate = rate
    }

    func stop() {
        player?.stop()
        player = nil
        stopTimer()
        playing = false
        level = 0
        progress = 0
        currentId = nil
        loadingId = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
    }

    private func start(id: String, voice: ChatVoice, at fraction: Double) {
        stop()
        currentId = id
        progress = fraction
        failedId = nil
        loadingId = id
        Task {
            let file: URL?
            if let local = voice.file { file = local } else { file = try? await ChatMediaCache.file(voice.messageID, .voice) }
            // Mezitím se mohlo pustit něco jiného.
            guard currentId == id else { return }
            loadingId = nil
            guard let file, let next = try? AVAudioPlayer(contentsOf: file) else {
                failedId = id
                currentId = nil
                progress = 0
                return
            }
            do {
                try AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
                try AVAudioSession.sharedInstance().setActive(true)
            } catch {}
            next.delegate = self
            next.enableRate = true
            next.isMeteringEnabled = true
            next.rate = rate
            next.prepareToPlay()
            next.currentTime = next.duration * fraction
            player = next
            markPlayed(id)
            resume(next)
        }
    }

    private func resume(_ player: AVAudioPlayer) {
        guard player.play() else { return }
        playing = true
        let timer = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, let player = self.player, player.duration > 0 else { return }
                self.progress = player.currentTime / player.duration
                player.updateMeters()
                let target = ChatVoiceRecorder.loudness(CGFloat(player.averagePower(forChannel: 0)), floor: -48)
                self.level += (target - self.level) * (target > self.level ? 0.6 : 0.25)
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func pause() {
        player?.pause()
        playing = false
        level = 0
        stopTimer()
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    private func markPlayed(_ id: String) {
        guard !played.contains(id) else { return }
        // Jen posledních pár set, ať seznam neroste donekonečna.
        played = (played + [id]).suffix(500)
        UserDefaults.standard.set(played, forKey: "Skrbla.voicePlayed")
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            guard self.player === player else { return }
            self.stop()
        }
    }
}

// MARK: - Bublina

/// Hlasová zpráva v chatu: přehrát/pozastavit, vlna, po které jde prstem posouvat, čas a rychlost.
/// Příchozí nepřehraná hlasovka má u času tečku.
struct ChatVoiceBubble: View {
    let id: String
    let voice: ChatVoice
    let mine: Bool
    /// Průběh nahrávání (jen odesílaná zpráva).
    var uploading: Double?

    @State private var scrub: Double?
    @Environment(\.colorScheme) private var colorScheme
    private var player: ChatVoicePlayer { .shared }

    private static let waveWidth: CGFloat = 150

    var body: some View {
        let current = player.currentId == id
        let progress = scrub ?? player.progress(for: id)
        HStack(spacing: 10) {
            playButton
            VStack(alignment: .leading, spacing: 5) {
                ChatVoiceWaveform(bars: voice.waveform, progress: progress, mine: mine, active: current && player.playing,
                                    level: current ? player.level : 0, scrubbing: scrub != nil)
                    .frame(width: Self.waveWidth, height: 28)
                    .contentShape(Rectangle())
                    // Posouvat prstem jde jen u puštěné (nebo pozastavené) hlasovky; jinak tah
                    // patří zprávě (stav, odpověď) a klepnutí pustí nahrávku od toho místa.
                    .gesture(scrubGesture, isEnabled: current)
                    .simultaneousGesture(SpatialTapGesture().onEnded { tap in
                        guard !current else { return }
                        player.seek(id: id, voice: voice, fraction: tap.location.x / Self.waveWidth)
                    }, isEnabled: !current)
                    .sensoryFeedback(.selection, trigger: scrub.map { Int($0 * 24) })
                HStack(spacing: 6) {
                    Text(ChatDate.duration(current || scrub != nil ? Int(progress * Double(voice.durationMs)) : voice.durationMs))
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(mine ? AnyShapeStyle(SkrblaTheme.ink.opacity(0.65)) : AnyShapeStyle(.secondary))
                        .contentTransition(.numericText())
                    if !mine, !player.played.contains(id) {
                        Circle()
                            .fill(SkrblaTheme.primaryDeep)
                            .frame(width: 6, height: 6)
                            .transition(.scale.combined(with: .opacity))
                            .accessibilityHidden(true)
                    }
                    if player.failedId == id {
                        Image(systemName: "exclamationmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(mine ? SkrblaTheme.ink.opacity(0.6) : SkrblaTheme.danger)
                    }
                    Spacer(minLength: 0)
                    if current {
                        rateButton
                            .transition(.scale(scale: 0.6).combined(with: .opacity))
                    }
                }
                // Pevná výška: přepínač rychlosti bublinu při přehrávání nezvětší.
                .frame(width: Self.waveWidth, height: 18)
            }
        }
        .padding(.leading, 8)
        .padding(.trailing, 14)
        .padding(.vertical, 8)
        .background(mine ? SkrblaTheme.lime : SkrblaTheme.surface(colorScheme),
                    in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .animation(.snappy, value: current)
        .animation(.snappy, value: player.played.contains(id))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Hlasová zpráva, \(Self.spoken(voice.durationMs))")
        .accessibilityValue(current ? "Přehráno \(Int(progress * 100)) %" : "")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { player.toggle(id: id, voice: voice) }
        .accessibilityAction(named: "Změnit rychlost") { player.cycleRate() }
        .accessibilityAdjustableAction { direction in
            let step = 5000 / Double(max(voice.durationMs, 1))
            let now = player.progress(for: id)
            player.seek(id: id, voice: voice, fraction: direction == .increment ? now + step : now - step)
        }
    }

    private var playButton: some View {
        let playing = player.isPlaying(id)
        return Button {
            player.toggle(id: id, voice: voice)
        } label: {
            ZStack {
                Circle().fill(mine ? SkrblaTheme.ink : SkrblaTheme.lime)
                if player.loadingId == id {
                    ProgressView()
                        .tint(mine ? SkrblaTheme.lime : SkrblaTheme.ink)
                } else {
                    Image(systemName: playing ? "pause.fill" : "play.fill")
                        .font(.system(size: 16, weight: .black))
                        .foregroundStyle(mine ? SkrblaTheme.lime : SkrblaTheme.ink)
                        .offset(x: playing ? 0 : 1.5)
                        .contentTransition(.symbolEffect(.replace))
                }
                if let uploading {
                    Circle()
                        .trim(from: 0, to: max(0.03, uploading))
                        .stroke(SkrblaTheme.ink.opacity(0.5), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .padding(-4)
                        .animation(.linear(duration: 0.2), value: uploading)
                }
            }
            .frame(width: 40, height: 40)
            .contentShape(Circle())
        }
        .buttonStyle(SkrblaPressStyle())
        .sensoryFeedback(.impact(weight: .light), trigger: playing)
    }

    private var rateButton: some View {
        Button {
            player.cycleRate()
        } label: {
            Text(Self.rateText(player.rate))
                .font(.system(size: 11, weight: .heavy).monospacedDigit())
                .foregroundStyle(mine ? SkrblaTheme.ink : .primary)
                .padding(.horizontal, 7)
                .frame(height: 18)
                .background(mine ? SkrblaTheme.ink.opacity(0.12) : .primary.opacity(0.12), in: Capsule())
                .contentTransition(.numericText())
                .animation(.snappy, value: player.rate)
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: player.rate)
    }

    /// Klepnutí nebo tah po vlně posune přehrávání; puštěním se přehraje odtamtud.
    private var scrubGesture: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                scrub = max(0, min(1, value.location.x / Self.waveWidth))
            }
            .onEnded { value in
                let fraction = max(0, min(1, value.location.x / Self.waveWidth))
                scrub = nil
                player.seek(id: id, voice: voice, fraction: fraction)
            }
    }

    static func spoken(_ ms: Int) -> String {
        let seconds = max(1, ms / 1000)
        return seconds < 60 ? "\(seconds) s" : "\(seconds / 60) min \(seconds % 60) s"
    }

    static func rateText(_ rate: Float) -> String {
        rate >= 1.75 ? "2×" : (rate >= 1.25 ? "1,5×" : "1×")
    }
}

/// Vlna hlasové zprávy: přehraná část plnou barvou, zbytek ztlumeně. Sloupec u přehrávací hlavy
/// za přehrávání lehce poskakuje.
struct ChatVoiceWaveform: View {
    let bars: [Int]
    let progress: Double
    let mine: Bool
    var active = false
    /// Jak nahlas to právě hraje (0–1): sloupce u hlavy poskakují jen tam, kde se mluví.
    var level: CGFloat = 0
    /// Prst posouvá po vlně: sloupce kolem prstu se zvětší jako pod lupou.
    var scrubbing = false

    @State private var appear: CGFloat = 0

    var body: some View {
        ChatVoiceWaveCanvas(bars: bars, progress: progress, mine: mine, active: active, level: level,
                              appear: appear, lens: scrubbing ? 1 : 0)
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: scrubbing)
            .onAppear {
                // Sloupce vyrostou zleva doprava.
                withAnimation(.spring(response: 0.8, dampingFraction: 0.85).delay(0.05)) { appear = 1 }
            }
            .accessibilityHidden(true)
    }
}

/// Kreslení vlny. Řeč = sloupce, ticho (0) = tečky; přehraná část plnou barvou, sloupec pod hlavou
/// se plní plynule.
private struct ChatVoiceWaveCanvas: View, Animatable {
    var bars: [Int]
    var progress: Double
    var mine: Bool
    var active: Bool
    var level: CGFloat
    var appear: CGFloat
    var lens: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(appear, lens) }
        set { appear = newValue.first; lens = newValue.second }
    }

    static let barWidth: CGFloat = 2.5
    static let gap: CGFloat = 1.8

    var body: some View {
        Canvas { canvas, size in
            let values = Self.fit(bars.isEmpty ? Array(repeating: 0, count: 40) : bars, width: size.width)
            let count = values.count
            guard count > 0 else { return }
            let width = Self.barWidth
            let gap = (size.width - width * CGFloat(count)) / CGFloat(max(1, count - 1))
            let head = progress * Double(count)
            let filled = mine ? SkrblaTheme.ink : Color.primary
            let empty = filled.opacity(0.25)
            for (i, value) in values.enumerated() {
                let x = CGFloat(i) * (width + gap)
                let distance = abs(Double(i) + 0.5 - head)
                // Náběh zleva doprava po objevení bubliny.
                let start = CGFloat(i) / CGFloat(count) * 0.55
                let grow = max(0, min(1, (appear - start) / 0.45))
                var height = CGFloat(value) / 100 * size.height
                if active, distance < 3 {
                    // Poskakuje podle toho, co právě hraje: v pauze nahrávky stojí.
                    height *= 1 + 0.6 * level * CGFloat(1 - distance / 3)
                }
                if lens > 0, distance < 4 {
                    height *= 1 + 0.4 * lens * CGFloat(1 - distance / 4)
                }
                height = min(size.height, height) * grow
                let silent = value == 0 || height < width + 1
                let rect: CGRect
                if silent {
                    let dot = width * max(0.4, grow)
                    rect = CGRect(x: x + (width - dot) / 2, y: (size.height - dot) / 2, width: dot, height: dot)
                } else {
                    rect = CGRect(x: x, y: (size.height - height) / 2, width: width, height: height)
                }
                let path = Path(roundedRect: rect, cornerRadius: min(rect.width, rect.height) / 2)
                let played = max(0, min(1, head - Double(i)))
                if played >= 1 {
                    canvas.fill(path, with: .color(filled))
                } else {
                    canvas.fill(path, with: .color(empty))
                    if played > 0 {
                        // Sloupec pod hlavou se plní plynule zleva.
                        canvas.drawLayer { layer in
                            layer.clip(to: Path(CGRect(x: rect.minX, y: 0, width: rect.width * played, height: size.height)))
                            layer.fill(path, with: .color(filled))
                        }
                    }
                }
            }
        }
    }

    /// Kolik sloupců se vejde do šířky; delší vlna se zhustí (maximum z úseku).
    static func fit(_ values: [Int], width: CGFloat) -> [Int] {
        let fits = max(1, Int((width + gap) / (barWidth + gap)))
        guard values.count > fits else { return values }
        return (0..<fits).map { i in
            let from = i * values.count / fits
            let to = max(from + 1, (i + 1) * values.count / fits)
            return values[from..<to].max() ?? 0
        }
    }
}

// MARK: - Lišta při nahrávání

/// Místo pole zprávy při nahrávání: blikající tečka a čas, a buď „‹ Posuň pro zrušení“ (jede s prstem),
/// nebo po zamčení koš a živá vlna.
struct ChatRecordingBar: View {
    let recorder: ChatVoiceRecorder
    /// Posun prstu doleva (záporný).
    var dragX: CGFloat
    var locked: Bool
    var onCancel: () -> Void

    @State private var blink = false

    var body: some View {
        HStack(spacing: 10) {
            if locked {
                Button(action: onCancel) {
                    Image(systemName: "trash.fill")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(SkrblaTheme.danger)
                        .frame(width: 36, height: 36)
                        .contentShape(Circle())
                }
                .buttonStyle(SkrblaPressStyle())
                .accessibilityLabel("Zahodit nahrávku")
                .transition(.scale.combined(with: .opacity))
            }
            Circle()
                .fill(.red)
                .frame(width: 9, height: 9)
                .opacity(blink ? 0.25 : 1)
                .animation(.easeInOut(duration: 0.6).repeatForever(), value: blink)
                .onAppear { blink = true }
                .accessibilityHidden(true)
            Text(time)
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .fixedSize()
            if locked {
                live
                    .transition(.opacity)
            } else {
                Spacer(minLength: 4)
                HStack(spacing: 4) {
                    Image(systemName: "chevron.left")
                        .font(.caption.weight(.bold))
                    Text("Posuň pro zrušení")
                        .font(.subheadline.weight(.medium))
                        .lineLimit(1)
                }
                .foregroundStyle(.secondary)
                .offset(x: dragX * 0.6)
                .opacity(Double(1 + dragX / 110))
                .phaseAnimator([0, 1]) { view, phase in
                    // Šipka jemně „táhne“ doleva, ať je jasné, co dělat.
                    view.offset(x: dragX == 0 ? CGFloat(phase) * -5 : 0)
                } animation: { _ in .easeInOut(duration: 0.8) }
                Spacer(minLength: 4)
            }
        }
        .padding(.leading, locked ? 4 : 16)
        .padding(.trailing, 12)
        .frame(minHeight: 48)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .animation(.snappy, value: locked)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Nahrávání, \(time)")
    }

    /// Běžící vlna posledních vzorků (nejnovější vpravo).
    private var live: some View {
        Canvas { canvas, size in
            let values = recorder.recent
            let gap: CGFloat = 2
            let width: CGFloat = 2.5
            let count = min(values.count, Int((size.width + gap) / (width + gap)))
            for (i, value) in values.suffix(count).enumerated() {
                let x = size.width - CGFloat(count - i) * (width + gap) + gap
                // Ticho = tečka, řeč = sloupec (stejně jako v odeslané bublině).
                let height = value < 0.06 ? width : max(width + 1, value * size.height)
                let rect = CGRect(x: x, y: (size.height - height) / 2, width: width, height: height)
                canvas.fill(Path(roundedRect: rect, cornerRadius: width / 2),
                            with: .color(.primary.opacity(value < 0.06 ? 0.4 : 1)))
            }
        }
        .frame(height: 26)
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
    }

    private var time: String { ChatDate.duration(Int(recorder.elapsed * 1000)) }
}

/// Velký mikrofon nad tlačítkem při nahrávání: dýchá s hlasitostí, jede za prstem; nad ním zámek,
/// ke kterému se dá prstem dojet (nahrává se dál bez držení).
struct ChatRecordingMic: View {
    let level: CGFloat
    var drag: CGSize
    var locked: Bool

    var body: some View {
        ZStack {
            if !locked {
                lockHint
                    .offset(y: -96 + max(-40, drag.height) * 0.5)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
            Circle()
                .fill(SkrblaTheme.lime.opacity(0.22))
                .frame(width: 96, height: 96)
                .scaleEffect(1 + level * 0.7)
                .animation(.spring(response: 0.18, dampingFraction: 0.6), value: level)
            Circle()
                .fill(SkrblaTheme.lime)
                .frame(width: 80, height: 80)
                .scaleEffect(1 + level * 0.12)
                .shadow(color: SkrblaTheme.lime.opacity(0.5), radius: 16)
                .overlay {
                    Image(systemName: "mic.fill")
                        .font(.system(size: 28, weight: .bold))
                        .foregroundStyle(SkrblaTheme.ink)
                }
                .animation(.spring(response: 0.18, dampingFraction: 0.6), value: level)
        }
        .offset(x: drag.width, y: drag.height)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Zámek s šipkou nahoru; čím blíž prst, tím víc se zavírá.
    private var lockHint: some View {
        let closing = min(1, max(0, -drag.height / 80))
        return VStack(spacing: 6) {
            Image(systemName: closing > 0.7 ? "lock.fill" : "lock.open.fill")
                .font(.system(size: 15, weight: .bold))
                .contentTransition(.symbolEffect(.replace))
            Image(systemName: "chevron.up")
                .font(.system(size: 11, weight: .black))
                .opacity(1 - closing)
                .phaseAnimator([0, 1]) { view, phase in
                    view.offset(y: CGFloat(phase) * -3)
                } animation: { _ in .easeInOut(duration: 0.7) }
        }
        .frame(width: 40, height: 72)
        .glassEffect(.regular, in: Capsule())
        .scaleEffect(1 + closing * 0.1)
    }
}
