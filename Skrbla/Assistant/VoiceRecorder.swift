//
//  VoiceRecorder.swift
//  Skrbla
//
//  Nahrávání hlasovky do chatu: zvuk, hlasitost pro vlnu, přepis a přehrání.
//

import Accelerate
import AVFoundation
import Speech

@MainActor
final class VoiceRecorder: ObservableObject {
    enum Phase: Equatable {
        case idle
        /// Prst drží mikrofon.
        case holding
        /// Prst je pryč, nahrává se dál.
        case locked
        /// Nahráno, jde přehrát, smazat nebo odeslat.
        case preview
        /// Vlna padá do koše.
        case deleting
    }

    /// Kolik sloupečků vlny přibude za sekundu.
    nonisolated static let sampleRate: Double = 14

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var samples: [CGFloat] = []
    @Published private(set) var duration: TimeInterval = 0
    @Published private(set) var isPlaying = false
    /// Smazání přetažením, koš se musí nejdřív ukázat.
    @Published private(set) var isDeletedByDrag = false
    private(set) var startedAt = Date()

    var onError: (String) -> Void = { _ in }

    var isRecording: Bool { phase == .holding || phase == .locked }

    /// Okamžitá hlasitost mikrofonu pro záři kolem pole, surové RMS. Mimo nahrávání nula.
    var inputLevel: Double { isRecording ? capture?.level ?? 0 : 0 }

    private var capture: AudioCapture?
    private var player: AVAudioPlayer?
    private var playback: Task<Void, Never>?
    private var deletion: Task<Void, Never>?
    private var interruption: NSObjectProtocol?

    /// Když o přístup teprve žádáme, dialog přeruší držení a nahrávat se začne až příště.
    static var isAuthorized: Bool {
        SFSpeechRecognizer.authorizationStatus() == .authorized
            && AVAudioApplication.shared.recordPermission == .granted
    }

    /// Vrátí chybu, pokud uživatel přístup odmítl.
    static func requestAccess() async -> String? {
        let speech = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0) }
        }
        guard speech == .authorized else { return "Přístup k rozpoznávání řeči byl zamítnut." }
        guard await AVAudioApplication.requestRecordPermission() else {
            return "Přístup k mikrofonu byl zamítnut."
        }
        return nil
    }

    // MARK: - Průběh

    func start() {
        guard phase == .idle else { return }
        samples = []
        duration = 0
        isDeletedByDrag = false
        startedAt = Date()
        phase = .holding

        let capture = AudioCapture()
        self.capture = capture
        capture.start { [weak self, weak capture] event in
            Task { @MainActor in
                guard let self, let capture, self.capture === capture else { return }
                self.handle(event)
            }
        }
        interruption = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.stop() }
        }
    }

    private func handle(_ event: AudioCapture.Event) {
        switch event {
        case .level(let level):
            guard isRecording else { return }
            // Mikrofon se rozbíhá chvíli po stisku, vlna ale běží od začátku.
            let expected = Int(Date().timeIntervalSince(startedAt) * Self.sampleRate)
            while samples.count < expected - 1 { samples.append(0) }
            samples.append(level)
        case .failure(let message):
            discard()
            onError(message)
        }
    }

    func lock() {
        guard phase == .holding else { return }
        phase = .locked
    }

    func stop() {
        guard isRecording else { return }
        endRecording()
        phase = .preview
    }

    private func endRecording() {
        duration = Date().timeIntervalSince(startedAt)
        removeInterruptionObserver()
        capture?.stop()
    }

    /// Animace smazání, po ní se vrátí pole pro zprávu.
    func delete(animated: Bool) {
        guard phase == .preview || isRecording else { return }
        guard animated else { return discard() }

        isDeletedByDrag = isRecording
        if isRecording { endRecording() }
        stopPlayback()
        capture?.discard()
        capture = nil
        phase = .deleting
        deletion = Task {
            try? await Task.sleep(for: .seconds(DeleteTimeline.duration))
            guard !Task.isCancelled else { return }
            phase = .idle
        }
    }

    func discard() {
        deletion?.cancel()
        removeInterruptionObserver()
        stopPlayback()
        capture?.discard()
        capture = nil
        phase = .idle
    }

    /// Ukončí nahrávku a vrátí její přepis. Prázdný, když se nic nerozpoznalo.
    func finish() async -> String {
        guard phase == .preview || isRecording, let capture else { return "" }
        if isRecording { endRecording() }
        stopPlayback()
        self.capture = nil
        phase = .idle
        let text = await capture.finalTranscript()
        capture.discard()
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func removeInterruptionObserver() {
        if let interruption { NotificationCenter.default.removeObserver(interruption) }
        interruption = nil
    }

    // MARK: - Přehrání

    /// 0 až 1.
    var playbackProgress: Double {
        guard let player, player.duration > 0 else { return 0 }
        return player.currentTime / player.duration
    }

    var playbackTime: TimeInterval { player?.currentTime ?? 0 }

    func togglePlayback() {
        guard phase == .preview, let capture else { return }
        if isPlaying {
            player?.pause()
            playback?.cancel()
            isPlaying = false
            return
        }
        if player == nil {
            player = try? AVAudioPlayer(contentsOf: capture.url)
        }
        guard let player else { return }
        try? AVAudioSession.sharedInstance().setCategory(.playback)
        try? AVAudioSession.sharedInstance().setActive(true)
        guard player.play() else { return }
        isPlaying = true
        playback = Task {
            while !Task.isCancelled, player.isPlaying {
                try? await Task.sleep(for: .milliseconds(50))
            }
            guard !Task.isCancelled else { return }
            player.currentTime = 0
            isPlaying = false
        }
    }

    private func stopPlayback() {
        playback?.cancel()
        player?.stop()
        player = nil
        isPlaying = false
    }
}

