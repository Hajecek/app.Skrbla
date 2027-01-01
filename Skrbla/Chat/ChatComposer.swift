//
//  ChatComposer.swift
//  Skrbla
//
//  Pole na psaní: text, odpověď, fotka nebo video s popiskem a hlasová zpráva.
//

import PhotosUI
import SwiftUI

struct ChatComposer: View {
    let model: ChatModel

    @State private var text = ""
    @State private var draft: ChatOutgoing?
    @State private var picked: PhotosPickerItem?
    @State private var isPicking = false
    @State private var preparing: Task<Void, Never>?
    @State private var problem: ChatMediaProblem?
    @State private var sentCount = 0

    @State private var recorder = ChatVoiceRecorder()
    @State private var drag = CGSize.zero
    @State private var isPressed = false
    @State private var isLocked = false
    @State private var isHintShown = false
    @State private var hintCount = 0
    @State private var isMicDenied = false
    /// Před první přílohou: k čemu se po souhlasu vrátit.
    @State private var asking: Asking?
    @State private var agreed: Asking?

    @FocusState private var isFocused: Bool
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL

    private enum Asking: String, Identifiable {
        case picker, voice, draft
        var id: String { rawValue }
    }

    private var isEmpty: Bool { text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var showsMic: Bool { recorder.recording || (model.canSendMedia && isEmpty && draft == nil && preparing == nil) }

    var body: some View {
        VStack(spacing: 8) {
            if let reply = model.replyingTo { replyBar(reply) }
            if let problem {
                bar(icon: "exclamationmark.triangle.fill", tint: SkrblaTheme.danger, title: problem.title, detail: problem.detail, closeLabel: "Zavřít") {
                    self.problem = nil
                }
            }
            if let preparing {
                bar(icon: nil, title: "Připravuju k odeslání…", detail: "Delší video se převádí i minutu.", closeLabel: "Zrušit") {
                    preparing.cancel()
                    self.preparing = nil
                }
            } else if let draft {
                draftBar(draft)
            }
            HStack(alignment: .bottom, spacing: 8) {
                if recorder.recording {
                    ChatRecordingBar(recorder: recorder, dragX: drag.width, locked: isLocked, onCancel: cancelVoice)
                } else {
                    if model.canSendMedia { attachButton }
                    field
                }
                if showsMic { micButton }
            }
        }
        .animation(.snappy(duration: 0.22), value: recorder.recording)
        .animation(.snappy(duration: 0.22), value: showsMic)
        .animation(.snappy(duration: 0.22), value: model.replyingTo)
        .animation(.snappy(duration: 0.22), value: problem)
        .animation(.snappy(duration: 0.22), value: draft == nil)
        .animation(.snappy(duration: 0.22), value: preparing == nil)
        .photosPicker(isPresented: $isPicking, selection: $picked, matching: .any(of: [.images, .videos]), preferredItemEncoding: .compatible)
        .onChange(of: picked) { _, item in
            guard let item else { return }
            picked = nil
            prepare(item)
        }
        .onChange(of: model.replyingTo) { _, reply in
            if reply != nil { isFocused = true }
        }
        .onChange(of: model.rewrite) { _, rewrite in
            guard let rewrite else { return }
            model.rewrite = nil
            // Co mezitím vzniklo v poli, to zůstane za vráceným textem.
            text = isEmpty ? rewrite.text : rewrite.text + "\n" + text
            if let outgoing = rewrite.outgoing {
                draft?.deleteFile()
                draft = outgoing
            }
            isFocused = true
        }
        .onChange(of: recorder.reachedLimit) { finishVoice() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { cancelVoice() }
        }
        .onDisappear {
            model.typingChanged("")
            cancelVoice()
            ChatVoicePlayer.shared.stop()
        }
        .sensoryFeedback(.impact(weight: .light), trigger: sentCount)
        .sensoryFeedback(.impact(weight: .medium), trigger: recorder.recording) { _, isRecording in isRecording }
        .sensoryFeedback(.success, trigger: isLocked) { _, isLocked in isLocked }
        .sheet(item: $asking, onDismiss: {
            switch agreed {
            case .picker: isPicking = true
            case .voice: hintCount += 1
            case .draft: sendDraft()
            case nil: break
            }
            agreed = nil
        }) { asked in
            SaiInfoSheet { agreed = asked }.hiddenWhenLocked()
        }
        .alert("Mikrofon není povolený", isPresented: $isMicDenied) {
            Button("Otevřít Nastavení") {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            }
            Button("Zrušit", role: .cancel) {}
        } message: {
            Text("Hlasovou zprávu nahraješ, až Skrble povolíš mikrofon.")
        }
    }

    // MARK: - Text

    private var field: some View {
        let canSend = model.isLoaded && preparing == nil && (!isEmpty || draft != nil)
        return HStack(alignment: .bottom, spacing: 4) {
            TextField("Zpráva", text: $text, prompt: Text(draft == nil ? "Napiš zprávu…" : "Přidej popisek…"), axis: .vertical)
                .lineLimit(1...5)
                .focused($isFocused)
                .padding(.leading, 16)
                .padding(.trailing, showsMic ? 16 : 0)
                .padding(.vertical, 13)
                .onChange(of: text) { _, new in
                    model.typingChanged(new)
                    // Server počítá znaky Unicode, emoji jich může mít víc.
                    if new.unicodeScalars.count > ChatModel.maxLength {
                        text = String(String.UnicodeScalarView(new.unicodeScalars.prefix(ChatModel.maxLength)))
                    }
                }
            if !showsMic {
                Button {
                    // Souhlas šel mezitím odvolat, třeba u rozepsané fotky.
                    if draft != nil, !SaiConsent.isGiven { asking = .draft } else { sendDraft() }
                } label: {
                    sendIcon
                        .opacity(canSend ? 1 : 0.35)
                        .frame(width: 48, height: 48)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!canSend)
                .accessibilityLabel("Odeslat")
            }
        }
        .glassEffect(.regular.interactive(), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private var sendIcon: some View {
        Image(systemName: "arrow.up")
            .font(.system(size: 17, weight: .bold))
            .foregroundStyle(SkrblaTheme.ink)
            .frame(width: 36, height: 36)
            .background(SkrblaTheme.lime, in: Circle())
    }

    private func sendDraft() {
        send(text, draft)
        text = ""
        draft = nil
    }

    private func send(_ body: String, _ outgoing: ChatOutgoing? = nil) {
        sentCount += 1
        Task { await model.send(body, outgoing) }
    }

    // MARK: - Lišty nad polem

    private func replyBar(_ message: ChatMessage) -> some View {
        bar(
            icon: "arrowshape.turn.up.left.fill", title: "Odpověď · \(message.isMine ? "Ty" : model.other.name)",
            detail: message.summary, closeLabel: "Zrušit odpověď"
        ) { model.replyingTo = nil }
    }

    private func draftBar(_ draft: ChatOutgoing) -> some View {
        HStack(spacing: 10) {
            if let data = draft.preview, let image = UIImage(data: data) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 44, height: 44)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            Text([draft.kind.title, draft.attachment.durationMs.map(ChatDate.duration)].compactMap { $0 }.joined(separator: " · "))
                .font(.subheadline.weight(.semibold))
            Spacer(minLength: 0)
            closeButton("Odebrat přílohu") {
                draft.deleteFile()
                self.draft = nil
            }
        }
        .padding(.leading, 8)
        .padding(.vertical, 6)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    /// Bez ikony se točí kolečko.
    private func bar(
        icon: String?, tint: Color = .primary, title: String, detail: String, closeLabel: String, onClose: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 10) {
            Group {
                if let icon { Image(systemName: icon).foregroundStyle(tint) } else { ProgressView() }
            }
            .font(.footnote.weight(.bold))
            .frame(width: 20)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.caption.weight(.bold))
                Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
            .padding(.vertical, 8)
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
            closeButton(closeLabel, action: onClose)
        }
        .padding(.leading, 14)
        .frame(minHeight: 48)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func closeButton(_ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.footnote.weight(.bold))
                .foregroundStyle(.secondary)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    // MARK: - Fotka a video

    private var attachButton: some View {
        Button {
            problem = nil
            if SaiConsent.isGiven { isPicking = true } else { asking = .picker }
        } label: {
            Image(systemName: "plus")
                .font(.system(size: 18, weight: .semibold))
                .frame(width: 48, height: 48)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .circle)
        .disabled(preparing != nil)
        .accessibilityLabel("Poslat fotku nebo video")
    }

    private func prepare(_ item: PhotosPickerItem) {
        draft?.deleteFile()
        draft = nil
        preparing = Task {
            do {
                let outgoing = try await ChatMediaPrep.load(item)
                guard !Task.isCancelled else { return outgoing.deleteFile() }
                draft = outgoing
            } catch {
                guard !Task.isCancelled else { return }
                problem = error as? ChatMediaProblem ?? .unreadable
            }
            preparing = nil
        }
    }

    // MARK: - Hlasovka

    /// Podržet = nahrávat, pustit = odeslat, doleva = zahodit, nahoru = zamknout.
    @ViewBuilder
    private var micButton: some View {
        if isLocked {
            Button(action: finishVoice) { sendIcon.frame(width: 48, height: 48) }
                .buttonStyle(SkrblaPressStyle())
                .accessibilityLabel("Odeslat hlasovou zprávu")
        } else {
            Image(systemName: "mic.fill")
                .font(.system(size: 18, weight: .semibold))
                .opacity(recorder.recording ? 0 : 1)
                .frame(width: 48, height: 48)
                .glassEffect(.regular, in: .circle)
                .contentShape(Circle())
                .overlay {
                    if recorder.recording {
                        ChatRecordingMic(level: recorder.level, drag: drag, locked: false)
                            .transition(.scale(scale: 0.4).combined(with: .opacity))
                    }
                }
                .overlay(alignment: .bottomTrailing) {
                    if isHintShown {
                        Text("Podrž a mluv, puštěním odešleš")
                            .font(.footnote.weight(.semibold))
                            .fixedSize()
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .glassEffect(.regular, in: Capsule())
                            .offset(y: -56)
                            .transition(.opacity)
                            .allowsHitTesting(false)
                    }
                }
                .animation(.snappy, value: isHintShown)
                .task(id: hintCount) {
                    guard hintCount > 0 else { return }
                    isHintShown = true
                    try? await Task.sleep(for: .seconds(2))
                    if !Task.isCancelled { isHintShown = false }
                }
                .gesture(micGesture)
                .accessibilityLabel("Nahrát hlasovou zprávu")
                .accessibilityAddTraits(.isButton)
                .accessibilityAction {
                    guard SaiConsent.isGiven else { return asking = .voice }
                    beginVoice()
                    isLocked = recorder.recording
                }
        }
    }

    private var micGesture: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                // Jedno stisknutí je jeden pokus, po zahození se nenahrává znovu.
                if !isPressed {
                    isPressed = true
                    if SaiConsent.isGiven { beginVoice() }
                }
                guard recorder.recording, !isLocked else { return }
                drag = CGSize(width: min(0, value.translation.width), height: min(0, value.translation.height))
                if drag.width < -110 {
                    cancelVoice()
                } else if drag.height < -80 {
                    isLocked = true
                    drag = .zero
                }
            }
            .onEnded { _ in
                isPressed = false
                // Okno až po puštění, jinak by stisknutí přerušilo a mikrofon by zůstal viset.
                guard SaiConsent.isGiven else { return asking = .voice }
                if !isLocked { finishVoice() }
            }
    }

    private func beginVoice() {
        switch ChatVoiceRecorder.permission {
        case .undetermined:
            // Systémový dotaz přeruší držení, po povolení se drží znovu.
            Task { if await ChatVoiceRecorder.requestPermission() { hintCount += 1 } }
        case .denied:
            isMicDenied = true
        case .granted:
            ChatVoicePlayer.shared.stop()
            isFocused = false
            isHintShown = false
            if !recorder.start() { model.sendError = "Mikrofon se nepodařilo spustit. Zkus to znovu." }
        }
    }

    private func finishVoice() {
        guard recorder.recording else { return }
        let wasLocked = isLocked
        isLocked = false
        drag = .zero
        if let voice = recorder.finish() {
            send("", .voice(voice.url, durationMs: voice.durationMs, waveform: voice.waveform))
        } else if !wasLocked {
            hintCount += 1
        }
    }

    private func cancelVoice() {
        guard recorder.recording else { return }
        recorder.cancel()
        isLocked = false
        drag = .zero
    }
}
