//
//  OnboardingPlay.swift
//  Skrbla
//
//  Průběh úvodu: která scéna je na řadě, co si uživatel zkusil a co dělá tlačítko dole.
//  Bez kreslení, texty jsou v OnboardingCopy a obrazy ve složce Scenes.
//

import Foundation
import Observation

@MainActor
@Observable
final class OnboardingPlay {
    enum Step: Int, CaseIterable, Identifiable {
        case hello, payday, expense, receipt, split, lineup, assistant, lock, budget, finale

        var id: Int { rawValue }
        var next: Step? { Step(rawValue: rawValue + 1) }
        var previous: Step? { Step(rawValue: rawValue - 1) }

        /// Scény, za které je nahoře mince. Za výplatu není, ta uletěla.
        static let rewarded: [Step] = [.expense, .receipt, .split, .lineup, .assistant, .lock, .budget]
    }

    /// Přechod, který právě proběhl. Skok maskota i rozlití barvy se počítají od něj.
    struct Move: Equatable {
        /// `nil` = úplný začátek, maskot teprve spadne na scénu.
        var from: Step?
        /// Kde maskot stál.
        var departure: HostSpot
        var at: Date
        var isForward = true
    }

    /// Co udělá tlačítko dole.
    enum Action: Equatable {
        /// Ukázka čeká na prst. Ťuknutí ji předvede samo.
        case show
        /// Systém se zeptá na oprávnění.
        case ask(OnboardingPermission)
        /// Povoleno, za chvíli se jde samo dál.
        case granted
        case saveBudget
        case next
        case finish
    }

    /// Druhá, nenápadná možnost.
    enum Aside: Equatable {
        case openSettings, skipBudget, chaseAgain
        /// Ověření se nedotáhlo, dá se pustit znovu.
        case retry(OnboardingPermission)
    }

    private(set) var step = Step.hello
    private(set) var move = Move(from: nil, departure: HostSpot.above, at: .distantFuture)
    private(set) var hasBegun = false
    private(set) var isFinished = false
    /// Dohrané scény.
    private(set) var played: Set<Step> = []
    /// Kolik mincí už si vydělal.
    var earned: Int { played.intersection(Step.rewarded).count }

    /// Bez účtu na serveru nejdou účtenky, zprávy ani dělení.
    let isGuest: Bool
    /// Přehrává se znovu z nastavení.
    let isReplay: Bool
    @ObservationIgnored var desk: PermissionDesk
    @ObservationIgnored private let pause: @MainActor (Double) async -> Void
    /// Poslední rozjetá ukázka, testy na ni čekají.
    @ObservationIgnored private(set) var running: Task<Void, Never>?

    init(
        isGuest: Bool = false, isReplay: Bool = false, desk: PermissionDesk = .closed,
        pause: @escaping @MainActor (Double) async -> Void = { try? await Task.sleep(for: .seconds($0)) }
    ) {
        self.isGuest = isGuest
        self.isReplay = isReplay
        self.desk = desk
        self.pause = pause
    }

    // MARK: - Tlačítko

    var isPlayed: Bool { played.contains(step) }

    var action: Action? {
        switch step {
        case .hello: return .next
        case .budget: return .saveBudget
        case .finale: return .finish
        case .payday, .expense, .receipt, .split, .lineup, .assistant, .lock:
            guard isPlayed else { return isWaitingForFinger ? .show : nil }
            if isCelebrating { return .granted }
            // Ptá se jen jednou. Kdo okno zavřel, nesmí tu uvíznout.
            if let permission, states[permission] == .unknown, !tried.contains(permission) { return .ask(permission) }
            return .next
        }
    }

    var aside: Aside? {
        switch action {
        case .saveBudget: return .skipBudget
        case .next:
            // Kdo nechytil všechno, bude to chtít zkusit líp.
            if step == .payday { return haul == .everything ? nil : .chaseAgain }
            guard let permission else { return nil }
            return switch states[permission] {
            case .denied: .openSettings
            case .unknown: .retry(permission)
            default: nil
            }
        default: return nil
        }
    }

