//
//  AddExpenseIntent.swift
//  Skrbla
//
//  Akce ovládacího prvku. Soubor patří do obou targetů: systém ji spouští až v otevřené
//  aplikaci, a proto ji musí znát i ona.
//

import AppIntents
import Combine

struct AddExpenseIntent: AppIntent {
    static let title: LocalizedStringResource = "Přidat výdaj"
    static let description = IntentDescription("Otevře Skrblu rovnou na přidání výdaje.")
    static let openAppWhenRun = true

    /// Požadavek čeká, dokud si ho aplikace nevyzvedne. Akce může při startu předběhnout její obsah.
    /// `OpenURLIntent` se tu použít nedá, vlastní schéma z ovládacího prvku systém nedoručí.
    @MainActor static let requests = CurrentValueSubject<Bool, Never>(false)

    @MainActor
    func perform() async throws -> some IntentResult {
        Self.requests.send(true)
        return .result()
    }
}
