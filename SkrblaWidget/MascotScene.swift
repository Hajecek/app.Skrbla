//
//  MascotScene.swift
//  SkrblaWidget
//
//  Pozadí widgetu podle nálady maskota.
//

import SwiftUI

extension MascotMood {
    /// Barvy shora dolů. Horní část nese bílý text, proto je dost sytá.
    /// Jen bez rozpočtu je celý widget vybledlý a text tmavý, ať je na první pohled poznat, že něco chybí.
    var skyColors: [Color] {
        switch self {
        case .fresh: [Color(hex: 0x00857A), Color(hex: 0x27AE94)]
        case .chill: [Color(hex: 0x1769C2), Color(hex: 0x4DB4F0)]
        case .careful: [Color(hex: 0x5A35C8), Color(hex: 0x9A6BF2)]
        case .nervous: [Color(hex: 0xC24400), Color(hex: 0xF27F17)]
        case .over: [Color(hex: 0x6E0A1E), Color(hex: 0xD3203A)]
        case .broke: [Color(hex: 0x23262E), Color(hex: 0x4A505E)]
        case .asleep: [Color(hex: 0x0D1240), Color(hex: 0x2B3A94)]
        case .noBudget: [Color(hex: 0xE6EFF9), Color(hex: 0x9DB8D8)]
        case .away: [Color(hex: 0x0F6A45), Color(hex: 0x39B878)]
        }
    }

    var textColor: Color { self == .noBudget ? Color(hex: 0x22304A) : .white }
}

struct MascotScene: View {
    let mood: MascotMood
    let frame: Int

    private var sway: CGFloat { [0, 1, 0, -1][frame % 4] }
    private var isUp: Bool { !frame.isMultiple(of: 2) }

