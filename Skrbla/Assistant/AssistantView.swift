//
//  AssistantView.swift
//  Skrbla
//
//  Chat s asistentem. Otevírá se stažením domovské obrazovky dolů.
//

import BorderBeamKit
import SwiftUI
import VoiceGlowKit

struct AssistantView: View {
    let onClose: () -> Void

    @EnvironmentObject private var financeStore: FinanceStore
    @Environment(\.openAddSheet) private var openAddSheet
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var greeting = AssistantGreeting.next()
    @State private var isGreetingShown = false
    @State private var messages: [AssistantMessage] = []
    @State private var reply: Task<Void, Never>?
    @State private var text = ""
    @StateObject private var recorder = VoiceRecorder()
    /// O kolik prst při držení mikrofonu ujel doleva.
    @State private var voiceDrag: CGFloat = 0
    /// Od jakého tažení doleva se nahrávka zruší.
    private static let cancelDistance: CGFloat = -90
    @State private var isVisible = false
    @State private var speechError: String?
    @FocusState private var isFocused: Bool
    @State private var viewport: CGSize = .zero
    @State private var headerBottom: CGFloat = 0
    @State private var greetingTop: CGFloat = 0
    private static let space = "assistant"

    @State private var isShowingInfo = false
    @State private var isAsleep = false
    @State private var mascotTaps = 0
    /// Po jaké době bez psaní bot usne.
    private static let sleepDelay: Duration = .seconds(20)

    private var question: String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Při psaní a v konverzaci je maskot malý v hlavičce, jinak velký uprostřed.
    private var isMascotCompact: Bool { isFocused || !messages.isEmpty }

    /// Cokoliv z tohohle se změní, bot se probudí a odpočet začne znovu.
    private struct Activity: Equatable {
        let text: String
        let messages: Int
        let isFocused, isRecording, isThinking: Bool
        let taps: Int
    }

    private var activity: Activity {
        Activity(
            text: text,
            messages: messages.count,
            isFocused: isFocused,
            isRecording: isVoiceActive,
            isThinking: isThinking,
            taps: mascotTaps
        )
    }

    private var isVoiceActive: Bool { recorder.phase != .idle }

    private var isThinking: Bool {
        messages.contains { $0.content == .thinking }
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            Group {
                if messages.isEmpty {
                    greetingView
                } else {
                    conversation
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.bottom, 26)
        }
        .defaultScrollAnchor(.bottom)
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        .scrollEdgeEffectStyle(.soft, for: .top)
        .safeAreaBar(edge: .top, spacing: 0) { header }
        .safeAreaInset(edge: .bottom, spacing: 0) { inputBar }
        .overlay(alignment: .topLeading) { mascot }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { viewport = $0 }
        .coordinateSpace(.named(Self.space))
        .task(id: activity) {
            isAsleep = false
            guard !isVoiceActive, !isThinking else { return }
            try? await Task.sleep(for: Self.sleepDelay)
            if !Task.isCancelled { isAsleep = true }
        }
        .onAppear {
            isVisible = true
            isGreetingShown = true
            recorder.onError = { speechError = $0 }
        }
        .onDisappear {
            isVisible = false
            reply?.cancel()
            recorder.discard()
        }
        .onChange(of: scenePhase) { _, phase in
            // Na pozadí mikrofon neběží, nahrávka počká v náhledu.
            if phase == .background { recorder.stop() }
        }
        .sheet(isPresented: $isShowingInfo) {
            AssistantInfoView { send($0) }
        }
        .sensoryFeedback(trigger: recorder.phase) { _, phase in
            switch phase {
            case .holding: .impact(weight: .medium)
            case .locked, .preview, .deleting: .impact(weight: .light)
            case .idle: nil
            }
        }
    }

    // MARK: - Hlavička

