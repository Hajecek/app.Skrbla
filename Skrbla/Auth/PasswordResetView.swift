//
//  PasswordResetView.swift
//  Skrbla
//

import SwiftUI

struct PasswordResetView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Text("Obnovit heslo e-mailem zatím nejde. Data v telefonu tím neztratíš, dostaneš se k nim i bez přihlášení.")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(24)
                .skrblaBackground()
                .navigationTitle("Zapomenuté heslo")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Zavřít") { dismiss() }
                    }
                }
        }
        .presentationDetents([.medium])
    }
}

#Preview {
    PasswordResetView()
}
