//
//  SplitPickGesture.swift
//  Skrbla
//

import SwiftUI
import UIKit

/// Zvednutí člověka z řady: podržením nebo tahem nahoru. Tah do strany dál posouvá řadu.
struct SplitPickGesture: UIGestureRecognizerRepresentable {
    let space: String
    let onPress: (Bool) -> Void
    let onTap: () -> Void
    let onBegan: (CGPoint) -> Void
    let onMoved: (CGPoint) -> Void
    let onEnded: (CGPoint, _ isCompleted: Bool) -> Void

    func makeUIGestureRecognizer(context: Context) -> PickRecognizer {
        let recognizer = PickRecognizer()
        update(recognizer)
        return recognizer
    }

    func updateUIGestureRecognizer(_ recognizer: PickRecognizer, context: Context) { update(recognizer) }

    private func update(_ recognizer: PickRecognizer) {
        recognizer.onPress = onPress
        recognizer.onTap = onTap
    }

    func handleUIGestureRecognizerAction(_ recognizer: PickRecognizer, context: Context) {
        let point = context.converter.location(in: .named(space))
        switch recognizer.state {
        case .began: onBegan(point)
        case .changed: onMoved(point)
        case .ended: onEnded(point, true)
        case .cancelled: onEnded(point, false)
        default: break
        }
    }
}

final class PickRecognizer: UIGestureRecognizer {
    var onPress: (Bool) -> Void = { _ in }
    var onTap: () -> Void = {}
    private var start = CGPoint.zero
    private var hold: Task<Void, Never>?

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        guard touches.count == 1, numberOfTouches == 1, let touch = touches.first else {
            state = state == .possible ? .failed : .cancelled
            return
        }
        start = touch.location(in: nil)
        onPress(true)
        hold = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(180))
            if !Task.isCancelled, self?.state == .possible { self?.state = .began }
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let touch = touches.first else { return }
        if state != .possible {
            state = .changed
            return
        }
        let point = touch.location(in: nil)
        let (dx, dy) = (point.x - start.x, point.y - start.y)
        if dy < -6, abs(dy) > abs(dx) {
            state = .began
        } else if hypot(dx, dy) > 10 {
            state = .failed
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        if state == .possible {
            state = .failed
            onTap()
        } else {
            state = .ended
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        state = state == .possible ? .failed : .cancelled
    }

    override func reset() {
        hold?.cancel()
        hold = nil
        onPress(false)
    }
}
