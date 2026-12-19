//
//  AssistantView.swift
//  Skrbla
//
//  Chat s asistentem. Otevírá se stažením domovské obrazovky dolů.
//

import AVFAudio
import BotAvatarsKit
import SwiftUI

struct AssistantView: View {
    let onClose: () -> Void

    @EnvironmentObject private var financeStore: FinanceStore
    @Environment(\.openAddSheet) private var openAddSheet
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var greeting = AssistantGreeting.next()
    @State private var isGreetingShown = false
    @State private var messages: [AssistantMessage] = []
    @State private var reply: Task<Void, Never>?
    @State private var text = ""
    @StateObject private var speech = SpeechRecognizer()
    @State private var isListening = false
    @State private var isVisible = false
    @State private var speechError: String?
    @FocusState private var isFocused: Bool

    private var question: String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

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
        // Zaoblené písmo ladí s maskotem.
        .fontDesign(.rounded)
        .onAppear {
            isVisible = true
            isGreetingShown = true
        }
        .onDisappear {
            isVisible = false
            reply?.cancel()
            stopListening()
        }
    }

    // MARK: - Hlavička

    private var header: some View {
        HStack {
            GlassIconButton(systemImage: "xmark", label: "Zavřít", action: onClose)
            Spacer()
            // V úvodu je maskot velký nad nadpisem, v konverzaci se přestěhuje sem.
            ZStack {
                if messages.isEmpty {
                    AssistantOrb()
                        .transition(.opacity)
                } else {
                    AssistantMascot(size: 44, isBusy: isThinking)
                        .transition(reduceMotion ? .opacity : .scale(scale: 0.3).combined(with: .opacity))
                }
            }
            .frame(width: 44, height: 44)
        }
        .overlay {
            Text("Skrbla")
                .font(.system(size: 16, weight: .medium))
                .accessibilityAddTraits(.isHeader)
        }
        .padding(.horizontal, HomeHeader.margin)
        .padding(.bottom, 4)
    }

    // MARK: - Úvod

    private var greetingView: some View {
        VStack(alignment: .leading, spacing: 0) {
            AssistantMascot(size: isFocused ? 64 : 92, isBusy: false)
                .padding(.leading, 28)
                .padding(.bottom, isFocused ? 10 : 20)
                .modifier(Emerging(isShown: isGreetingShown, order: greeting.suggestions.count))

            Text(greeting.title)
                .font(.system(size: 36, weight: .bold))
                .tracking(-0.4)
                .lineSpacing(-2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.leading, 32)
                // S klávesnicí se musí vejít maskot i dvouřádkový nadpis.
                .padding(.bottom, isFocused ? 22 : 40)
                // Nadpis se na místě rozsvítí z šedé do bílé, až když jsou návrhy venku.
                .opacity(isGreetingShown ? 1 : 0)
                .animation(.linear(duration: 0.2).delay(Emerging.delay(greeting.suggestions.count)), value: isGreetingShown)
                .accessibilityAddTraits(.isHeader)

            ForEach(Array(greeting.suggestions.enumerated()), id: \.offset) { index, suggestion in
                Button {
                    send(suggestion.text)
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: suggestion.systemImage)
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 26)
                        Text(suggestion.text)
                            .font(.system(size: 18, weight: .medium))
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .padding(.leading, 30)
                    .padding(.trailing, 24)
                    .padding(.top, index == 0 ? 0 : 11)
                    .padding(.bottom, index == greeting.suggestions.count - 1 ? 0 : 11)
                    .contentShape(Rectangle())
                }
                .buttonStyle(SkrblaPressStyle())
                // Návrhy vyjíždějí zpod pole pro zprávu, první je ten nejníž.
                .modifier(Emerging(isShown: isGreetingShown, order: greeting.suggestions.count - 1 - index))
            }
        }
        .foregroundStyle(.primary)
        .animation(.smooth(duration: 0.3), value: isFocused)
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
                .accessibilityLabel("Skrbla přemýšlí")
        case .answer(let text):
            Text(text)
                .font(.system(size: 17))
                .lineSpacing(3)
                .textSelection(.enabled)
                .padding(.trailing, 16)
        }
    }

    private func send(_ question: String) {
        guard !question.isEmpty else { return }
        stopListening()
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
                monthlyBudget: financeStore.monthlyBudget
            ).answer(to: question)
            withAnimation(.smooth(duration: 0.4)) {
                messages.removeAll { $0.id == thinking.id }
                messages.append(AssistantMessage(content: .answer(answer)))
            }
            AccessibilityNotification.Announcement(answer).post()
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

            TextField(
                "Zpráva",
                text: $text,
                prompt: Text(isListening ? "Poslouchám…" : "Napiš zprávu…"),
                axis: .vertical
            )
            .font(.system(size: 17))
            .lineLimit(1...4)
            .focused($isFocused)
            .tint(.primary)
            .padding(.vertical, 13)

            Button(action: trailingAction) {
                Image(systemName: trailingSymbol)
                    .font(.system(size: 20, weight: .medium))
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 48, height: 48)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(.primary.opacity(0.7))
            .accessibilityLabel(isListening ? "Ukončit diktování" : question.isEmpty ? "Diktovat" : "Odeslat")
        }
        .padding(.leading, 2)
        .frame(minHeight: 48)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private var trailingSymbol: String {
        if isListening { return "stop.fill" }
        return question.isEmpty ? "microphone.fill" : "arrow.up"
    }

    private func trailingAction() {
        if isListening {
            stopListening()
        } else if question.isEmpty {
            startListening()
        } else {
            send(question)
        }
    }

    private func openAdd(_ kind: ExpenseKind) {
        isFocused = false
        stopListening()
        openAddSheet?(kind)
    }

    // MARK: - Diktování

    private func startListening() {
        speechError = nil
        isFocused = false
        speech.requestAuthorization { isAuthorized, message in
            guard isAuthorized else {
                speechError = message
                return
            }
            Task {
                let canRecord = await AVAudioApplication.requestRecordPermission()
                // Mezitím mohl uživatel okno zavřít nebo začít psát.
                guard isVisible, !isListening, text.isEmpty else { return }
                guard canRecord else {
                    speechError = "Přístup k mikrofonu byl zamítnut."
                    return
                }
                isListening = true
                speech.start { text = $0 } onFinish: {
                    isListening = false
                } onError: { message in
                    speechError = message
                    isListening = false
                }
            }
        }
    }

    private func stopListening() {
        guard isListening else { return }
        isListening = false
        speech.stop()
    }
}

