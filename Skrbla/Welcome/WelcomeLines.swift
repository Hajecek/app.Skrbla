//
//  WelcomeLines.swift
//  Skrbla
//
//  Co si rytíř a maskot z budoucnosti povídají a pokřikují. Ani jeden nechápe peníze a věci toho druhého.
//

import Foundation

struct WelcomeLine: Equatable {
    let side: TugOfWar.Side
    let text: String
    var feeling = Feeling.calm

    /// Jak dlouho bublina visí, delší text déle.
    var duration: Double { 1.1 + Double(text.count) * 0.055 }

    static func knight(_ text: String, _ feeling: Feeling = .calm) -> WelcomeLine {
        WelcomeLine(side: .knight, text: text, feeling: feeling)
    }

    static func future(_ text: String, _ feeling: Feeling = .calm) -> WelcomeLine {
        WelcomeLine(side: .future, text: text, feeling: feeling)
    }

    // MARK: - Hádky

    static let talks: [[WelcomeLine]] = [
        [.knight("Kde máš měšec?"), .future("V mobilu."), .knight("Tys ho zaklel?!", .shocked)],
        [.future("Zaplať hodinkami."), .knight("Slunečními?", .puzzled), .future("…cože?", .puzzled)],
        [.knight("Dlužíš mi tři groše!"), .future("Pošli QR kód."), .knight("Erbem neplatím!", .shocked)],
        [.future("Jaké máš heslo?"), .knight("Čest a sláva!", .happy), .future("Chybí číslice.")],
        [.knight("To jablko dole je k jídlu?", .puzzled), .future("Ne, k přihlášení.", .happy)],
        [.future("Mám tři procenta baterky.", .shocked), .knight("Přilož poleno!", .happy)],
        [.future("Nemám signál.", .shocked), .knight("Zapal oheň na věži!")],
        [.future("Co to cinká?", .puzzled), .knight("Peníze."), .future("Ty se dají držet?!", .shocked)],
        [.knight("Kolik stojí tvůj kůň?"), .future("Platím ho měsíčně."), .knight("Kůň na splátky?!", .shocked)],
        [.future("Účtenku do mailu?"), .knight("Do čeho?", .puzzled)],
        [.knight("Kdo ti hlídá poklad?"), .future("Skrbla."), .knight("Toho znám!", .happy)],
        [.knight("Proč ti svítí břicho?", .puzzled), .future("To je zůstatek."), .knight("Tak málo?!", .shocked)],
        [.future("Sdílej mi polohu."), .knight("Za třetím dubem."), .future("Nenalezeno.", .puzzled)],
        [.knight("Vyzývám tě listem!"), .future("Skončil ve spamu.", .happy)],
        [.future("Máš ten hrad na hypotéku?"), .knight("Dobyl jsem ho!", .happy), .future("Chytré.", .puzzled)],
        [.knight("Kolik máš poddaných?"), .future("Dva tisíce sledujících."), .knight("A orají?", .puzzled)],
        [.future("Objednal jsem pizzu."), .knight("Ulovils ji sám?", .shocked)],
        [.knight("Můj účet vede mnich."), .future("Můj vede appka."), .knight("Umí latinsky?", .puzzled)],
        [.future("Ta helma má Bluetooth?"), .knight("Má díru na oči.", .happy)],
        [.knight("Utratil jsem za podkovy."), .future("Jaká kategorie?"), .knight("Doprava!", .happy)],
        [.future("Aktualizuju se…"), .knight("Mám zavolat ranhojiče?", .shocked)],
        [.knight("U nás se platí slepicí."), .future("A jak ti vrátí?", .puzzled), .knight("Kuřetem.", .happy)],
        [.future("Kde se to brnění nabíjí?", .puzzled), .knight("U kováře.")],
        [.knight("Vidím draka!", .shocked), .future("To je dron s nákupem.", .happy)]
    ]

    /// V tunelu času, oba naráz.
    static let falling: [WelcomeLine] = [.knight("Áááá!", .shocked), .future("Jupííí!", .happy)]

    static let meetings: [[WelcomeLine]] = [
        [.knight("Kdo jsi, přízraku?", .shocked), .future("Hezký cosplay.", .happy)],
        [.knight("Kde to jsem?!", .shocked), .future("Spíš kdy.", .happy)],
        [.future("Ty jsi z muzea?", .puzzled), .knight("Já jsem z Kutné Hory!", .shocked)]
    ]
    /// Nápověda, že jde do přetahované zasáhnout.
    static let hint: [WelcomeLine] = [.knight("Pomoz mi, táhni!", .straining), .future("Ne, radši mně!", .straining)]

    // MARK: - Souboj

