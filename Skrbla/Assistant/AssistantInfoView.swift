//
//  AssistantInfoView.swift
//  Skrbla
//
//  Nadpis chatu a nápověda: kdo je SAI, co s ním jde probrat a co neumí.
//

import SwiftUI

// MARK: - Nadpis

/// „SAI“, které se na chvíli rozjede na „Skrbla AI“ a zase se složí.
/// Přehraje se po otevření chatu a na ťuknutí.
struct AssistantTitle: View {
    @State private var isExpanded = false
    @State private var middleWidth: CGFloat = 0
    @State private var plays = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 0) {
            Text("S")
            Text("krbla")
                .padding(.trailing, 4)
                .fixedSize()
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { middleWidth = $0 }
                .blur(radius: isExpanded ? 0 : 4)
                .opacity(isExpanded ? 1 : 0)
                .frame(width: isExpanded ? middleWidth : 0, alignment: .leading)
                .clipped()
            Text("AI")
        }
        .font(.system(size: 16, weight: .medium))
        .frame(height: 44)
        .contentShape(Rectangle())
        .onTapGesture { if !isExpanded { plays += 1 } }
        .task(id: plays) { await play() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Skrbla AI")
        .accessibilityAddTraits(.isHeader)
    }

    private func play() async {
        let animation: Animation? = reduceMotion ? nil : .spring(response: 0.55, dampingFraction: 0.82)
        do {
            // Po otevření počká, až se usadí zbytek obrazovky.
            if plays == 0 { try await Task.sleep(for: .milliseconds(1500)) }
            withAnimation(animation) { isExpanded = true }
            try await Task.sleep(for: .milliseconds(2200))
            withAnimation(animation) { isExpanded = false }
        } catch {
            isExpanded = false
        }
    }
}

// MARK: - Nápověda

struct AssistantTopic: Identifiable {
    let systemImage: String
    let color: Color
    let title: String
    let question: String

    var id: String { title }

    /// Každá otázka musí mít v `AssistantEngine` odpověď, hlídá to test.
    static let all = [
        AssistantTopic(systemImage: "chart.bar.fill", color: Color(hex: 0xFF6D33),
                       title: "Výdaje", question: "Za co utrácím nejvíc peněz?"),
        AssistantTopic(systemImage: "fork.knife", color: Color(hex: 0xE8487F),
                       title: "Kategorie", question: "Kolik jsem utratil za jídlo minulý měsíc?"),
        AssistantTopic(systemImage: "target", color: Color(hex: 0x22BDC2),
                       title: "Rozpočet", question: "Kolik můžu do konce měsíce ještě utratit?"),
        AssistantTopic(systemImage: "percent", color: Color(hex: 0xB44CF0),
                       title: "Srovnání", question: "Jak si stojím oproti minulému měsíci?"),
        AssistantTopic(systemImage: "creditcard.fill", color: Color(hex: 0x5F93FF),
                       title: "Předplatná", question: "Kdy mi odejde nejbližší platba za předplatné?"),
        AssistantTopic(systemImage: "arrow.down.left", color: Color(hex: 0x3FAE3A),
                       title: "Příjmy", question: "Jaké mám tento měsíc příjmy?"),
        AssistantTopic(systemImage: "lightbulb.fill", color: Color(hex: 0xE0A020),
                       title: "Úspory", question: "Kde se dá ušetřit?")
    ]
}

struct AssistantInfoView: View {
    /// Vybraná otázka se rovnou pošle do chatu.
    let onAsk: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                intro
                section("Co se mnou můžeš probrat", footer: "Klepni na otázku a hned ti odpovím.") {
                    ForEach(AssistantTopic.all) { topicRow($0) }
                }
                section("Jak se ptát") {
                    note("text.bubble.fill", "Napiš otázku vlastními slovy. Můžeš přidat i období, třeba včera, minulý týden nebo letos.")
                    note("microphone.fill", "Podrž mikrofon a mluv. Přejetím doleva nahrávku zrušíš, když prst jen pustíš, nahrává se dál.")
                    note("plus", "Plusem vedle pole pro zprávu zapíšeš výdaj nebo příjem.")
                }
                section("Dobré vědět") {
                    note("iphone", "Odpovědi počítám přímo v telefonu z tvých záznamů v aplikaci.")
                    note("waveform", "Hlasovky na text převádí rozpoznávání řeči od Applu, zvuk se k tomu může odeslat na jeho servery.")
                    note("exclamationmark.circle.fill", "Rozumím jen otázkám o tvých financích a můžu se splést. Finančního poradce nenahradím.")
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 4)
            .padding(.bottom, 32)
        }
        .scrollIndicators(.hidden)
        .scrollEdgeEffectStyle(.soft, for: .top)
        .safeAreaBar(edge: .top) {
            GlassIconButton(systemImage: "xmark", label: "Zavřít nápovědu") { dismiss() }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.top, 16)
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
        .presentationBackground(PanelStyle.background(colorScheme))
        .hiddenWhenLocked()
    }

    private var intro: some View {
        VStack(spacing: 12) {
            AssistantOrb()
                .scaleEffect(1.9)
                .frame(width: 76, height: 76)
                .padding(.bottom, 4)
            Text("Ahoj, jsem SAI")
                .font(.system(size: 27, weight: .bold).width(.expanded))
                .accessibilityLabel("Ahoj, jsem Skrbla AI")
                .accessibilityAddTraits(.isHeader)
            Text("Skrbla AI, tvůj pomocník na peníze. Projdu tvoje výdaje, příjmy, rozpočet i předplatná a řeknu ti, jak na tom jsi.")
                .font(.system(size: 16))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
    }

    private func section(
        _ title: String, footer: String? = nil, @ViewBuilder content: () -> some View
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.system(size: 18, weight: .semibold))
                .accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 0) { content() }
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            if let footer {
                Text(footer)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 14)
            }
        }
    }

    private func topicRow(_ topic: AssistantTopic) -> some View {
        Button {
            dismiss()
            onAsk(topic.question)
        } label: {
            HStack(spacing: 14) {
                Image(systemName: topic.systemImage)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 38, height: 38)
                    .background(topic.color.gradient, in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(topic.title)
                        .font(.system(size: 16, weight: .semibold))
                    Text(topic.question)
                        .font(.system(size: 14))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .contentShape(Rectangle())
        }
        .buttonStyle(SkrblaPressStyle())
    }

    private func note(_ systemImage: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: systemImage)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 24)
                .accessibilityHidden(true)
            Text(text)
                .font(.system(size: 15))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
    }
}

#Preview {
    AssistantInfoView(onAsk: { _ in })
        .preferredColorScheme(.dark)
}
