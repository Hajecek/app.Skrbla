//
//  ExpenseForm.swift
//  Skrbla
//
//  Detaily transakce při přidání i úpravě. Vzhled navazuje na `ExpenseDetailView`.
//

import SwiftUI

/// Kostra obrazovky: kolotoč kategorií, částka, karty s údaji a systémová lišta s uložením.
/// `onSave` uloží a vrátí uloženou transakci, zavření pak překryje vlna (`SaveWave`).
struct ExpenseForm<Amount: View>: View {
    @Binding var kind: ExpenseKind
    @Binding var title: String
    @Binding var note: String
    @Binding var category: ExpenseCategory
    @Binding var date: Date
    let saveTitle: String
    let savedMessage: String
    let canSave: Bool
    /// Počet položek z účtenky, bez nich se štítek pod částkou neukáže.
    let receiptItems: Int
    let onReceipt: () -> Void
    let onSave: () -> Expense?
    let onClose: () -> Void
    @ViewBuilder let amount: Amount

    @EnvironmentObject private var financeStore: FinanceStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @FocusState private var focus: Field?
    @State private var isCalendarOpen = false
    @State private var carousel: CategoryCarouselPosition
    @State private var hasAppeared = false
    @State private var isSaved = false
    /// Odtud se po uložení rozběhne vlna.
    @State private var saveButtonFrame = CGRect.zero
    /// Kategorie, u které se kolotoč zastavil. Názvy z historie se při točení nemění.
    @State private var settledCategory: ExpenseCategory
    /// Mince a pohupnutí částky při změně typu.
    @State private var bursts = 0

    init(
        kind: Binding<ExpenseKind>, title: Binding<String>, note: Binding<String>,
        category: Binding<ExpenseCategory>, date: Binding<Date>,
        saveTitle: String, savedMessage: String, canSave: Bool,
        receiptItems: Int = 0, onReceipt: @escaping () -> Void = {}, onSave: @escaping () -> Expense?, onClose: @escaping () -> Void,
        @ViewBuilder amount: () -> Amount
    ) {
        _kind = kind
        _title = title
        _note = note
        _category = category
        _date = date
        self.saveTitle = saveTitle
        self.savedMessage = savedMessage
        self.canSave = canSave
        self.receiptItems = receiptItems
        self.onReceipt = onReceipt
        self.onSave = onSave
        self.onClose = onClose
        self.amount = amount()
        _settledCategory = State(initialValue: category.wrappedValue)
        _carousel = State(initialValue: CategoryCarouselPosition(category.wrappedValue))
    }

    private static var dateCardID: String { "date" }

