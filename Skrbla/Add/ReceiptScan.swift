//
//  ReceiptScan.swift
//  Skrbla
//
//  Účtenka z fotky: čte ji server Skrbly přes externí umělou inteligenci, nic neukládá. Položky se uloží až s výdajem.
//

import SwiftUI
import VisionKit

struct ReceiptRead: Decodable, Equatable {
    var merchant: String
    /// Den nákupu `RRRR-MM-DD`, když je na účtence čitelný.
    var date: String?
    var total: Double
    var category: String
    /// Ze špatné fotky si model ceny domýšlí.
    var isLegible: Bool
    var items: [ExpenseItem]

    var expenseCategory: ExpenseCategory { ExpenseCategory(rawValue: category) ?? .other }

    /// Dnešní nákup nebo účtenka bez data dostane současný čas.
    func purchaseDate(now: Date = Date()) -> Date {
        guard let date, date != FinanceDay.string(now), let day = FinanceDay.date(date) else { return now }
        return day
    }
}

enum ReceiptReader {
    /// Stejný limit má server.
    static let maxPhotos = 3

    static func read(_ photos: [Data]) async throws -> ReceiptRead {
        let files = zip(["photo", "photo_2", "photo_3"], photos).map { name, photo in
            ServerUpload(name: name, filename: "\(name).jpg", type: "image/jpeg", source: .data(photo))
        }
        do {
            return try await ServerSession.shared.upload("receipts/read", files: files)
        } catch let error as ServerError where error.status == 404 {
            throw ServerError(status: 404, code: error.code, message: "Server účtenky zatím číst neumí. Výdaj zapiš ručně.")
        }
    }
}

enum ReceiptAmount {
    /// Částka z textového pole; sleva je záporná.
    static func parse(_ text: String) -> Double? {
        let normalized = text
            .filter { !$0.isWhitespace }
            .replacingOccurrences(of: ",", with: ".")
            .replacingOccurrences(of: "−", with: "-")
        guard let value = Double(normalized), value.isFinite, abs(value) < 10_000_000 else { return nil }
        return rounded(value)
    }

    /// Podoba pro úpravy, bez mezer mezi tisíci.
    static func text(_ value: Double) -> String {
        let parts = SkrblaTheme.splitAmount(value)
        return (parts.whole + (parts.fraction == ",00" ? "" : parts.fraction)).replacingOccurrences(of: "\u{00A0}", with: "")
    }

    static func sum(_ items: [ExpenseItem]) -> Double {
        rounded(items.reduce(0) { $0 + $1.total })
    }

    static func rounded(_ value: Double) -> Double { (value * 100).rounded() / 100 }
}

/// Rozepsaná položka na kontrolní obrazovce.
struct ReceiptDraft: Identifiable {
    let id = UUID()
    var name: String
    var amount: String
    var category: ExpenseCategory
    private var original: ExpenseItem?

    init(_ item: ExpenseItem) {
        name = item.name
        amount = ReceiptAmount.text(item.total)
        category = item.category
        original = item
    }

    init(category: ExpenseCategory) {
        name = ""
        amount = ""
        self.category = category
    }

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Přidaný řádek, do kterého nikdo nic nenapsal. Neuloží se.
    var isBlank: Bool { trimmedName.isEmpty && amount.trimmingCharacters(in: .whitespaces).isEmpty }

    /// `nil` = chybí název nebo platná částka.
    var item: ExpenseItem? {
        guard !trimmedName.isEmpty, let total = ReceiptAmount.parse(amount) else { return nil }
        var item = original ?? ExpenseItem(name: trimmedName, total: total)
        // Cena za kus by k opravené částce neseděla.
        if item.total != total { item.unitPrice = nil }
        item.name = String(trimmedName.prefix(255))
        item.total = total
        item.category = category
        return item
    }
}

extension ExpenseItem {
    /// „2 × 24,90 Kč“, u jednoho kusu nic.
    var quantityText: String? {
        guard quantity != 1 else { return nil }
        let isWeight = quantity.truncatingRemainder(dividingBy: 1) != 0
        let count = quantity.formatted(.number.precision(.fractionLength(0...3)).locale(Locale(identifier: "cs_CZ"))) + (isWeight ? "\u{00A0}kg" : "")
        guard let unitPrice else { return isWeight ? count : count + "\u{00A0}×" }
        return "\(count) × \(SkrblaTheme.formatCurrency(unitPrice))"
    }

    static func countText(_ count: Int) -> String {
        switch count {
        case 1: "1 položka"
        case 2...4: "\(count) položky"
        default: "\(count) položek"
        }
    }
}

/// Systémový skener dokumentů: sám najde okraje účtenky a srovná ji.
struct ReceiptCamera: UIViewControllerRepresentable {
    /// Bez stránek = zrušeno nebo se focení nepovedlo.
    let onFinish: ([UIImage]) -> Void

    static var isSupported: Bool { VNDocumentCameraViewController.isSupported }

    func makeCoordinator() -> Coordinator { Coordinator(onFinish: onFinish) }

    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let camera = VNDocumentCameraViewController()
        camera.delegate = context.coordinator
        return camera
    }

    func updateUIViewController(_ controller: VNDocumentCameraViewController, context: Context) {}

    final class Coordinator: NSObject, VNDocumentCameraViewControllerDelegate {
        private let onFinish: ([UIImage]) -> Void

        init(onFinish: @escaping ([UIImage]) -> Void) { self.onFinish = onFinish }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan) {
            // O stránku navíc, ať jde poznat, že jich je moc.
            onFinish((0..<min(scan.pageCount, ReceiptReader.maxPhotos + 1)).map(scan.imageOfPage))
        }

        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) { onFinish([]) }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFailWithError error: Error) { onFinish([]) }
    }
}
