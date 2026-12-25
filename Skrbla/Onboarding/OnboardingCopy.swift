//
//  OnboardingCopy.swift
//  Skrbla
//
//  Všechny texty úvodu na jednom místě.
//
//  Jak Skrbla mluví: je to držgrešle, která trpí za uživatele. Tyká, mluví v první osobě a krátce.
//  Každá scéna nejdřív řekne, co aplikace umí, a teprve potom si jednou rýpne. Vtipkuje o sobě
//  a o penězích, nikdy o tom, jak kdo utrácí. Neslibuje nic, co aplikace neumí, a o uživateli
//  mluví tak, aby věta seděla na ženu i na muže.
//

import Foundation

extension OnboardingPlay {
    /// Dva řádky, na každém nejvýš 18 znaků. Víc se velkým písmem nevejde.
    var title: String {
        switch step {
        case .hello: "Utrácíš ty,\ntrpím já"
        case .payday: chase == .over ? "Zapiš je\na neutečou" : "Výplata přišla,\nvýplata odešla"
        case .expense: "Zapiš to,\nnež vychladne"
        case .receipt: "Nechce se ti psát?\nVyfoť účtenku"
        case .split: "Dobré účty,\ndobří přátelé"
        case .lineup: isSolved ? "Máme ho!\nByla to ta kafe" : "Kam mizí peníze?\nMám podezřelé"
        case .assistant: talk == .asleep ? "Pšššt,\nSkrbla AI spí" : "Skrbla AI\nmá odpověď"
        case .lock: "Čmuchalům\nvstup zakázán"
        case .budget: "Kolik smíme\nměsíčně utratit?"
        case .finale: "Pizza byla cvičná,\nteď naostro"
        }
    }

    /// `daily` je denní limit pro nastavovaný rozpočet, `topic` rozkliknutá karta ve finále.
    func text(daily: Double, topic: FinaleTopic?) -> String { words(daily: daily, topic: topic).tied }

    private func words(daily: Double, topic: FinaleTopic?) -> String {
        switch step {
        case .hello: "Hlídám ti peníze. Zapíšeš, co utratíš, a já řeknu, kam to všechno mizí a kolik ti ještě zbývá."
        case .payday: paydayText
        case .expense: expenseText
        case .receipt: receiptText
        case .split: splitText
        case .lineup: lineupText
        case .assistant: assistantText
        case .lock: lockText
        case .budget:
            "Do konce měsíce to dělá \(SkrblaTheme.formatCurrency(daily)) na den. Ve widgetu podle toho budu jásat, nebo trpět."
        case .finale:
            topic?.text ?? "Nikam se neuložila a nic nedlužíš. Ťukni na kartu a uvidíš, co ještě umím."
        }
    }

    // MARK: - Peníze utíkají

    private var paydayText: String {
        let all = OnboardingStory.runaways.count
        switch chase {
        case .waiting: return "Znáš to? Vezmi síťku a zkus peníze pochytat, než uletí."
        case .flying: return "Rychle, letí pryč!"
        case .over:
            switch haul {
            case .nothing: return "Všechno uletělo. Zapisuj, co utratíš, a já vždycky dohledám, kam peníze zmizely."
            case .few, .most: return "Máš \(caught.count) z \(all), zbytek je v tahu. Zapisuj, co utratíš, a já dohledám, kam zmizel."
            case .everything: return "Všech \(all), klobouk dolů! Zapisovat výdaje je ale míň práce a nezadýcháš se u toho."
            }
        }
    }

    /// Co maskot řekne, když je po lovu. V tropické helmě se na něj strojí jako na safari.
    var paydayLine: String {
        switch haul {
        case .nothing: "Zbyl nám jen mol."
        case .few: "Na rohlík to bude."
        case .most: "Safari se povedlo!"
        case .everything: "Ty máš prsty!"
        }
    }

    // MARK: - Zápis

    private var expenseText: String {
        switch entry {
        case .waiting: "Pizza za \(OnboardingStory.money(OnboardingStory.price)). Ťukni na plus a zapíšeme ji ručně, dokud to ještě bolí."
        case .typing: "Napíšeš částku…"
        case .category: "…a vybereš kategorii. Pizza je bohužel jídlo, ne investice."
        case .saved: "Zapsáno! Najdeš ji v historii i v měsíční útratě. Tebe to nebolelo, mě ano."
        }
    }