    private enum Field {
        case title, note
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { form(scroll: $0) }
        }
    }

    private func form(scroll: ScrollViewProxy) -> some View {
        ScrollView {
            VStack(spacing: 16) {
                ExpenseCategoryCarousel(selection: $category, position: carousel)
                    .modifier(FormEntrance(order: 0, isShown: hasAppeared))
                amountRow
                    .modifier(FormEntrance(order: 1, isShown: hasAppeared))
                    .padding(.bottom, 8)
                if receiptItems > 0, kind == .expense {
                    receiptLink
                        .padding(.top, -12)
                        .padding(.bottom, 8)
                }
                textCard
                    .modifier(FormEntrance(order: 2, isShown: hasAppeared))
                ExpenseDateCard(date: $date, isCalendarOpen: $isCalendarOpen, color: category.color)
                    .panelCard()
                    .id(Self.dateCardID)
                    .modifier(FormEntrance(order: 3, isShown: hasAppeared))
            }
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .onAppear { hasAppeared = true }
        .onChange(of: kind) { bursts += 1 }
        .task(id: category) {
            guard category != settledCategory else { return }
            try? await Task.sleep(for: .seconds(0.25))
            if !Task.isCancelled { withAnimation(.smooth(duration: 0.25)) { settledCategory = category } }
        }
        .onChange(of: isCalendarOpen) {
            if isCalendarOpen { focus = nil }
        }
        .task(id: isCalendarOpen) {
            guard isCalendarOpen else { return }
            // Celý kalendář se pod kartami nevejde. Dojet k němu jde, až když je rozbalený.
            try? await Task.sleep(for: .seconds(0.3))
            guard !Task.isCancelled else { return }
            withAnimation(.smooth(duration: 0.35)) { scroll.scrollTo(Self.dateCardID, anchor: .bottom) }
        }
        .onChange(of: category) { old, new in
            // Název doplněný z kategorie se mění s ní.
            if title == old.rawValue { title = new.rawValue }
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        .scrollEdgeEffectStyle(.soft, for: .vertical)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Zavřít", systemImage: "xmark", action: onClose)
            }
            ToolbarItem(placement: .principal) {
                ExpenseKindSwitch(selection: $kind)
            }
            // Spodní lišta zůstává pod klávesnicí a číselná klávesnice nemá Enter.
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Hotovo") {
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                }
                .fontWeight(.semibold)
            }
            ToolbarItem(placement: .bottomBar) {
                Button(action: save) {
                    Text("Uložit")
                        .font(.headline)
                        .foregroundStyle(canSave ? AnyShapeStyle(SkrblaTheme.ink) : AnyShapeStyle(.secondary))
                        .frame(minWidth: 200, minHeight: 32)
                }
                .buttonStyle(.glassProminent)
                .tint(SkrblaTheme.primary)
                .disabled(!canSave)
                .accessibilityLabel(saveTitle)
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { saveButtonFrame = $0 }
            }
        }
        .background {
            ExpenseFormBackdrop(position: carousel)
                .ignoresSafeArea()
                .accessibilityHidden(true)
        }
    }

    private var amountRow: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            // Znaménko je zkratka k přepínači nahoře.
            Button(action: flipKind) {
                Text(kind == .income ? "+" : "−")
                    .font(ExpenseAmountStyle.small)
                    // Na střed výšky číslic, ne na účaří.
                    .baselineOffset(9)
                    .contentTransition(.numericText())
                    .contentShape(Rectangle().inset(by: -12))
            }
            .buttonStyle(SkrblaPressStyle())
            .accessibilityHidden(true)
            amount
        }
        .foregroundStyle(SkrblaTheme.amount(kind, colorScheme))
        .animation(.smooth(duration: 0.3), value: kind)
        .modifier(AmountKick(kind: kind, trigger: bursts))
        .overlay {
            CoinBurst(kind: kind, trigger: bursts)
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity)
        // Mince letí i před kartami.
        .zIndex(1)
    }

    private var receiptLink: some View {
        Button(action: onReceipt) {
            Label("Účtenka · \(ExpenseItem.countText(receiptItems))", systemImage: "doc.text")
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                .background(.primary.opacity(0.1), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(SkrblaPressStyle())
        .accessibilityHint("Upraví položky")
        .modifier(FormEntrance(order: 1, isShown: hasAppeared))
        .transition(.opacity)
    }

    private func save() {
        guard canSave, !isSaved, let expense = onSave() else { return }
        isSaved = true
        // Vlna si obrazovku nejdřív vyfotí, pod ní se pak může hned zavřít.
        SaveWave.play(
            from: saveButtonFrame, expense: expense, message: savedMessage,
            deposit: Task { await FinanceSync.shared.deposit(for: expense.id) }, scheme: colorScheme
        )
        focus = nil
        onClose()
    }

    private var textCard: some View {
        VStack(spacing: 0) {
            row("Název") {
                TextField("Název", text: $title, prompt: Text(category.rawValue))
                    .focused($focus, equals: .title)
                    .submitLabel(.next)
                    .onSubmit { focus = .note }
            }
            .onTapGesture { focus = .title }

            let suggestions = titleSuggestions
            if !suggestions.isEmpty {
                suggestionStrip(suggestions)
                    .padding(.bottom, 12)
                    .transition(.opacity)
            }

            Divider()

            row("Poznámka") {
                // Víceřádkové pole si při otevírání okna změří špatnou výšku, určuje ji proto text pod ním.
                // Neviditelný znak drží výšku prázdné poznámky i posledního prázdného řádku.
                Text(note + "\u{200B}")
                    .lineLimit(5)
                    .frame(maxWidth: .infinity, alignment: .topTrailing)
                    .hidden()
                    .overlay(alignment: .top) {
                        TextField("Poznámka", text: $note, prompt: Text("Nepovinná"), axis: .vertical)
                            .lineLimit(1...5)
                            .focused($focus, equals: .note)
                    }
            }
            .onTapGesture { focus = .note }
        }
        .panelCard()
    }

    private var titleSuggestions: [ExpenseTitleSuggestion] {
        ExpenseTitleSuggestion.suggestions(
            from: financeStore.expenses, kind: kind, category: settledCategory, query: title
        )
    }

    private func suggestionStrip(_ suggestions: [ExpenseTitleSuggestion]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(suggestions) { suggestion in
                    Button {
                        withAnimation(.smooth) {
                            title = suggestion.title
                            category = suggestion.category
                        }
                        focus = nil
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: suggestion.category.systemImage)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(suggestion.category.color.mix(with: .white, by: colorScheme == .dark ? 0.3 : 0))
                                .accessibilityHidden(true)
                            Text(suggestion.title).lineLimit(1)
                        }
                        .font(.subheadline.weight(.medium))
                        .padding(.horizontal, 12)
                        .frame(minHeight: 36)
                        .background(.primary.opacity(0.08), in: Capsule())
                        .contentShape(Capsule())
                    }
                    .buttonStyle(SkrblaPressStyle())
                    .accessibilityLabel("Doplnit název \(suggestion.title), \(suggestion.category.rawValue)")
                }
            }
            .padding(.horizontal, 16)
        }
        // Pás jde až k okrajům karty.
        .padding(.horizontal, -16)
    }

    private func flipKind() {
        withAnimation(.smooth(duration: 0.3)) { kind = kind == .income ? .expense : .income }
    }

    private func row(_ label: String, @ViewBuilder value: () -> some View) -> some View {
        // Velké písmo se vedle popisku nevejde.
        let isStacked = dynamicTypeSize.isAccessibilitySize
        let layout = isStacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 16))
        return layout {
            Text(label)
                .foregroundStyle(.secondary)
                .fixedSize()
                .accessibilityHidden(true)
            value()
                .multilineTextAlignment(isStacked ? .leading : .trailing)
                .frame(maxWidth: .infinity, alignment: isStacked ? .leading : .trailing)
        }
        .font(.body)
        .padding(.vertical, 8)
        .frame(minHeight: 52)
        .contentShape(Rectangle())
    }
}