    /// U vysvětlení k oprávnění má být jen jedna cesta, a to k systémovému oknu.
    var canSkip: Bool {
        switch action {
        case .ask, .granted, .finish: false
        default: true
        }
    }

    /// Jak dlouho po příchodu scény tlačítko ještě mlčí.
    private static let arrival = 0.6

    /// Druhé ťuknutí z dvojkliku patří ještě staré scéně. Novou by bez uživatele odehrálo, nebo by mu
    /// uložilo rozpočet, který ani neviděl.
    func act(now: Date = Date()) {
        guard now.timeIntervalSince(move.at) >= Self.arrival else { return }
        switch action {
        case .show: demonstrate()
        case .ask(let permission): Task { await ask(permission) }
        case .saveBudget:
            savedBudget = budget
            reward(.budget)
            advance()
        case .next: advance()
        case .finish: isFinished = true
        case .granted, nil: break
        }
    }

    // MARK: - Pohyb mezi scénami

    /// Scéna je vidět, maskot může přijít.
    func begin(at date: Date = Date()) {
        guard !hasBegun else { return }
        hasBegun = true
        move = Move(from: nil, departure: .above, at: date)
    }

    func advance() {
        guard let next = step.next else { return }
        go(to: next, isForward: true)
    }

    func back() {
        guard asking == nil, !isCelebrating, let previous = step.previous else { return }
        go(to: previous, isForward: false)
    }

    /// Rozpočet zatím nechce, ani kdyby ho před chvílí potvrdil. Mince za něj proto nebude.
    func skipBudget() {
        guard step == .budget else { return }
        savedBudget = nil
        played.remove(.budget)
        advance()
    }

    private func go(to next: Step, isForward: Bool) {
        move = Move(from: step, departure: HostSpot.of(self), at: Date(), isForward: isForward)
        step = next
        focus = nil
        hasTrouble = false
        // Nedotažené gesto se s odchodem ze scény pustí, i to předváděné.
        showing?.cancel()
        isShowing = false
        holding?.cancel()
        isHolding = false
        friendAt = nil
        pull = 0
        aimed = nil
        net = nil
        if !isScanned {
            beam = 0
            read = 0
        }
        // Kdo od uletujících peněz odejde, najde je zase všechny.
        if chase == .flying { gatherNotes() }
    }

    private func reward(_ step: Step) { played.insert(step) }

    // MARK: - Rány

    /// Kde na jevišti něco bouchlo. Pozadí se od toho místa rozvlní.
    struct Thump: Equatable {
        var count = 0
        var spot = CGPoint.zero
    }

    private(set) var thump = Thump()

    private func thump(at spot: CGPoint) { thump = Thump(count: thump.count + 1, spot: spot) }

    /// Maskot dopadl na zem.
    func land() {
        let spot = HostSpot.of(self)
        thump(at: CGPoint(x: spot.x, y: spot.y + spot.size * 0.42))
    }

    // MARK: - Oprávnění

    private(set) var states: [OnboardingPermission: PermissionState] = [:]
    /// Čím se aplikace odemyká na tomhle zařízení.
    private(set) var method = DeviceUnlock.Method.none
    /// Na co se systém právě ptá.
    private(set) var asking: OnboardingPermission?
    private(set) var isCelebrating = false
    /// Face ID uživatele nepoznalo, může to zkusit znovu.
    private(set) var hasTrouble = false
    /// Na co se systém ptal a odpověď nedostal.
    private var tried: Set<OnboardingPermission> = []

    /// O co si tahle scéna řekne.
    var permission: OnboardingPermission? {
        switch step {
        // Účtenky čte server, host by fotoaparát povolil zbytečně.
        case .receipt: isGuest ? nil : .camera
        case .split: .notifications
        case .assistant: .voice
        // Při přehrání z nastavení už zámek běží.
        case .lock: isReplay ? nil : .faceID
        case .hello, .payday, .expense, .lineup, .budget, .finale: nil
        }
    }

