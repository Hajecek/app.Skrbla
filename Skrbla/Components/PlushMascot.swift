//
//  PlushMascot.swift
//  Skrbla
//
//  Plyšové tělo z Bot/ikona/maskot.png bez obličeje, na které se kreslí obličej a kostým.
//

import SwiftUI

struct PlushMascot<Face: View>: View {
    let size: CGFloat
    var hue = Angle.zero
    @ViewBuilder let face: Face

    var body: some View {
        Image("MascotBlank")
            .resizable()
            .hueRotation(hue)
            .frame(width: size, height: size)
            .overlay { PlushCanvas(size: size) { face } }
    }
}

/// Plátno 1024 × 1024 přes celé tělo, počátek má mezi očima.
struct PlushCanvas<Content: View>: View {
    let size: CGFloat
    @ViewBuilder let content: Content

    private let canvas: CGFloat = 1024

    var body: some View {
        ZStack { content }
            // Obličej na původním obrázku je mírně nakloněný a mimo střed.
            .rotationEffect(.degrees(-5.6))
            .offset(x: -17, y: -35)
            .frame(width: canvas, height: canvas)
            .scaleEffect(size / canvas)
            .frame(width: size, height: size)
    }
}