// MARK: - Zvuk

/// Mikrofon běží na vlastní frontě, zapnutí zvukové relace by jinak zaseklo animaci.
private final class AudioCapture: @unchecked Sendable {
    enum Event {
        case level(CGFloat)
        case failure(String)
    }

    let url = FileManager.default.temporaryDirectory
        .appendingPathComponent("hlasovka-\(UUID().uuidString).caf")

    private let queue = DispatchQueue(label: "com.hajecek.Skrbla.voice")
    private let engine = AVAudioEngine()
    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "cs-CZ"))
    private let request = SFSpeechAudioBufferRecognitionRequest()
    private var task: SFSpeechRecognitionTask?
    private var isStopped = false

    // Přepis chodí z jiného vlákna než dotazy na něj.
    private let lock = NSLock()
    private var transcript = ""
    private var isTranscribed = false
    private var rms: Float = 0

    /// Hlasitost posledního kousku zvuku.
    var level: Double { Double(lock.withLock { rms }) }

    func start(onEvent: @escaping (Event) -> Void) {
        queue.async { [self] in
            // Nahrávka mohla skončit dřív, než se mikrofon rozběhl.
            guard !isStopped else { return }
            do {
                let session = AVAudioSession.sharedInstance()
                try session.setCategory(.playAndRecord, options: [.duckOthers, .defaultToSpeaker, .allowBluetoothHFP])
                try session.setAllowHapticsAndSystemSoundsDuringRecording(true)
                try session.setActive(true)

                let input = engine.inputNode
                let format = input.outputFormat(forBus: 0)
                guard format.sampleRate > 0, format.channelCount > 0 else {
                    onEvent(.failure("Mikrofon není dostupný."))
                    return
                }
                let file = try AVAudioFile(forWriting: url, settings: format.settings)
                var meter = LevelMeter(samplesPerBar: Int(format.sampleRate / VoiceRecorder.sampleRate))
                let request = request
                request.shouldReportPartialResults = true

                input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
                    try? file.write(from: buffer)
                    if let channel = buffer.floatChannelData?[0] {
                        var value: Float = 0
                        vDSP_rmsqv(channel, buffer.stride, &value, vDSP_Length(buffer.frameLength))
                        self.lock.withLock { self.rms = value }
                    }
                    request.append(buffer)
                    meter.process(buffer) { onEvent(.level($0)) }
                }
                engine.prepare()
                try engine.start()
                transcribe()
            } catch {
                onEvent(.failure("Nahrávání se nepodařilo spustit."))
            }
        }
    }

    private func transcribe() {
        guard let recognizer, recognizer.isAvailable else {
            lock.withLock { isTranscribed = true }
            return
        }
        task = recognizer.recognitionTask(with: request) { [weak self] result, error in
            guard let self else { return }
            self.lock.withLock {
                if let result { self.transcript = result.bestTranscription.formattedString }
                if error != nil || result?.isFinal == true { self.isTranscribed = true }
            }
        }
    }

    func stop() {
        queue.async { [self] in stopEngine() }
    }

    private func stopEngine() {
        guard !isStopped else { return }
        isStopped = true
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        lock.withLock { rms = 0 }
        request.endAudio()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    /// Počká na dokončení přepisu, nejdéle tři vteřiny.
    func finalTranscript() async -> String {
        for _ in 0..<60 {
            if lock.withLock({ isTranscribed }) { break }
            try? await Task.sleep(for: .milliseconds(50))
        }
        return lock.withLock { transcript }
    }

    func discard() {
        queue.async { [self] in
            stopEngine()
            task?.cancel()
            try? FileManager.default.removeItem(at: url)
        }
    }
}

/// Z proudu zvuku dělá hlasitosti jednotlivých sloupečků vlny, 0 až 1.
struct LevelMeter {
    let samplesPerBar: Int
    private var sum: Float = 0
    private var count = 0

    init(samplesPerBar: Int) {
        self.samplesPerBar = max(1, samplesPerBar)
    }

    mutating func process(_ buffer: AVAudioPCMBuffer, onLevel: (CGFloat) -> Void) {
        guard let channel = buffer.floatChannelData?[0] else { return }
        for index in 0..<Int(buffer.frameLength) {
            let sample = channel[index * buffer.stride]
            sum += sample * sample
            count += 1
            if count == samplesPerBar {
                onLevel(Self.level(rms: (sum / Float(count)).squareRoot()))
                sum = 0
                count = 0
            }
        }
    }

    /// Ticho pod −46 dB je nula, hlasitá řeč kolem −12 dB jednička.
    static func level(rms: Float) -> CGFloat {
        guard rms > 0 else { return 0 }
        let decibels = 20 * log10(rms)
        return CGFloat(min(1, max(0, (decibels + 46) / 34)))
    }
}

/// Přepočítá vlnu na daný počet sloupečků, z každého úseku bere nejhlasitější místo.
func resampledWave(_ samples: [CGFloat], count: Int) -> [CGFloat] {
    guard count > 0 else { return [] }
    guard !samples.isEmpty else { return Array(repeating: 0, count: count) }
    return (0..<count).map { index in
        let from = index * samples.count / count
        let to = max(from + 1, (index + 1) * samples.count / count)
        return samples[from..<min(to, samples.count)].max() ?? 0
    }
}