    private var receiptText: String {
        guard isScanned else { return "Přejeď po ní paprskem. Přečtu obchod, datum i limonádu, ke které se nikdo nehlásí." }
        if isGuest { return "Fotky čte server, proto se nejdřív přihlas v záložce Zprávy. Pak už stačí cvaknout." }
        return switch states[.camera] {
        case .unknown: "Příště stačí cvaknout a zbytek opíšu za tebe. Teď vyskočí dotaz, jestli mě pustíš k fotoaparátu."
        case .denied: "K fotoaparátu nemám přístup. Povolíš ho v Nastavení, nebo účtenku vybereš z fotek."
        default: "Ťukneš na plus, nahoře na Účtenka a cvak. Opisovat ceny je moje hobby."
        }
    }

    // MARK: - Kamarádi

    private var splitText: String {
        let share = OnboardingStory.money(OnboardingStory.share), friend = OnboardingStory.friend
        guard isShared else { return "\(friend) jedla taky, tak ať taky platí. Přetáhni ji na pizzu." }
        guard isPlayed else { return "Spravedlivě napůl. \(friend) právě dostala žádost o \(share)." }
        if isGuest {
            let account = "Dělit účty a psát si můžeš po přihlášení v záložce Zprávy."
            return switch states[.notifications] {
            case .unknown: "\(account) Teď vyskočí dotaz, jestli ti smím posílat oznámení."
            case .denied, .unavailable: "\(account) Oznámení máš vypnutá."
            default: account
            }
        }
        return switch states[.notifications] {
        case .unknown: "\(friend) souhlasí, přátelství žije. Teď vyskočí dotaz na oznámení, ať víš o nových zprávách a účtech."
        case .denied, .unavailable: "Oznámení máš vypnutá, tak budu zticha. Zprávy a účty na tebe počkají v aplikaci."
        default: "\(friend) souhlasí, platíš jen \(share). Až ti někdo napíše nebo s tebou rozdělí účet, cinknu."
        }
    }

    // MARK: - Přehled

    private var lineupText: String {
        if isSolved {
            let coffee = OnboardingStory.money(OnboardingStory.runaways[0].price)
            return "\(OnboardingStory.culprit.rawValue) má na svědomí \(OnboardingStory.guilt)\u{00A0}% útraty, jen kafe spolklo \(coffee). Takhle ti v Analýzách rozeberu každý měsíc."
        }
        guard let speaking, let suspect = OnboardingStory.suspects.first(where: { $0.category == speaking }) else {
            return "Co zapíšeš, seřadím do kategorií. Ukaž na toho, kdo utratil nejvíc."
        }
        return "\(speaking.rawValue): \(OnboardingStory.money(suspect.amount)). To je malá ryba, hledej větší."
    }

    // MARK: - Skrbla AI

    private var assistantText: String {
        guard talk > .asleep else { return "Stáhni prst dolů a vzbudíš ji. V záložce Domů to funguje stejně. Nekouše, jen počítá." }
        guard isPlayed else {
            return talk == .awake
                ? "Tvoje osobní účetní, která nechce výplatu. Vyber, na co se jí zeptáš."
                : "Nic si nevymýšlí, počítá z toho, co si zapíšeš."
        }
        return switch states[.voice] {
        case .unknown: "Psát jí nemusíš, stačí mluvit. Teď vyskočí dotaz na rozpoznávání řeči a pak na mikrofon."
        case .denied: "Psát jí můžeš hned. Na mluvení povol v Nastavení mikrofon a rozpoznávání řeči."
        case .unavailable: "Ptej se vlastními slovy. Odpověď spočítá z toho, co si zapíšeš."
        default: "Psát jí nemusíš. Podrž v chatu mikrofon a zeptej se nahlas."
        }
    }

    // MARK: - Zámek

    private var lockText: String {
        guard isLocked else { return "Plíží se ti k penězům. Podrž\u{00A0}štít, než se dostanou dovnitř." }
        if hasTrouble { return "\(method.name) tě tentokrát nepoznalo. Zkus to znovu, nebo pokračuj." }
        let locks = "Když Skrblu opustíš, za pár vteřin se sama zamkne."
        if action == .ask(.faceID) {
            return method == .touchID
                ? "\(locks) Teď si zkusíme, že ji odemkneš otiskem prstu."
                : "\(locks) Teď vyskočí dotaz na odemykání přes \(method.name)."
        }
        return switch method {
        case .none: "Skrbla se zamyká stejným kódem jako tvoje zařízení. Až si ho nastavíš, začnu hlídat."
        case .passcode: "\(locks) Odemkneš ji kódem svého zařízení."
        default: "\(locks) Odemkneš ji přes \(method.name)."
        }
    }