    /// Stav se mohl změnit i mimo aplikaci, třeba v Nastavení.
    func refreshPermissions() async {
        method = desk.method()
        for permission in OnboardingPermission.allCases {
            let state = await desk.state(permission)
            // Na rozhodnuté se systém znovu neptá a u Face ID předem nic neprozradí.
            let isDecided = states[permission] == .granted || states[permission] == .denied
            guard asking != permission, !(isDecided && state == .unknown) else { continue }
            states[permission] = state
        }
    }

    func ask(_ permission: OnboardingPermission) async {
        guard asking == nil, !isCelebrating else { return }
        let asked = step
        asking = permission
        hasTrouble = false
        let answer = await desk.ask(permission)
        asking = nil
        switch answer {
        case .granted:
            states[permission] = .granted
            isCelebrating = true
            await pause(1.1)
            isCelebrating = false
            if step == asked { advance() }
        case .denied:
            // Rozhodl se, nic mu nevyčítat a jít dál.
            states[permission] = .denied
            if step == asked { advance() }
        case .dismissed: tried.insert(permission)
        case .failed:
            tried.insert(permission)
            hasTrouble = true
        }
    }

    // MARK: - Ukázky

    /// Kam má maskot koukat, v bodech jeviště. `nil` = rozhodne scéna.
    var focus: CGPoint?
    /// Ukázka se přehrává sama, prst se do ní neplete a pohyb je pomalejší.
    private(set) var isShowing = false
    /// Jak dlouho trvá ukázka táhnutí.
    static let showTime = 1.2
    @ObservationIgnored private var showing: Task<Void, Never>?

    /// Čeká se na uživatele, dole je vidět nápověda.
    private var isWaitingForFinger: Bool {
        guard !isShowing else { return false }
        switch step {
        case .payday: return chase == .waiting
        case .expense: return entry == .waiting || entry == .category
        case .receipt: return !isScanned
        case .split: return !isShared
        case .lineup: return !isSolved
        case .assistant: return talk == .asleep || talk == .awake
        case .lock: return !isLocked
        case .hello, .budget, .finale: return false
        }
    }

    /// Předvede gesto místo uživatele.
    private func demonstrate() {
        guard !isShowing else { return }
        switch step {
        case .payday: startChase(at: Date())
        case .expense: entry == .waiting ? add() : choose(.food)
        case .receipt:
            show { play in
                play.beam = 1
                play.read = 1
            } then: { $0.finishScan() }
        case .split:
            show { $0.friendAt = SplitSpots.pizza } then: { $0.share() }
        case .lineup:
            show { $0.aimed = OnboardingStory.culprit } then: { $0.accuse(OnboardingStory.culprit) }
        case .assistant:
            if talk == .awake { return consult(OnboardingStory.questions[0]) }
            show { $0.pull = HomePull.threshold + 24 } then: { $0.wake() }
        case .lock:
            show { $0.isHolding = true } then: { $0.lock() }
        case .hello, .budget, .finale: break
        }
    }

    private func show(_ gesture: (OnboardingPlay) -> Void, then finish: @escaping @MainActor (OnboardingPlay) -> Void) {
        isShowing = true
        gesture(self)
        let task = Task {
            await pause(Self.showTime)
            guard !Task.isCancelled else { return }
            isShowing = false
            finish(self)
        }
        showing = task
        running = task
    }

    // MARK: Ahoj

    private(set) var tickles = 0
    private(set) var isTickled = false

    func tickle() {
        guard step == .hello || step == .finale else { return }
        tickles += 1
        isTickled = true
        thump(at: HostSpot.of(self).center)
        let count = tickles
        running = Task {
            await pause(2.2)
            if count == tickles { isTickled = false }
        }
    }

    // MARK: Výplata

    enum Chase: Equatable { case waiting, flying, over }

    struct Catch: Equatable {
        let at: Date
        let from: CGPoint
        /// Kolikátá v ruce je.
        let order: Int
    }

