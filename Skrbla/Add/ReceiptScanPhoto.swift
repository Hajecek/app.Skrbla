//
//  ReceiptScanPhoto.swift
//  Skrbla
//
//  Fotka pro obrazovku skenu a místa, kde na ní leží řádky textu. Hledá je telefon,
//  co v nich stojí, čte až server.
//

import UIKit
import Vision

struct ReceiptScanPhoto: Identifiable {
    let id = UUID()
    let image: UIImage
    /// Řádky shora dolů v násobcích rozměrů fotky, počátek vlevo nahoře.
    let rows: [CGRect]

    var aspect: CGFloat { image.size.height > 0 ? image.size.width / image.size.height : 1 }

    /// Nečitelnou fotku přeskočí, bez řádků pojede jen paprsek.
    static func prepare(_ photos: [Data]) async -> [ReceiptScanPhoto] {
        var prepared: [ReceiptScanPhoto] = []
        for photo in photos {
            guard let image = await thumbnail(photo) else { continue }
            prepared.append(ReceiptScanPhoto(image: image, rows: await findRows(image)))
        }
        return prepared
    }

    private static func thumbnail(_ photo: Data) async -> UIImage? {
        guard let image = UIImage(data: photo), image.size.width > 0, image.size.height > 0 else { return nil }
        let scale = min(1, 2048 / max(image.size.width, image.size.height))
        return await image.byPreparingThumbnail(ofSize: CGSize(width: image.size.width * scale, height: image.size.height * scale))
    }

    private static func findRows(_ image: UIImage) async -> [CGRect] {
        guard let picture = image.cgImage, let found = try? await DetectTextRectanglesRequest().perform(on: picture) else { return [] }
        return rows(from: found.map { $0.boundingBox.toImageCoordinates(CGSize(width: 1, height: 1), origin: .upperLeft) })
    }

    /// Název vlevo a cena vpravo jsou jeden řádek.
    static func rows(from boxes: [CGRect]) -> [CGRect] {
        var rows: [(first: CGRect, whole: CGRect)] = []
        for box in boxes.sorted(by: { $0.midY < $1.midY }) {
            if let row = rows.last, abs(box.midY - row.first.midY) < min(box.height, row.first.height) / 2 {
                rows[rows.count - 1].whole = row.whole.union(box)
            } else {
                rows.append((box, box))
            }
        }
        return rows.map(\.whole)
    }
}