    private var header: some View {
        HStack {
            GlassIconButton(systemImage: "xmark", label: "Zavřít", action: onClose)
            Spacer()
            // Když je maskot velký, drží mu tu místo koule.
            Button(action: showInfo) {
                AssistantOrb()
                    .opacity(isMascotCompact ? 0 : 1)
                    .animation(.smooth(duration: 0.3), value: isMascotCompact)
                    .frame(width: 44, height: 44)
                    .contentShape(Circle())
            }
            .buttonStyle(SkrblaPressStyle())
            .padding(.trailing, -2)
            .accessibilityLabel("Co SAI umí")
        }
        .overlay { AssistantTitle() }
        .padding(.horizontal, HomeHeader.margin)
        .padding(.bottom, 4)
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(Self.space)).maxY } action: { headerBottom = $0 }
    }

    private func showInfo() {
        isFocused = false
        recorder.stop()
        isShowingInfo = true
    }

    // MARK: - Maskot

    /// Jedna květina na celou obrazovku: mezi středem a hlavičkou se přesouvá.
    private var mascot: some View {
        let free = max(greetingTop - headerBottom, 0)
        let large = min(1, free * 0.74 / MascotView.size)
        let center = isMascotCompact
            ? CGPoint(x: viewport.width - HomeHeader.margin - 20, y: headerBottom - 26)
            // Kousek pod středem volného místa, nahoře potřebuje prostor na výskok.
            : CGPoint(x: viewport.width / 2, y: headerBottom + free * 0.52)

        return MascotView(mood: isThinking ? .thinking : isAsleep ? .asleep : .calm) {
            mascotTaps += 1
            // V hlavičce maskot zakrývá tlačítko s nápovědou.
            if isMascotCompact { showInfo() }
        }
            .frame(width: MascotView.canvas, height: MascotView.canvas)
            .scaleEffect(isMascotCompact ? 44 / MascotView.size : large)
            .position(center)
            .animation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.8), value: isMascotCompact)
            .scaleEffect(isGreetingShown || reduceMotion ? 1 : 0.8)
            .opacity(isGreetingShown ? 1 : 0)
            .animation(.spring(response: 0.45, dampingFraction: 0.7).delay(0.7), value: isGreetingShown)
            // Stav přemýšlení hlásí konverzace.
            .accessibilityHidden(true)
    }

    // MARK: - Úvod

    private var greetingView: some View {
        VStack(spacing: 8) {
            Text(greeting.title)
                // Široký řez systémového písma jako v předloze.
                .font(.system(size: 27, weight: .bold).width(.expanded))
                .tracking(-0.4)
                .lineSpacing(1)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 20)
                .padding(.bottom, 16)
                // Nadpis se na místě rozsvítí z šedé do bílé, až když jsou návrhy venku.
                .opacity(isGreetingShown ? 1 : 0)
                .animation(.linear(duration: 0.2).delay(Emerging.delay(greeting.suggestions.count)), value: isGreetingShown)
                .accessibilityAddTraits(.isHeader)

            ForEach(Array(greeting.suggestions.enumerated()), id: \.offset) { index, suggestion in
                Button {
                    send(suggestion.text)
                } label: {
                    HStack(spacing: 14) {
                        Image(systemName: suggestion.systemImage)
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 38, height: 38)
                            .background(suggestion.color.gradient, in: Circle())
                        Text(suggestion.text)
                            .font(.system(size: 16, weight: .semibold))
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .padding(.leading, 11)
                    .padding(.trailing, 16)
                    .padding(.vertical, 10)
                    .background(.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .contentShape(Rectangle())
                }
                .buttonStyle(SkrblaPressStyle())
                // Návrhy vyjíždějí zpod pole pro zprávu, první je ten nejníž.
                .modifier(Emerging(isShown: isGreetingShown, order: greeting.suggestions.count - 1 - index))
            }
        }
        .foregroundStyle(.primary)
        .padding(.horizontal, HomeHeader.margin)
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(Self.space)).minY } action: { top in
            // S klávesnicí je květina v hlavičce a velké místo se neměří.
            if !isFocused { greetingTop = top }
        }
    }

    // MARK: - Konverzace

    private var conversation: some View {
        VStack(alignment: .leading, spacing: 22) {
            ForEach(messages) { message in
                messageView(message)
                    .transition(reduceMotion ? .opacity : AnyTransition(.blurReplace).combined(with: .offset(y: 16)))
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 16)
    }

    @ViewBuilder
    private func messageView(_ message: AssistantMessage) -> some View {
        switch message.content {
        case .question(let text):
            Text(text)
                .font(.system(size: 17))
                .padding(.horizontal, 16)
                .padding(.vertical, 11)
                .background(.primary.opacity(0.11), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                .padding(.leading, 48)
                .frame(maxWidth: .infinity, alignment: .trailing)
        case .thinking:
            Image(systemName: "ellipsis")
                .font(.system(size: 22, weight: .bold))
                .foregroundStyle(.secondary)
                .symbolEffect(.variableColor.iterative, isActive: !reduceMotion)
                .frame(height: 20)
                .accessibilityLabel("SAI přemýšlí")
        case .answer(let reply):
            if let breakdown = reply.breakdown {
                AssistantBreakdownCard(breakdown: breakdown)
            } else {
                Text(reply.text)
                    .font(.system(size: 17))
                    .lineSpacing(3)
                    .textSelection(.enabled)
                    .padding(.trailing, 16)
            }
        }
    }

    private func send(_ question: String) {
        guard !question.isEmpty else { return }
        recorder.discard()
        text = ""
        speechError = nil

        // Rozepsaná odpověď na předchozí otázku se zahodí.
        reply?.cancel()
        let thinking = AssistantMessage(content: .thinking)
        withAnimation(.smooth(duration: 0.4)) {
            messages.removeAll { $0.content == .thinking }
            messages.append(AssistantMessage(content: .question(question)))
            messages.append(thinking)
        }

        reply = Task {
            try? await Task.sleep(for: .milliseconds(700))
            guard !Task.isCancelled else { return }
            let answer = AssistantEngine(
                expenses: financeStore.expenses,
                subscriptions: financeStore.subscriptions,
                monthlyBudget: financeStore.monthlyBudget,
                webPlan: financeStore.plan
            ).reply(to: question)
            withAnimation(.smooth(duration: 0.4)) {
                messages.removeAll { $0.id == thinking.id }
                messages.append(AssistantMessage(content: .answer(answer)))
            }
            AccessibilityNotification.Announcement(answer.text).post()
        }
    }

    // MARK: - Pole pro zprávu

    private var inputBar: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let speechError {
                Text(speechError)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 16)
            }
            inputField
        }
        .padding(.horizontal, HomeHeader.margin)
        .padding(.bottom, 9)
    }

    private var inputField: some View {
        HStack(spacing: 0) {
            HStack(spacing: 0) {
                Menu {
                    Button("Přidat výdaj", systemImage: ExpenseKind.expense.systemImage) { openAdd(.expense) }
                    Button("Přidat příjem", systemImage: ExpenseKind.income.systemImage) { openAdd(.income) }
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 20, weight: .medium))
                        .frame(width: 44, height: 48)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(.primary.opacity(0.7))
                .accessibilityLabel("Přidat záznam")
                .offset(x: isVoiceActive ? -10 : 0)

                TextField("Zpráva", text: $text, prompt: Text("Napiš zprávu…"), axis: .vertical)
                    .font(.system(size: 17))
                    .lineLimit(1...4)
                    .focused($isFocused)
                    .tint(.primary)
                    .padding(.vertical, 13)
                    .offset(x: isVoiceActive ? -36 : 0)
            }
            .opacity(isVoiceActive ? 0 : 1)
            .animation(.easeOut(duration: isVoiceActive ? 0.12 : 0.2), value: isVoiceActive)
            .allowsHitTesting(!isVoiceActive)
            .accessibilityHidden(isVoiceActive)

            VoiceTrailingButton(
                showsSend: showsSend,
                isHolding: recorder.phase == .holding,
                isMicrophoneEnabled: recorder.phase == .idle,
                onPress: startRecording,
                onDrag: dragRecording,
                onRelease: { recorder.lock() },
                onStartLocked: {
                    startRecording()
                    recorder.lock()
                },
                onSend: { isVoiceActive ? sendRecording() : send(question) }
            )
        }
        .padding(.leading, 2)
        .frame(minHeight: 48)
        .background {
            // Pod tlačítkem vpravo, aby ho nezakrývala.
            VoiceMessageBar(recorder: recorder, drag: voiceDrag) {
                recorder.delete(animated: !reduceMotion)
            }
            .allowsHitTesting(recorder.phase == .preview)
        }
        // Při držení se lišta sama nafoukne a rozsvítí pod prstem.
        .glassEffect(.regular.interactive(), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        // Záře pod polem stoupá s hlasem, dokud se nahrává.
        .voiceGlow(
            type: .mobile,
            levelProvider: { recorder.inputLevel },
            active: recorder.isRecording,
            cornerRadius: 24,
            options: Self.glowOptions
        )
        // Paprsek obíhá okraj, dokud v poli čeká napsaná zpráva.
        .borderBeam(
            theme: .auto,
            active: !isVoiceActive && !question.isEmpty,
            borderRadius: 24
        )
        .overlay(alignment: .topTrailing) {
            VoiceLockBubble(isShown: recorder.phase == .locked) { recorder.stop() }
                .offset(y: -64)
        }
    }

    /// Barvy aplikace místo duhy. Širší a vyšší než výchozí, aby byla v nízkém poli vidět i v tichu.
    private static let glowOptions: VoiceGlowOptions = {
        var options = VoiceGlowOptions()
        options.colors = ["8B3FD9", "3E8FD6", "1FB58A", "C6F21A", "1FB58A", "3E8FD6", "8B3FD9"]
            .compactMap(VoiceGlowColor.init(hex:))
        options.hueRange = 0
        options.idle = 0.55
        options.sensitivity = 5
        options.brightness = 1.45
        return options
    }()

    private var showsSend: Bool {
        switch recorder.phase {
        case .idle: !question.isEmpty
        case .holding: false
        case .locked, .preview: true
        case .deleting: !recorder.isDeletedByDrag
        }
    }

    private func openAdd(_ kind: ExpenseKind) {
        isFocused = false
        openAddSheet?(kind)
    }

    // MARK: - Hlasovka

    private func startRecording() {
        speechError = nil
        voiceDrag = 0
        isFocused = false
        guard VoiceRecorder.isAuthorized else {
            Task { speechError = await VoiceRecorder.requestAccess() }
            return
        }
        recorder.start()
    }

    private func dragRecording(_ distance: CGFloat) {
        guard recorder.phase == .holding else { return }
        voiceDrag = distance
        if distance < Self.cancelDistance { recorder.delete(animated: !reduceMotion) }
    }

    private func sendRecording() {
        // Dokud se dopisuje přepis, bot přemýšlí.
        let thinking = AssistantMessage(content: .thinking)
        withAnimation(.smooth(duration: 0.4)) { messages.append(thinking) }
        Task {
            let transcript = await recorder.finish()
            guard isVisible else { return }
            guard transcript.isEmpty else { return send(transcript) }
            withAnimation(.smooth(duration: 0.4)) { messages.removeAll { $0.id == thinking.id } }
            speechError = "Nahrávce nebylo rozumět. Zkus to prosím znovu."
        }
    }
}