    private(set) var chase = Chase.waiting
    private(set) var chaseStart = Date.distantFuture
    /// Pochytané bankovky podle pořadí v příběhu.
    private(set) var caught: [Int: Catch] = [:]
    /// Kde prst drží síťku.
    private(set) var net: CGPoint?

    /// Jak lov dopadl. Podle toho se maskot tváří i mluví.
    enum Haul: Equatable, CaseIterable {
        case nothing, few, most, everything

        init(caught: Int, of all: Int) {
            switch caught {
            case ...0: self = .nothing
            case all...: self = .everything
            default: self = caught * 2 <= all ? .few : .most
            }
        }
    }

    var haul: Haul { Haul(caught: caught.count, of: OnboardingStory.runaways.count) }

    @ObservationIgnored private var chasing: Task<Void, Never>?

    /// Síťka jde za prstem. První máchnutí peníze vyplaší.
    func swing(at point: CGPoint, now: Date = Date(), isStill: Bool = false) {
        guard step == .payday, chase != .over else { return }
        net = point
        focus = point
        if chase == .waiting { startChase(at: now) }
        sweep(now: now, isStill: isStill)
    }

    /// Chytí všechno, co je zrovna pod síťkou. Když prst stojí, může do ní bankovka vletět sama.
    func sweep(now: Date = Date(), isStill: Bool = false) {
        guard chase == .flying, let net else { return }
        let time = now.timeIntervalSince(chaseStart)
        for index in OnboardingStory.runaways.indices where caught[index] == nil {
            guard PaydayFlight.isInReach(index, of: net, at: time, isStill: isStill) else { continue }
            caught[index] = Catch(at: now, from: PaydayFlight.spot(index, at: time, isStill: isStill), order: caught.count)
        }
        if caught.count == OnboardingStory.runaways.count { endChase() }
    }

    func lowerNet() {
        guard step == .payday else { return }
        net = nil
        focus = nil
    }

    private func startChase(at date: Date) {
        guard chase == .waiting else { return }
        chase = .flying
        chaseStart = date
        let task = Task {
            await pause(PaydayFlight.length)
            if !Task.isCancelled { endChase() }
        }
        chasing = task
        running = task
    }

    func chaseAgain() {
        guard step == .payday, chase == .over else { return }
        played.remove(.payday)
        gatherNotes()
    }

    /// Všechny peníze zpátky na místo, jako by se nic nestalo.
    private func gatherNotes() {
        chasing?.cancel()
        chase = .waiting
        chaseStart = .distantFuture
        caught = [:]
    }

    private func endChase() {
        guard chase == .flying else { return }
        chasing?.cancel()
        chase = .over
        lowerNet()
        running = Task {
            await pause(0.8)
            reward(.payday)
        }
    }

    // MARK: Výdaj

    enum Entry: Equatable { case waiting, typing, category, saved }

    private(set) var entry = Entry.waiting
    /// Kolik číslic částky už je napsaných.
    private(set) var digits = 0
    private(set) var category = ExpenseCategory.other
    @ObservationIgnored private var settling: Task<Void, Never>?

    /// Ťuknutí na plus.
    func add() {
        guard step == .expense, entry == .waiting else { return }
        entry = .typing
        running = Task {
            await pause(0.5)
            for count in 1...String(OnboardingStory.price).count {
                digits = count
                await pause(0.19)
            }
            await pause(0.25)
            entry = .category
        }
    }

    func choose(_ new: ExpenseCategory) {
        guard entry == .category else { return }
        category = new
        settling?.cancel()
        guard new == .food else { return }
        let task = Task {
            // Při rychlém tahu kategorie jen projede pod prstem.
            await pause(0.6)
            guard !Task.isCancelled, entry == .category, category == .food else { return }
            entry = .saved
            await pause(0.8)
            reward(.expense)
        }
        settling = task
        running = task
    }

    // MARK: Účtenka

    /// Kde je paprsek a kam až je účtenka přečtená, 0 nahoře a 1 dole.
    private(set) var beam = 0.0
    private(set) var read = 0.0
    private(set) var isScanned = false

