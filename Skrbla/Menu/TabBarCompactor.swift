//
//  TabBarCompactor.swift
//  Skrbla
//
//  Při scrollování dolů zmenší systémovou lištu na samotné ikony.
//  Vestavěné `tabBarMinimizeBehavior` nechá jen vybranou záložku, takže by schovalo plus.
//

import SwiftUI
import UIKit

struct TabBarCompactor: UIViewControllerRepresentable {
    let isCompact: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeUIViewController(context: Context) -> Controller { Controller() }

    func updateUIViewController(_ controller: Controller, context: Context) {
        controller.reduceMotion = reduceMotion
        controller.isCompact = isCompact
    }

    final class Controller: UIViewController {
        var reduceMotion = false
        var isCompact = false {
            didSet { if isCompact != oldValue { apply(animated: !reduceMotion) } }
        }

        override func loadView() {
            view = UIView()
            view.isUserInteractionEnabled = false
            view.isAccessibilityElement = false
        }

        private var titles: [ObjectIdentifier: String] = [:]

        /// Zmenšená lišta ukazuje jen ikony; název zůstává pro VoiceOver.
        private func updateTitles(in tabBar: UITabBar) {
            for item in tabBar.items ?? [] {
                let id = ObjectIdentifier(item)
                if isCompact {
                    guard let title = item.title, !title.isEmpty else { continue }
                    titles[id] = title
                    item.accessibilityLabel = title
                    item.title = nil
                } else if let title = titles[id] {
                    item.title = title
                }
            }
        }

        private func apply(animated: Bool) {
            guard let tabBar = tabBarController?.tabBar else { return }
            let scale: CGFloat = 0.84
            // Lišta se zmenšuje ke spodnímu okraji, ne ke svému středu.
            let transform = isCompact
                ? CGAffineTransform(translationX: 0, y: tabBar.bounds.height * (1 - scale) / 4)
                    .scaledBy(x: scale, y: scale)
                : .identity
            guard animated else {
                updateTitles(in: tabBar)
                tabBar.transform = transform
                return
            }
            UIView.animate(
                withDuration: 0.38, delay: 0, usingSpringWithDamping: 0.84, initialSpringVelocity: 0,
                options: [.beginFromCurrentState, .allowUserInteraction]
            ) {
                self.updateTitles(in: tabBar)
                tabBar.layoutIfNeeded()
                tabBar.transform = transform
            }
        }
    }
}