    static let challenges: [[WelcomeLine]] = [
        [.knight("Ta mince je má!"), .future("Tak si ji vybojuj.")],
        [.future("Dáme rychlý zápas?"), .knight("Braň se, plechovko!")],
        [.knight("Vyzývám tě na souboj!"), .future("Výzva přijata.")],
        [.future("Kdo prohraje, platí."), .knight("Na život a na groš!")]
    ]
    /// Když se jim přetahování omrzí.
    static let enough: [[WelcomeLine]] = [
        [.knight("Dost! Rozhodne meč!"), .future("Konečně akce.")],
        [.future("Tohle nikam nevede."), .knight("Tak k zbraním!")]
    ]
    static let draws: [[WelcomeLine]] = [
        [.knight("Remíza?", .puzzled), .future("Remíza.")],
        [.future("Dochází mi baterka."), .knight("A mně dech.")],
        [.knight("Bojuješ ctně."), .future("Dám ti pět hvězd.", .happy)]
    ]

    /// Povel k salvě.
    static let volleys = Sides(
        knight: ["Lučištníci, palte!", "Zasypte ho šípy!", "Vypusťte šípy!"],
        future: ["Pew, pew, pew!", "Lasery na maximum.", "Cíl zaměřen."]
    )
    static let guards = Sides(
        knight: ["Kryju se!", "Za štít!", "Neprojdeš!"],
        future: ["Blokuju spam.", "Firewall zapnut.", "Štít na sto procent."]
    )
    static let ouches = Sides(
        knight: ["Au, má helma!", "To se nepočítá!", "Kdo to byl?!"],
        future: ["Au, má anténa!", "Kritická chyba!", "Kdo vypnul štít?!"]
    )
    /// Povel k velké ráně.
    static let strikes = Sides(
        knight: ["Katapult, teď!", "Chytej kámen!"],
        future: ["Zásilka na cestě.", "Raketa letí."]
    )
    static let booms = Sides(
        knight: ["Vidím tři koně…", "Kde mám nohy?"],
        future: ["Chyba 404: záda.", "Restartuju se…"]
    )
    static let clashes: [[WelcomeLine]] = [
        [.knight("Na meče!"), .future("Mám světelný.")],
        [.future("Pojď blíž, konzervo!"), .knight("Za krále!")],
        [.knight("Zkřížíme čepele!"), .future("Nabito mám.")]
    ]

    static func pick(_ texts: Sides<[String]>, _ side: TugOfWar.Side, _ turn: Int, _ feeling: Feeling = .calm) -> WelcomeLine {
        WelcomeLine(side: side, text: texts[side][turn % texts[side].count], feeling: feeling)
    }

    // MARK: - Reakce

    static let pokes = Sides(
        knight: ["Za krále!", "Au, mé brnění!", "Ještě jednou!", "Do boje!", "Přidej, panoši!", "Cítím sílu dubu!", "Hurá na něj!"],
        future: ["Boost!", "Síla +10.", "Přidej výkon!", "To šimrá.", "Turbo zapnuto.", "Kombo!", "Dík za lajk."]
    )

    static let victories = Sides<[[WelcomeLine]]>(
        knight: [
            [.knight("Sláva středověku!", .happy), .future("Potřebuju restart.", .beaten)],
            [.knight("Mince je má!", .happy), .future("Chci opravnou hru.", .beaten)],
            [.knight("Dnes bude hostina!", .happy), .future("Aspoň s wifi?", .beaten)]
        ],
        future: [
            [.future("Budoucnost vede!", .happy), .knight("To jsou čáry!", .beaten)],
            [.future("Snadný level.", .happy), .knight("Můj kůň se směje.", .beaten)],
            [.future("Nové skóre!", .happy), .knight("Povím to králi!", .beaten)]
        ]
    )

    /// Kdo ťukne na díru, tomu vysype mince.
    static let feeding: [WelcomeLine] = [.knight("Prší dukáty!", .shocked), .future("Nekrm tu díru!", .shocked)]
    static let waiting: [WelcomeLine] = [.knight("Díra přemýšlí…", .puzzled), .future("Načítám…")]
    static let password: [WelcomeLine] = [.knight("Nekoukám, čestně!"), .future("Vizor zatemněn.")]
    static let refusals: [[WelcomeLine]] = [
        [.knight("Tudy cesta nevede!", .shocked), .future("Přístup odepřen.", .shocked)],
        [.future("Tohle nesedí.", .puzzled), .knight("Zkus jiné zaklínadlo!")],
        [.knight("Stráž tě nepustila!", .shocked), .future("Zkus to znovu.")]
    ]
    static let welcome: [WelcomeLine] = [.knight("Vítej!", .happy), .future("Vítej!", .happy)]
}