    func scan(to value: Double) {
        guard step == .receipt, !isScanned, !isShowing else { return }
        beam = min(1, max(0, value))
        read = max(read, beam)
        if read > 0.96 { finishScan() }
    }

    private func finishScan() {
        guard !isScanned else { return }
        beam = 1
        read = 1
        isScanned = true
        running = Task {
            await pause(0.9)
            reward(.receipt)
        }
    }

    // MARK: Dělení

    /// Kde prst drží Evu. `nil` = stojí na svém místě.
    private(set) var friendAt: CGPoint?
    private(set) var isShared = false
    /// Shora spadla zpráva, že Eva zaplatí.
    private(set) var hasMessage = false
    /// Prst drží Evu nad pizzou, stačí ho zvednout.
    var isOverPizza: Bool { friendAt.map(SplitSpots.isOverPizza) ?? false }

    func carry(to point: CGPoint) {
        guard step == .split, !isShared, !isShowing else { return }
        friendAt = point
    }

    /// Puštěná nad pizzou se přidá k účtu, jinde se vrátí.
    func drop() {
        guard step == .split, !isShared, !isShowing else { return }
        if isOverPizza { share() } else { friendAt = nil }
    }

    private func share() {
        guard !isShared else { return }
        friendAt = nil
        isShared = true
        thump(at: SplitSpots.pizza)
        running = Task {
            await pause(1)
            hasMessage = true
            await pause(0.7)
            reward(.split)
        }
    }

    // MARK: Podezřelí

    /// Na koho prst právě ukazuje.
    private(set) var aimed: ExpenseCategory?
    /// Kdo se zrovna vymlouvá.
    private(set) var speaking: ExpenseCategory?
    private(set) var isSolved = false

    func aim(at category: ExpenseCategory?) {
        guard step == .lineup, !isShowing else { return }
        aimed = category
    }

    func accuse(_ category: ExpenseCategory) {
        guard step == .lineup, !isShowing else { return }
        aimed = nil
        speaking = category
        guard category == OnboardingStory.culprit, !isSolved else { return }
        isSolved = true
        thump(at: LineupSpots.head(of: category))
        running = Task {
            await pause(1.2)
            reward(.lineup)
        }
    }

    // MARK: Skrbla AI

    enum Talk: Int, Comparable {
        case asleep, awake, asked, thinking, answered

        static func < (left: Talk, right: Talk) -> Bool { left.rawValue < right.rawValue }
    }

    /// Stažení v bodech, práh je stejný jako na domovské obrazovce.
    private(set) var pull: CGFloat = 0
    private(set) var talk = Talk.asleep
    private(set) var question: String?

    var isPullArmed: Bool { pull >= HomePull.threshold }

    func pull(by distance: CGFloat) {
        guard step == .assistant, talk == .asleep, !isShowing else { return }
        // Čím dál, tím víc táhne zpátky.
        let way = max(0, distance)
        pull = 190 * (1 - exp(-way / 150))
    }

    func release() {
        guard step == .assistant, talk == .asleep, !isShowing else { return }
        if isPullArmed { wake() } else { pull = 0 }
    }

    private func wake() {
        guard talk == .asleep else { return }
        talk = .awake
        pull = 0
        thump(at: CGPoint(x: 180, y: 0))
    }

    /// Po odpovědi se dá ptát dál.
    func consult(_ question: String) {
        guard step == .assistant, talk == .awake || talk == .answered else { return }
        self.question = question
        talk = .asked
        running = Task {
            await pause(0.45)
            talk = .thinking
            await pause(1.3)
            talk = .answered
            await pause(0.9)
            reward(.assistant)
        }
    }

    // MARK: Zámek

    /// Jak dlouho se štít drží.
    static let holdTime = 1.1
    private(set) var isHolding = false
    private(set) var isLocked = false
    @ObservationIgnored private var holding: Task<Void, Never>?