// MARK: - Model

private struct AssistantMessage: Identifiable {
    enum Content: Equatable {
        case question(String)
        case thinking
        case answer(String)
    }

    let id = UUID()
    let content: Content
}

struct AssistantGreeting {
    let title: String
    let suggestions: [(systemImage: String, text: String)]

    static let all = [
        AssistantGreeting(title: "Kde začít?", suggestions: [
            ("chart.bar.fill", "Za co utrácím nejvíc peněz?"),
            ("creditcard.fill", "Kolik mě každý měsíc stojí všechna moje předplatná?"),
            ("target", "Kolik můžu do konce měsíce ještě utratit?")
        ]),
        AssistantGreeting(title: "S čím ti můžu\ndnes pomoct?", suggestions: [
            ("percent", "Jak si stojím oproti minulému měsíci?"),
            ("calendar", "Kdy mi odejde nejbližší platba za předplatné?"),
            ("bag.fill", "Jaký byl můj největší výdaj tento měsíc?")
        ]),
        AssistantGreeting(title: "Potřebuješ s něčím\npomoct?", suggestions: [
            ("lightbulb.fill", "Kde se dá ušetřit?"),
            ("arrow.down.left", "Jaké mám tento měsíc příjmy?"),
            ("square.and.pencil", "Jak si můžu rychle zapsat nový výdaj?")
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

/// Maskot Skrbly. Na ťuknutí vyskočí, při přemýšlení hopsá.
private struct AssistantMascot: View {
    let size: Double
    let isBusy: Bool

    var body: some View {
        BotAvatar(type: .clover, state: isBusy ? .working : .default, size: size)
            // Balíček má jen anglické popisky a stav už hlásí konverzace.
            .accessibilityHidden(true)
    }
}

/// Koule s přechodem od krémové po petrolejovou, dole se rozplývá.
private struct AssistantOrb: View {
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