/// Velké koruny; haléře, měna a znaménko menší, stejně jako zůstatek na Domů.
enum ExpenseAmountStyle {
    static let large = Font.system(size: 60, weight: .bold)
    static let small = Font.system(size: 32, weight: .semibold)
}

/// Přepínač výdaje a příjmu s barevným jezdcem.
private struct ExpenseKindSwitch: View {
    @Binding var selection: ExpenseKind
    @Namespace private var slider

    var body: some View {
        HStack(spacing: 0) {
            ForEach(ExpenseKind.allCases) { kind in
                let isSelected = kind == selection
                Button {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.8)) { selection = kind }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: kind.systemImage)
                            .font(.footnote.weight(.bold))
                            .accessibilityHidden(true)
                        Text(kind.rawValue)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(isSelected ? AnyShapeStyle(SkrblaTheme.ink) : AnyShapeStyle(.primary))
                    .padding(.horizontal, 10)
                    .frame(maxWidth: .infinity, minHeight: 36)
                    .background {
                        if isSelected {
                            Capsule()
                                .fill(kind == .income ? SkrblaTheme.mint : Color(hex: 0xFF8A92))
                                .matchedGeometryEffect(id: "slider", in: slider)
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(4)
        .frame(width: 220)
        .glassEffect(.regular, in: Capsule())
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .sensoryFeedback(.impact(weight: .light), trigger: selection)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Typ transakce")
    }
}

/// Den z posuvného pásu nebo z rozbaleného kalendáře, vedle něj čas.
private struct ExpenseDateCard: View {
    @Binding var date: Date
    @Binding var isCalendarOpen: Bool
    let color: Color

    private static let locale = Locale(identifier: "cs_CZ")

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 12) {
                Button {
                    withAnimation(.smooth(duration: 0.3)) { isCalendarOpen.toggle() }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "calendar")
                            .foregroundStyle(.secondary)
                            .accessibilityHidden(true)
                        Text(ExpenseDays.title(for: date))
                            .fontWeight(.medium)
                            .contentTransition(.numericText())
                            .animation(.smooth(duration: 0.25), value: date)
                        Image(systemName: "chevron.down")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .rotationEffect(.degrees(isCalendarOpen ? 180 : 0))
                            .accessibilityHidden(true)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(SkrblaPressStyle())
                .accessibilityHint(isCalendarOpen ? "Zavře kalendář" : "Otevře kalendář")

                Spacer(minLength: 0)

                DatePicker("Čas", selection: $date, displayedComponents: .hourAndMinute)
                    .labelsHidden()
            }

            if isCalendarOpen {
                DatePicker("Datum", selection: $date, displayedComponents: .date)
                    .datePickerStyle(.graphical)
                    .labelsHidden()
                    .tint(color)
                    .onChange(of: ExpenseDays.calendar.startOfDay(for: date)) {
                        withAnimation(.smooth(duration: 0.3)) { isCalendarOpen = false }
                    }
                    .transition(.opacity)
            } else {
                ExpenseDayRuler(date: $date, color: color).transition(.opacity)
            }
        }
        .padding(.vertical, 6)
        .environment(\.locale, Self.locale)
        .sensoryFeedback(.selection, trigger: ExpenseDays.calendar.startOfDay(for: date))
    }

}

/// Dny projíždějí pod stojícím okénkem; den v okénku je vybraný.
private struct ExpenseDayRuler: View {
    @Binding var date: Date
    let color: Color

    /// Pás se během posouvání nesmí měnit, proto se skládá jen jednou.
    @State private var days: [Date]

    private static let pitch: CGFloat = 50
    private static let locale = Locale(identifier: "cs_CZ")

