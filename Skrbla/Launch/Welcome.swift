//
//  Welcome.swift
//  Skrbla
//

import Foundation

/// Uvítání u ověření, jako by ho říkal maskot. Záměrně bez jména: to máme jen
/// v prvním pádě a česky se oslovuje pátým.
struct Welcome: Equatable {
    let title: String
    let detail: String

    static func at(_ date: Date, calendar: Calendar = .current) -> Welcome {
        switch calendar.component(.hour, from: date) {
        case 5..<10:
            Welcome(title: "Dobré ráno!", detail: "Káva počká, peníze hlídám já.")
        case 10..<18:
            Welcome(title: "Hezký den!", detail: "Pojďme se podívat, jak na tom jste.")
        case 18..<23:
            Welcome(title: "Dobrý večer!", detail: "Zrekapitulujeme spolu dnešek?")
        default:
            Welcome(title: "Ještě nespíte?", detail: "Já taky ne. Hlídám vaše peníze.")
        }
    }
}
