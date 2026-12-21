//
//  SkrblaWidgetControl.swift
//  SkrblaWidget
//
//  Tlačítko do Ovládacího centra, na zamčenou obrazovku a na tlačítko Akce.
//

import AppIntents
import SwiftUI
import WidgetKit

struct SkrblaWidgetControl: ControlWidget {
    static let kind = "com.hajecek.Skrbla.AddExpense"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind) {
            ControlWidgetButton(action: AddExpenseIntent()) {
                Label("Přidat výdaj", systemImage: "plus")
            }
            .tint(SkrblaTheme.lime)
        }
        .displayName("Přidat výdaj")
        .description("Otevře Skrblu rovnou na přidání výdaje.")
    }
}
