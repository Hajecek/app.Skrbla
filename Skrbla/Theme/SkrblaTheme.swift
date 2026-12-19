//
//  SkrblaTheme.swift
//  Skrbla
//

import SwiftUI

enum SkrblaTheme {
    /// Barvy z lokálního webu (`assets/css/tokens.css`).
    static let lime = Color(hex: 0xC6F21A)
    static let limeDeep = Color(hex: 0x8FBF00)
    static let mustard = Color(hex: 0xE0AE3A)
    static let sky = Color(hex: 0x3E8FD6)
    static let ink = Color(hex: 0x101714)
    static let muted = Color(hex: 0x66756C)
    static let fog = Color(hex: 0xE8F0E4)
    static let fog2 = Color(hex: 0xD9E6D4)
    static let night = Color(hex: 0x0B1210)
    static let pine = Color(hex: 0x15231F)
    static let ok = Color(hex: 0x1F8A4C)

    static let primary = lime
    static let primaryDeep = limeDeep
    static let secondary = ok
    static let secondaryDeep = Color(hex: 0x166B3B)
    static let accent = mustard
    static let info = sky
    static let slate = ink
    static let danger = Color(hex: 0xD64545)

    static func background(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? night : fog
    }

    static func surface(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? pine : .white
    }

    static func text(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? .white : ink
    }

    static func positive(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? lime : limeDeep
    }

    static func formatCurrency(_ value: Double) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.groupingSeparator = " "
        formatter.maximumFractionDigits = value.truncatingRemainder(dividingBy: 1) == 0 ? 0 : 2
        formatter.minimumFractionDigits = 0
        let number = formatter.string(from: NSNumber(value: value)) ?? "\(value)"
        return "\(number) Kč"
    }

    static func formatDate(_ date: Date, style: DateFormatter.Style = .medium) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "cs_CZ")
        formatter.dateStyle = style
        formatter.timeStyle = .none
        return formatter.string(from: date)
    }

    static func formatDayHeader(_ date: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(date) { return "Dnes" }
        if cal.isDateInYesterday(date) { return "Včera" }
        return formatDate(date, style: .full)
    }

    static func formatSignedAmount(_ expense: Expense) -> String {
        "\(expense.kind.signedPrefix)\(formatCurrency(expense.amount))"
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 255) / 255,
            green: Double((hex >> 8) & 255) / 255,
            blue: Double(hex & 255) / 255,
            opacity: 1
        )
    }
}