// MARK: - Model

private struct AssistantMessage: Identifiable {
    enum Content: Equatable {
        case question(String)
        case thinking
        case answer(AssistantEngine.Reply)
    }

    let id = UUID()
    let content: Content
}

struct AssistantGreeting {
    let title: String
    let suggestions: [(systemImage: String, color: Color, text: String)]

    static let all = [
        AssistantGreeting(title: "Kde začít?", suggestions: [
            ("chart.bar.fill", Color(hex: 0xFF6D33), "Za co utrácím nejvíc peněz?"),
            ("creditcard.fill", Color(hex: 0x5F93FF), "Kolik mě každý měsíc stojí všechna moje předplatná?"),
            ("target", Color(hex: 0x22BDC2), "Kolik můžu do konce měsíce ještě utratit?")
        ]),
        AssistantGreeting(title: "S čím ti můžu\ndnes pomoct?", suggestions: [
            ("percent", Color(hex: 0xB44CF0), "Jak si stojím oproti minulému měsíci?"),
            ("calendar", Color(hex: 0xE8487F), "Kdy mi odejde nejbližší platba za předplatné?"),
            ("bag.fill", Color(hex: 0xFF6D33), "Jaký byl můj největší výdaj tento měsíc?")
        ]),
        AssistantGreeting(title: "Potřebuješ s něčím\npomoct?", suggestions: [
            ("lightbulb.fill", Color(hex: 0xE0A020), "Kde se dá ušetřit?"),
            ("arrow.down.left", Color(hex: 0x3FAE3A), "Jaké mám tento měsíc příjmy?"),
            ("square.and.pencil", Color(hex: 0x5F93FF), "Jak si můžu rychle zapsat nový výdaj?")
        ])
    ]