    // MARK: - Hlášky maskota

    /// Lechtání má víc než jednu odpověď.
    var tickleLine: String {
        let lines = ["Hihi, to lechtá!", "Pozor, sypou se mi drobné!", "Nepustím ani chlup!", "Tohle ti přijde na účet.", "Dobře, tu korunu si nech."]
        return lines[max(0, tickles - 1) % lines.count]
    }

    /// Co si myslí o nastavované částce.
    var budgetLine: String {
        switch comfort {
        case ..<0.1: "To budeme jíst vzduch."
        case ..<0.34: "Rohlík je taky oběd."
        case ..<0.8: "S tím se dá žít."
        case ..<0.97: "Hele, žijeme si!"
        default: "To je rozpočet, nebo výhra?"
        }
    }

    // MARK: - Tlačítka

    var actionTitle: String {
        switch action {
        case .show: hint.text
        case .granted: step == .lock ? "Poznávám tě" : "Povoleno"
        case .saveBudget: "Nastavit \(OnboardingStory.money(budget))"
        case .finish: isReplay ? "Zavřít úvod" : "Otevřít Skrblu"
        case .next:
            switch step {
            case .hello: "Ukaž, co umíš"
            case .payday: "Dobře, zapisuju"
            default: "Pokračovat"
            }
        case .ask, nil: "Pokračovat"
        }
    }

    var asideTitle: String {
        switch aside {
        case .openSettings: "Otevřít Nastavení"
        case .retry: "Zkusit \(method.name) znovu"
        case .chaseAgain: "Chytat znovu"
        case .skipBudget: stored == nil ? "Nastavím později" : "Nechat, jak je"
        case nil: ""
        }
    }

    /// Co udělat prstem.
    var hint: (text: String, symbol: String) {
        switch step {
        case .payday: ("Chytej peníze", "hand.draw.fill")
        case .expense: entry == .waiting ? ("Ťukni na plus", "hand.tap.fill") : ("Přejeď na Jídlo", "hand.draw.fill")
        case .receipt: ("Táhni paprsek dolů", "hand.draw.fill")
        case .split: ("Přetáhni Evu na pizzu", "hand.draw.fill")
        case .lineup: ("Ukaž na pachatele", "hand.point.up.left.fill")
        case .assistant: talk == .asleep ? ("Stáhni prst dolů", "hand.draw.fill") : ("Vyber otázku", "hand.tap.fill")
        case .lock: ("Podrž štít", "hand.tap.fill")
        case .hello, .budget, .finale: ("", "hand.tap.fill")
        }
    }
}

extension String {
    /// Krátká předložka ani spojka nezůstane viset na konci řádku.
    var tied: String {
        replacingOccurrences(of: "(?<![\\p{L}\\d])([AIKOSUVZaikosuvz]|[KVZkvz]e) ", with: "$1\u{00A0}", options: .regularExpression)
    }
}

extension ExpenseCategory {
    /// Na co se kategorie vymluví, když na ni ukáže prst.
    var alibi: String {
        switch self {
        case .food: "Bez kafe nefunguju."
        case .shopping: "Vždyť to bylo ve slevě!"
        case .subscriptions: "Já sem chodím každý měsíc."
        case .entertainment: "Popcorn není zločin!"
        case .transport: "Já tudy jen projížděl."
        case .housing: "Já jsem celou dobu doma."
        case .health: "Mám to od doktora."
        case .other: "Já nic, já muzikant."
        }
    }
}

/// Zbytek funkcí, které se v příběhu s pizzou neukázaly.
enum FinaleTopic: CaseIterable {
    case subscriptions, widgets, messages, shortcut

    var title: String {
        switch self {
        case .subscriptions: "Předplatná"
        case .widgets: "Widgety"
        case .messages: "Zprávy"
        case .shortcut: "Rychlé plus"
        }
    }

    var text: String {
        switch self {
        case .subscriptions: "Předplatná: vidíš, kolik tě stojí měsíčně a kdy odejde další platba. I za tu posilovnu."
        case .widgets: "Widgety: denní limit na ploše i na zamčené obrazovce. Podle něj jásám, nebo trpím."
        case .messages: "Zprávy: piš si s kamarády. Podrž výdaj, dej Split a žádost o jejich díl jim spadne do chatu. Na výmluvy tam mají taky místo."
        case .shortcut: "Rychlé plus: přidej si ho do Ovládacího centra a nový výdaj máš na jedno ťuknutí."
        }
    }
}
