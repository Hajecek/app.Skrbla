//
//  WelcomeLines.swift
//  Skrbla
//
//  Co si rytíř a maskot z budoucnosti povídají. Ani jeden nechápe peníze a věci toho druhého.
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
        [.knight("Kdo ti hlídá poklad?"), .future("Skrbla."), .knight("Toho znám!", .happy)]
    ]

    static let meeting: [WelcomeLine] = [.knight("Kdo jsi, přízraku?", .shocked), .future("Hezký cosplay.", .happy)]
    /// Nápověda, že jde do hry zasáhnout.
    static let hint: [WelcomeLine] = [.knight("Pomoz mi, táhni!", .straining), .future("Ne, radši mně!", .straining)]

    // MARK: - Reakce

    static func poked(_ side: TugOfWar.Side, _ count: Int) -> WelcomeLine {
        let texts = side == .knight
            ? ["Za krále!", "Au, mé brnění!", "Ještě jednou!", "Do boje!"]
            : ["Boost!", "Síla +10.", "Přidej výkon!", "To šimrá."]
        return WelcomeLine(side: side, text: texts[count % texts.count], feeling: .happy)
    }

    static func victory(_ side: TugOfWar.Side) -> [WelcomeLine] {
        side == .knight
            ? [.knight("Sláva středověku!", .happy), .future("Potřebuju restart.", .beaten)]
            : [.future("Budoucnost vede!", .happy), .knight("To jsou čáry!", .beaten)]
    }

    static let overload: [WelcomeLine] = [.knight("Prší dukáty!", .shocked), .future("Nesahej na to!", .shocked)]
    static let password: [WelcomeLine] = [.knight("Nekoukám, čestně!"), .future("Vizor zatemněn.")]
    static let refused: [WelcomeLine] = [.knight("Tudy cesta nevede!", .shocked), .future("Přístup odepřen.", .shocked)]
    static let welcome: [WelcomeLine] = [.knight("Vítej!", .happy), .future("Vítej!", .happy)]
}