    var body: some View {
        ZStack {
            LinearGradient(colors: mood.skyColors, startPoint: .top, endPoint: .bottom)
            GeometryReader { proxy in
                details(proxy.size)
            }
        }
        .animation(.mascot, value: frame)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func details(_ size: CGSize) -> some View {
        switch mood {
        case .fresh: rays(size)
        case .chill: beach(size)
        case .careful: coins(size)
        case .nervous: glow(size, Color(hex: 0xFFD23E))
        case .over: flames(size)
        case .broke: spotlight(size)
        case .asleep: night(size)
        case .noBudget: rain(size)
        case .away: hills(size, Color(hex: 0x0B5638))
        }
    }

    /// Na střední velikosti je vlevo text a řádek týdne, výrazné kulisy proto patří jen doprava.
    private func isMedium(_ size: CGSize) -> Bool { size.width > size.height * 1.4 }

    /// Slunce a měsíc. Na velké velikosti je nahoře rozpočet, jdou tedy níž.
    private func sky(_ size: CGSize) -> CGPoint {
        size.height > 250 ? CGPoint(x: size.width - 46, y: size.height * 0.48) : CGPoint(x: size.width - 27, y: 27)
    }

    /// Paprsky za maskotem.
    private func rays(_ size: CGSize) -> some View {
        let center = MascotLayout.center(in: size)
        return ForEach(0..<12, id: \.self) { index in
            Path { path in
                path.move(to: .zero)
                path.addLine(to: CGPoint(x: -26, y: -400))
                path.addLine(to: CGPoint(x: 26, y: -400))
            }
            .fill(.white.opacity(0.13))
            .rotationEffect(.degrees(Double(index) * 30 + 8 * sway), anchor: .topLeading)
            .offset(x: center.x, y: center.y)
        }
    }

    private func beach(_ size: CGSize) -> some View {
        ZStack {
            Circle()
                .fill(Color(hex: 0xFFE066))
                .frame(width: 40, height: 40)
                .position(sky(size))
                .scaleEffect(isUp ? 1.03 : 1)
            cloud.position(x: size.width * (isMedium(size) ? 0.5 : 0.3) + 10 * sway, y: size.height * (isMedium(size) ? 0.3 : 0.56))
            cloud.scaleEffect(0.7).position(x: size.width * 0.86 - 8 * sway, y: size.height * 0.46)
            Ellipse()
                .fill(Color(hex: 0xF6D58E))
                .frame(width: size.width * (isMedium(size) ? 0.72 : 1.5), height: size.height * 0.5)
                .position(x: size.width * (isMedium(size) ? 0.86 : 0.5), y: size.height * 1.07)
        }
    }

    private var cloud: some View {
        ZStack {
            Capsule().frame(width: 52, height: 16)
            Circle().frame(width: 24, height: 24).offset(x: -6, y: -8)
            Circle().frame(width: 18, height: 18).offset(x: 11, y: -6)
        }
        .foregroundStyle(.white)
        .compositingGroup()
        .opacity(0.4)
    }

    private func coins(_ size: CGSize) -> some View {
        let spots: [(CGFloat, CGFloat, CGFloat)] = [(0.1, 0.62, 20), (0.92, 0.3, 16), (0.52, 0.52, 13), (0.95, 0.72, 22), (0.34, 0.9, 16)]
        return ForEach(spots.indices, id: \.self) { index in
            let spot = spots[index]
            Circle()
                .fill(Color(hex: 0xFFC531).opacity(0.5))
                .frame(width: spot.2, height: spot.2)
                .opacity(isMedium(size) && spot.0 < 0.5 ? 0 : 1)
                .position(
                    x: size.width * spot.0,
                    y: size.height * spot.1 + ((frame + index).isMultiple(of: 2) ? 5 : -5)
                )
        }
    }

    private func glow(_ size: CGSize, _ color: Color) -> some View {
        let center = MascotLayout.center(in: size)
        return ForEach([1.9, 1.45], id: \.self) { scale in
            Circle()
                .fill(color.opacity(0.22))
                .frame(width: center.size * scale, height: center.size * scale)
                .scaleEffect(isUp ? 1.08 : 1)
                .position(x: center.x, y: center.y)
        }
    }

    private func flames(_ size: CGSize) -> some View {
        ZStack {
            row(size, count: 6, height: 0.6, color: Color(hex: 0xFF5A1F), shift: 0)
            row(size, count: 8, height: 0.4, color: Color(hex: 0xFFB01F), shift: 1)
        }
    }

    private func row(_ size: CGSize, count: Int, height: CGFloat, color: Color, shift: Int) -> some View {
        let start = isMedium(size) ? size.width * 0.53 : 0
        let width = (size.width - start) / CGFloat(count)
        return ForEach(0..<count, id: \.self) { index in
            // Plameny vyskakují střídavě, oheň tak plápolá.
            let isTall = (frame + index + shift).isMultiple(of: 2)
            let flame = size.height * height * (isTall ? 1 : 0.68)
            DropShape()
                .fill(color)
                .frame(width: width * 1.5, height: flame)
                .position(x: start + width * (CGFloat(index) + 0.5), y: size.height + flame * 0.12 - flame / 2 + 12)
        }
    }

    private func spotlight(_ size: CGSize) -> some View {
        let center = MascotLayout.center(in: size)
        return ZStack {
            Path { path in
                path.move(to: CGPoint(x: center.x - 16, y: -10))
                path.addLine(to: CGPoint(x: center.x + 16, y: -10))
                path.addLine(to: CGPoint(x: center.x + center.size * 0.72, y: size.height))
                path.addLine(to: CGPoint(x: center.x - center.size * 0.72, y: size.height))
            }
            .fill(.white.opacity(isUp ? 0.13 : 0.1))
            Ellipse()
                .fill(.white.opacity(0.16))
                .frame(width: center.size * 1.44, height: 40)
                .position(x: center.x, y: size.height - 4)
        }
    }

    private func night(_ size: CGSize) -> some View {
        let stars: [(CGFloat, CGFloat, CGFloat)] = [
            (0.08, 0.5, 3), (0.2, 0.7, 2), (0.36, 0.56, 3.5), (0.5, 0.12, 2.5), (0.64, 0.2, 3), (0.74, 0.08, 2),
            (0.95, 0.5, 3), (0.06, 0.88, 2.5), (0.42, 0.84, 2), (0.6, 0.44, 2)
        ]
        return ZStack {
            ForEach(stars.indices, id: \.self) { index in
                let star = stars[index]
                Circle()
                    .fill(.white)
                    .frame(width: star.2, height: star.2)
                    .opacity((frame + index).isMultiple(of: 2) ? 0.95 : 0.35)
                    .position(x: size.width * star.0, y: size.height * star.1)
            }
            Circle()
                .fill(Color(hex: 0xFFE9A8))
                .overlay {
                    Circle().fill(Color(hex: 0xEBCB78)).frame(width: 8, height: 8).offset(x: -6, y: 4)
                    Circle().fill(Color(hex: 0xEBCB78)).frame(width: 5, height: 5).offset(x: 6, y: -5)
                }
                .frame(width: 34, height: 34)
                .position(sky(size))
        }
    }

    /// Prší jen na maskota. Na malé velikosti je nahoře částka, mráček proto vykukuje z rohu.
    private func rain(_ size: CGSize) -> some View {
        let seat = MascotLayout.seat(in: size)
        let ground = MascotLayout.slot(in: size).minY
        let head = seat.y - 80 / 200 * seat.size
        let isSmall = size.width <= 250
        let scale = seat.size / 200 * (isSmall ? 1 : 0.9)
        let cloud = isSmall ? CGPoint(x: size.width - 20, y: 11) : CGPoint(x: seat.x + 6, y: head - 42 * scale)
        return ZStack {
            ForEach(0..<14, id: \.self) { index in
                // Kapky padají střídavě, déšť tak neposkočí celý najednou.
                let isLow = (frame + index).isMultiple(of: 2)
                let depth = CGFloat(index * 37 % 14) / 14
                Capsule()
                    .fill(Color(hex: 0x5F86B5).opacity(isLow ? 0.7 : 0.35))
                    .frame(width: 4 * scale, height: 18 * scale)
                    .rotationEffect(.degrees(9))
                    // Přes částku vlevo nahoře nekape.
                    .opacity(isSmall && index < 7 && depth < 0.45 ? 0 : 1)
                    .position(
                        x: seat.x + (CGFloat(index) * 17 - 110) * scale,
                        y: cloud.y + 46 * scale + (ground - cloud.y - 70 * scale) * depth + (isLow ? 8 : -4) * scale
                    )
            }
            rainCloud
                .scaleEffect(scale)
                .position(x: cloud.x + 5 * sway * scale, y: cloud.y)
        }
    }

    private var rainCloud: some View {
        ZStack {
            Capsule().frame(width: 150, height: 44).offset(y: 14)
            Circle().frame(width: 72, height: 72).offset(x: -20, y: -8)
            Circle().frame(width: 54, height: 54).offset(x: 30, y: -2)
        }
        .foregroundStyle(LinearGradient(
            colors: [Color(hex: 0x8FA6C1), Color(hex: 0x6C86A6)], startPoint: .top, endPoint: .bottom
        ))
        .compositingGroup()
    }

    private func hills(_ size: CGSize, _ color: Color) -> some View {
        ZStack {
            Ellipse()
                .fill(color.opacity(0.5))
                .frame(width: size.width * 0.9, height: size.height * 0.7)
                .position(x: size.width * 0.12, y: size.height * 1.05)
            Ellipse()
                .fill(color.opacity(0.8))
                .frame(width: size.width * 1.2, height: size.height * 0.5)
                .position(x: size.width * 0.8, y: size.height * 1.08)
        }
    }
}

extension Animation {
    static let mascot = Animation.spring(duration: 0.55, bounce: 0.42)
}

/// Místo maskota ve widgetu. Sdílí ho obsah i pozadí, aby paprsky a světlo mířily na něj.
enum MascotLayout {
    /// Prázdné políčko na rozpočet, na kterém maskot bez rozpočtu sedí.
    static func slot(in size: CGSize) -> CGRect {
        let isSmall = size.width <= 250
        let inset: CGFloat = isSmall ? 10 : 12
        let height = size.height * (isSmall ? 0.22 : size.width > size.height * 1.4 ? 0.25 : 0.16)
        return CGRect(x: inset, y: size.height - inset - height, width: size.width - 2 * inset, height: height)
    }