    func hold(_ isDown: Bool) {
        guard step == .lock, !isLocked, !isShowing, isDown != isHolding else { return }
        isHolding = isDown
        holding?.cancel()
        guard isDown else { return }
        let task = Task {
            await pause(Self.holdTime)
            guard !Task.isCancelled, isHolding else { return }
            lock()
        }
        holding = task
        running = task
    }

    private func lock() {
        guard !isLocked else { return }
        isHolding = false
        isLocked = true
        thump(at: LockSpots.shield)
        running = Task {
            await pause(0.9)
            reward(.lock)
        }
    }

    // MARK: Rozpočet

    var budget = OnboardingStory.Budget.usual
    /// Rozpočet, který už v aplikaci je.
    private(set) var stored: Int?

    /// Na novém telefonu dorazí ze serveru třeba až uprostřed úvodu. Pravítko, se kterým ještě nikdo
    /// nehnul, se na něj přesune, jinak by ho výchozí částka přepsala na všech zařízeních.
    func learn(stored new: Int?) {
        let isUntouched = savedBudget == nil && budget == (stored ?? OnboardingStory.Budget.usual)
        stored = new
        if isUntouched { budget = new ?? OnboardingStory.Budget.usual }
    }

    /// Jak pohodlně se s částkou žije. Podle toho se maskot tváří a svítí slunce.
    var comfort: Double { OnboardingStory.Budget.comfort(budget) }
    /// Potvrzená částka, teprve ta se uloží.
    private(set) var savedBudget: Int?
}

// MARK: - Místa na jevišti

/// Dělení: kde leží pizza a kde čeká Eva.
enum SplitSpots {
    static let pizza = CGPoint(x: 180, y: 214)
    static let pizzaSize: CGFloat = 212
    static let friend = CGPoint(x: 296, y: 366)

    static func isOverPizza(_ point: CGPoint) -> Bool {
        hypot(point.x - pizza.x, point.y - pizza.y) < pizzaSize / 2 + 24
    }
}

extension HostSpot {
    /// Odkud maskot na začátku spadne.
    static let above = HostSpot(x: 180, y: -420, size: 236)

    /// Kam patří ve scéně, která je právě vidět.
    @MainActor
    static func of(_ play: OnboardingPlay) -> HostSpot {
        switch play.step {
        case .hello:
            return HostSpot(x: 180, y: 232, size: 236)
        case .payday:
            return HostSpot(x: 180, y: 318, size: 190)
        case .expense:
            switch play.entry {
            case .waiting: return HostSpot(x: 180, y: 114, size: 160)
            case .typing, .category: return HostSpot(x: 180, y: 84, size: 116)
            case .saved: return HostSpot(x: 180, y: 103, size: 150)
            }
        case .receipt:
            return HostSpot(x: 180, y: 72, size: 146)
        case .split:
            return play.isShared ? HostSpot(x: 92, y: 150, size: 142) : HostSpot(x: 100, y: 88, size: 146, tilt: -4)
        case .lineup:
            return HostSpot(x: 180, y: 88, size: 132)
        case .assistant:
            switch play.talk {
            case .asleep: return HostSpot(x: 180, y: 246 + play.pull * 0.3, size: 206, tilt: 5)
            case .awake: return HostSpot(x: 180, y: 142, size: 196)
            // Pod odpovědí přes sedm řádků, před ním leží zbylé otázky.
            case .asked, .thinking, .answered: return HostSpot(x: 180, y: 294, size: 128)
            }
        case .lock:
            return HostSpot(x: 180, y: 142, size: 190)
        case .budget:
            let coins = CGFloat(OnboardingStory.Budget.coins(play.budget))
            return HostSpot(x: 180, y: BudgetSpots.floor - coins * BudgetSpots.coin - 50, size: 118)
        case .finale:
            return HostSpot(x: 180, y: 226, size: 160)
        }
    }
}

/// Rozpočet: na čem stojí sloupeček mincí.
enum BudgetSpots {
    static let floor: CGFloat = 270
    /// Kolik přidá jedna mince na výšku.
    static let coin: CGFloat = 11.5
}
