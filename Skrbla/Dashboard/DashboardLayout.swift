//
//  DashboardLayout.swift
//  Skrbla
//
//  Karty pod sebou jako dosud, jen dva malé widgety za sebou se vejdou vedle sebe.
//

import SwiftUI

struct DashboardLayout: Layout {
    static let margin: CGFloat = 16
    static let spacing: CGFloat = 16

    struct Slot: Equatable {
        let isHalf: Bool
        let height: CGFloat
    }

    /// Kde je právě tažená karta; ostatní se skládají okolo jejího budoucího místa.
    var lifted: (index: Int, origin: CGPoint)?

    static func halfWidth(_ width: CGFloat) -> CGFloat { max((width - 2 * margin - spacing) / 2, 0) }

    /// Široké karty mají okraje samy v sobě, protože pás tipů jde od kraje ke kraji.
    static func frames(_ slots: [Slot], width: CGFloat) -> [CGRect] {
        let half = halfWidth(width)
        var frames: [CGRect] = []
        var y: CGFloat = 0
        var index = 0
        while index < slots.count {
            let slot = slots[index]
            if slot.isHalf, index + 1 < slots.count, slots[index + 1].isHalf {
                let height = max(slot.height, slots[index + 1].height)
                frames.append(CGRect(x: margin, y: y, width: half, height: height))
                frames.append(CGRect(x: margin + half + spacing, y: y, width: half, height: height))
                y += height + spacing
                index += 2
            } else {
                frames.append(CGRect(x: slot.isHalf ? margin : 0, y: y, width: slot.isHalf ? half : width, height: slot.height))
                y += slot.height + spacing
                index += 1
            }
        }
        return frames
    }

    /// Pořadí, ve kterém by karta ležela nejblíž místu, kde ji uživatel drží.
    /// Na současném pořadí nezávisí, takže karty při tažení nekmitají.
    static func nearestIndex(of index: Int, at origin: CGPoint, slots: [Slot], width: CGFloat) -> Int {
        var others = slots
        let moved = others.remove(at: index)
        let distances = slots.indices.map { candidate in
            var order = others
            order.insert(moved, at: candidate)
            let frame = frames(order, width: width)[candidate]
            return hypot(frame.minX - origin.x, frame.minY - origin.y)
        }
        let best = distances.min() ?? 0
        return distances[index] <= best ? index : distances.firstIndex(of: best) ?? index
    }

    private func frames(_ subviews: Subviews, width: CGFloat) -> [CGRect] {
        Self.frames(subviews.map { subview in
            let isHalf = subview[DashboardHalfKey.self]
            let proposal = ProposedViewSize(width: isHalf ? Self.halfWidth(width) : width, height: nil)
            return Slot(isHalf: isHalf, height: subview.sizeThatFits(proposal).height)
        }, width: width)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions().width
        return CGSize(width: width, height: frames(subviews, width: width).map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (index, frame) in frames(subviews, width: bounds.width).enumerated() {
            let origin = lifted?.index == index ? lifted?.origin ?? frame.origin : frame.origin
            subviews[index].place(
                at: CGPoint(x: bounds.minX + origin.x, y: bounds.minY + origin.y),
                proposal: ProposedViewSize(frame.size)
            )
        }
    }
}

struct DashboardHalfKey: LayoutValueKey {
    static let defaultValue = false
}