    init(date: Binding<Date>, color: Color) {
        _date = date
        self.color = color
        _days = State(initialValue: ExpenseDays.strip(around: date.wrappedValue))
    }

    var body: some View {
        SnapCarousel(ids: days, centered: day, pitch: Self.pitch) { item($0) }
        .background {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(color.gradient)
                .frame(width: Self.pitch, height: 64)
                .animation(.smooth, value: color)
        }
        .frame(height: 64)
        .padding(.horizontal, -16)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    private var day: Binding<Date> {
        Binding(
            get: { ExpenseDays.calendar.startOfDay(for: date) },
            set: { date = ExpenseDays.move(date, to: $0) }
        )
    }

    private func item(_ day: Date) -> some View {
        let isSelected = day == self.day.wrappedValue
        let isToday = ExpenseDays.calendar.isDateInToday(day)
        return Button {
            self.day.wrappedValue = day
        } label: {
            VStack(spacing: 3) {
                Text(day.formatted(.dateTime.weekday(.abbreviated).locale(Self.locale)))
                    .font(.caption)
                Text(day.formatted(.dateTime.day(.defaultDigits).locale(Self.locale)).replacingOccurrences(of: ".", with: ""))
                    .font(.title3.weight(.semibold))
                Circle()
                    .fill(isSelected ? .white : color)
                    .frame(width: 4, height: 4)
                    .opacity(isToday ? 1 : 0)
            }
            .foregroundStyle(isSelected ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
            .frame(maxWidth: .infinity, minHeight: 64)
            .contentShape(Rectangle())
        }
        .buttonStyle(SkrblaPressStyle())
        .visualEffect { content, proxy in
            let center = proxy.bounds(of: .scrollView(axis: .horizontal))?.midX ?? proxy.size.width / 2
            let distance = min(abs(proxy.size.width / 2 - center) / proxy.size.width, 4)
            return content
                .scaleEffect(1 - distance * 0.07)
                .opacity(1 - distance * 0.18)
        }
        .accessibilityLabel(ExpenseDays.title(for: day))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Dny v pásu a jejich názvy.
enum ExpenseDays {
    static let calendar = Calendar.current

    /// Poslední dva měsíce a dva týdny dopředu; u staršího data měsíc na obě strany.
    static func strip(around date: Date, now: Date = Date()) -> [Date] {
        let today = calendar.startOfDay(for: now)
        let day = calendar.startOfDay(for: date)
        let distance = calendar.dateComponents([.day], from: today, to: day).day ?? 0
        let isNear = (-60...14).contains(distance)
        return (isNear ? -60...14 : -30...30).compactMap {
            calendar.date(byAdding: .day, value: $0, to: isNear ? today : day)
        }
    }

    /// Změní den a nechá čas.
    static func move(_ date: Date, to day: Date) -> Date {
        let time = calendar.dateComponents([.hour, .minute, .second], from: date)
        return calendar.date(
            bySettingHour: time.hour ?? 0, minute: time.minute ?? 0, second: time.second ?? 0, of: day
        ) ?? day
    }

    static func title(for date: Date) -> String {
        if calendar.isDateInToday(date) { return "Dnes" }
        if calendar.isDateInYesterday(date) { return "Včera" }
        if calendar.isDateInTomorrow(date) { return "Zítra" }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "cs_CZ")
        formatter.dateFormat = calendar.isDate(date, equalTo: Date(), toGranularity: .year) ? "EEEEEE d. MMMM" : "d. MMMM yyyy"
        return formatter.string(from: date)
    }
}

/// Název z historie nabídnutý k doplnění.
struct ExpenseTitleSuggestion: Identifiable, Equatable {
    let title: String
    let category: ExpenseCategory

    var id: String { title }

    /// Nejčastější názvy stejného typu. „Ostatní“ je výchozí, proto nabízí ze všech kategorií.
    static func suggestions(
        from expenses: [Expense], kind: ExpenseKind, category: ExpenseCategory, query: String, limit: Int = 8
    ) -> [Self] {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let matching = expenses.filter {
            $0.kind == kind
                && (category == .other || $0.category == category)
                && $0.title != $0.category.rawValue
                && (query.isEmpty || $0.title.localizedStandardContains(query))
        }
        let groups = Dictionary(grouping: matching) { $0.title.lowercased() }
        // Vybraný název už nabízet netřeba.
        guard groups[query.lowercased()] == nil else { return [] }
        return groups.values
            .compactMap { group in group.max { $0.date < $1.date }.map { (latest: $0, count: group.count) } }
            .sorted { ($0.count, $0.latest.date) > ($1.count, $1.latest.date) }
            .prefix(limit)
            .map { Self(title: $0.latest.title, category: $0.latest.category) }
    }
}