    /// Maskot sedící na políčku: dosedá přesně na jeho horní hranu.
    static func seat(in size: CGSize) -> (x: CGFloat, y: CGFloat, size: CGFloat) {
        let edge = slot(in: size).minY
        let x: CGFloat
        let side: CGFloat
        if size.width > size.height * 1.4 {
            (x, side) = (size.width * 0.74, size.height * 0.64)
        } else if size.width > 250 {
            (x, side) = (size.width * 0.6, size.height * 0.46)
        } else {
            // Nad hlavou musí zbýt místo na částku, ta se s displejem nezmenšuje.
            (x, side) = (size.width * 0.68, min(size.height * 0.54, (edge - 55) / 0.76))
        }
        return (x, edge - (MascotCharacter.seatLine - 100) / 200 * side, side)
    }

    static func center(in size: CGSize) -> (x: CGFloat, y: CGFloat, size: CGFloat) {
        if size.width > size.height * 1.4 {
            // Střední: vpravo, spodek trochu pod okrajem.
            let side = size.height * 0.94
            return (size.width - side * 0.5 - 6, size.height - side * 0.43, side)
        }
        if size.width > 250 {
            let side = size.height * 0.56
            return (size.width / 2, size.height - side * 0.42, side)
        }
        let side = size.height * 0.7
        return (size.width / 2, size.height - side * 0.36, side)
    }
}
