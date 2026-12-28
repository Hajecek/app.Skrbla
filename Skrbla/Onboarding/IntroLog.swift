//
//  IntroLog.swift
//  Skrbla
//
//  Kdo už má úvod za sebou. Každý účet ho v telefonu vidí jednou, při prvním přihlášení.
//

import Foundation

/// Účet je `LocalUser.owner`, stejně jako u ostatních dat v telefonu.
struct IntroLog {
    private static let key = "Skrbla.hasCompletedOnboarding"
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    private static func key(_ owner: String) -> String { "\(key).\(owner)" }

    func isDone(for owner: String?) -> Bool {
        owner.map { defaults.bool(forKey: Self.key($0)) } ?? false
    }

    func finish(for owner: String?) {
        guard let owner else { return }
        defaults.set(true, forKey: Self.key(owner))
    }

    /// Host si založil účet a úvod už viděl. Další host v telefonu začíná od začátku.
    func move(from old: String, to new: String) {
        guard old != new, isDone(for: old) else { return }
        finish(for: new)
        defaults.removeObject(forKey: Self.key(old))
    }

    /// Starší verze měla jednu hodnotu pro celý telefon. Patří jen účtu, který je při aktualizaci
    /// přihlášený. Kdo se přihlásí až potom, může být nový.
    func adoptShared(for owner: String?) {
        guard defaults.object(forKey: Self.key) != nil else { return }
        if defaults.bool(forKey: Self.key) { finish(for: owner) }
        defaults.removeObject(forKey: Self.key)
    }
}
