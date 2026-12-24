//
//  ContentView.swift
//  Skrbla
//

import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var authState: AuthState

    var body: some View {
        // Bez účtu ukazuje SkrblaApp uvítací obrazovku, tady jen dobíhá odhlášení.
        if authState.isLoggedIn {
            TabMenuView()
        }
    }
}

#Preview {
    ContentView()
        .environmentObject(AuthState())
}