    private static var opened = 0

    /// Při každém otevření jiný úvod.
    static func next() -> AssistantGreeting {
        defer { opened += 1 }
        return all[opened % all.count]
    }
}

// MARK: - Vzhled

/// Vyjede zespodu jako šedá rozmazaná skvrna, zaostří se, lehce přestřelí a usadí se.
/// Pořadí 0 je první.
private struct Emerging: ViewModifier {
    let isShown: Bool
    let order: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static func delay(_ order: Int) -> Double { 0.82 + 0.09 * Double(order) }

    func body(content: Content) -> some View {
        let delay = Self.delay(order)

        content
            .blur(radius: isShown || reduceMotion ? 0 : 10)
            .opacity(isShown ? 1 : 0)
            .animation(.easeOut(duration: 0.24).delay(delay), value: isShown)
            .offset(y: isShown || reduceMotion ? 0 : 48)
            .animation(.spring(response: 0.36, dampingFraction: 0.6).delay(delay), value: isShown)
    }
}

/// Koule s přechodem od krémové po petrolejovou, dole se rozplývá.
struct AssistantOrb: View {
    private let gradient = LinearGradient(
        stops: [
            .init(color: Color(hex: 0xFFF3D3), location: 0),
            .init(color: Color(hex: 0xD5D5C0), location: 0.2),
            .init(color: Color(hex: 0x98A69F), location: 0.42),
            .init(color: Color(hex: 0x566A72), location: 0.68),
            .init(color: Color(hex: 0x2F4048), location: 1)
        ],
        startPoint: .top,
        endPoint: .bottom
    )

