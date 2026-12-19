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
    /// Linky na domovské obrazovce a grafy.
    static let violet = Color(hex: 0x8B3FD9)
    /// Příjmy.
    static let mint = Color(hex: 0x1FB58A)
    /// Výdaje a zhoršení v analýzách.
    static let coral = Color(hex: 0xFF4A57)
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
        scheme == .dark ? .black : Color(hex: 0xF4F3F7)
    }

    static func surface(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: 0x161518) : .white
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
        formatter.groupingSeparator = "\u{00A0}"
        formatter.maximumFractionDigits = value.truncatingRemainder(dividingBy: 1) == 0 ? 0 : 2
        formatter.minimumFractionDigits = 0
        let number = formatter.string(from: NSNumber(value: value)) ?? "\(value)"
        return "\(number)\u{00A0}Kč"
    }

    /// Rozdělí částku na celé koruny a haléře („1 234“, „,50“).
    static func splitAmount(_ value: Double) -> (whole: String, fraction: String) {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.groupingSeparator = "\u{00A0}"
        formatter.decimalSeparator = ","
        formatter.minimumFractionDigits = 2
        formatter.maximumFractionDigits = 2
        let text = formatter.string(from: NSNumber(value: value)) ?? "0,00"
        return (String(text.dropLast(3)), String(text.suffix(3)))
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

extension ExpenseCategory {
    var color: Color {
        switch self {
        case .food: return Color(hex: 0xFF6D33)
        case .transport: return Color(hex: 0x5F93FF)
        case .housing: return Color(hex: 0x22BDC2)
        case .shopping: return Color(hex: 0xB44CF0)
        case .entertainment: return Color(hex: 0xE8487F)
        case .health: return Color(hex: 0x3FAE3A)
        case .subscriptions: return Color(hex: 0x6C5CE7)
        case .other: return Color(hex: 0x6E6C75)
        }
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
