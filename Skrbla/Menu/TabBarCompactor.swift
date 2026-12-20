//
//  TabBarCompactor.swift
//  Skrbla
//
//  Při scrollování dolů zmenší systémovou lištu na samotné ikony.
//  Po odemčení aplikace lišta vyjede zespodu, dokud je zamčeno, čeká pod okrajem.
//  Posun i zmenšení jdou přes `sublayerTransform`, ne přes `transform` lišty. Systém jí při odchodu
//  na pozadí a návratu nastavuje `frame` a ten se s `transform` nesnáší: lišta by zůstala posunutá.
//  Vestavěné `tabBarMinimizeBehavior` nechá jen vybranou záložku, takže by schovalo plus.
//

import SwiftUI
import UIKit

struct TabBarCompactor: UIViewControllerRepresentable {
    let isCompact: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.sessionUnlocked) private var sessionUnlocked

    func makeUIViewController(context: Context) -> Controller { Controller() }

    func updateUIViewController(_ controller: Controller, context: Context) {
        controller.reduceMotion = reduceMotion
        controller.isCompact = isCompact
        controller.isRevealed = sessionUnlocked || reduceMotion
    }

    final class Controller: UIViewController {
        var reduceMotion = false
        var isCompact = false {
            didSet { if isCompact != oldValue { apply(animated: !reduceMotion) } }
        }

        var isRevealed = true {
            didSet {
                guard isRevealed != oldValue else { return }
                guard let tabBar = tabBarController?.tabBar else { return }
                tabBar.layer.removeAllAnimations()
                guard isRevealed else {
                    tabBar.layer.sublayerTransform = transform(for: tabBar)
                    return
                }
                UIView.animate(
                    withDuration: 0.75, delay: 0.3, usingSpringWithDamping: 0.7, initialSpringVelocity: 0,
                    options: [.beginFromCurrentState, .allowUserInteraction]
                ) {
                    tabBar.layer.sublayerTransform = self.transform(for: tabBar)
                }
            }
        }

        /// Při studeném startu přijde zamčený stav dřív, než lišta existuje.
        override func viewIsAppearing(_ animated: Bool) {
            super.viewIsAppearing(animated)
            guard !isRevealed, let tabBar = tabBarController?.tabBar else { return }
            tabBar.layer.sublayerTransform = transform(for: tabBar)
        }

        private func transform(for tabBar: UITabBar) -> CATransform3D {
            guard isRevealed else { return CATransform3DMakeTranslation(0, tabBar.bounds.height + 60, 0) }
            guard isCompact else { return CATransform3DIdentity }
            let scale: CGFloat = 0.84
            // Lišta se zmenšuje ke spodnímu okraji, ne ke svému středu.
            let shift = CATransform3DMakeTranslation(0, tabBar.bounds.height * (1 - scale) / 4, 0)
            return CATransform3DScale(shift, scale, scale, 1)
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
            let transform = transform(for: tabBar)
            guard animated else {
                updateTitles(in: tabBar)
                tabBar.layer.sublayerTransform = transform
                return
            }
            UIView.animate(
                withDuration: 0.38, delay: 0, usingSpringWithDamping: 0.84, initialSpringVelocity: 0,
                options: [.beginFromCurrentState, .allowUserInteraction]
            ) {
                self.updateTitles(in: tabBar)
                tabBar.layoutIfNeeded()
                tabBar.layer.sublayerTransform = transform
            }
        }
    }
}