    var body: some View {
        ZStack {
            Circle().fill(gradient).blur(radius: 2.5)
                .mask(LinearGradient(colors: [.clear, .black], startPoint: .center, endPoint: .bottom).padding(-8))
            Circle().fill(gradient)
                .mask(LinearGradient(
                    stops: [.init(color: .black, location: 0.5), .init(color: .clear, location: 0.95)],
                    startPoint: .top,
                    endPoint: .bottom
                ))
        }
        .frame(width: 40, height: 40)
        .accessibilityHidden(true)
    }
}

/// Má pevný rozměr displeje. Přes `ignoresSafeArea` by se při zmenšování okna
/// přestalo roztahovat pod stavový řádek.
struct AssistantBackground: View {
    let screen: ScreenMetrics

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let isDark = colorScheme == .dark
        let glow = isDark ? Color(hex: 0x4C626B) : Color(hex: 0xA9C6D0)

        ZStack(alignment: .top) {
            isDark ? Color(hex: 0x0C0C0C) : SkrblaTheme.background(colorScheme)
            // Elipsa širší než displej, střed má na horním okraji.
            EllipticalGradient(
                stops: [
                    .init(color: glow, location: 0),
                    .init(color: glow.opacity(0.78), location: 0.08),
                    .init(color: glow.opacity(0.5), location: 0.2),
                    .init(color: glow.opacity(0.2), location: 0.39),
                    .init(color: glow.opacity(0.08), location: 0.5),
                    .init(color: glow.opacity(0.03), location: 0.7),
                    .init(color: glow.opacity(0), location: 1)
                ],
                center: .center,
                startRadiusFraction: 0,
                endRadiusFraction: 0.5
            )
            .frame(width: 1700, height: 500)
            .offset(y: -250)
            .frame(width: 0, height: 0, alignment: .top)
            if !reduceMotion { AssistantHaze(height: screen.size.height) }
        }
        .frame(width: screen.size.width, height: screen.size.height)
        .offset(y: -screen.safeTop)
        .accessibilityHidden(true)
    }
}

#Preview {
    AssistantView(onClose: {})
        .environmentObject(FinanceStore.shared)
        .preferredColorScheme(.dark)
}
