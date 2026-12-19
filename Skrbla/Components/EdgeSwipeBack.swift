//
//  EdgeSwipeBack.swift
//  Skrbla
//

import SwiftUI

extension View {
    /// Vrátí tažení od levého kraje zpět i tam, kde je systémová lišta skrytá.
    /// Patří na kořen `NavigationStack`, aby žilo stejně dlouho jako on.
    func enablesEdgeSwipeBack() -> some View {
        background { EdgeSwipeBack().accessibilityHidden(true) }
    }
}

private struct EdgeSwipeBack: UIViewControllerRepresentable {
    final class Controller: UIViewController, UIGestureRecognizerDelegate {
        override func viewWillAppear(_ animated: Bool) {
            super.viewWillAppear(animated)
            attach()
        }

        override func viewDidDisappear(_ animated: Bool) {
            super.viewDidDisappear(animated)
            attach()
        }

        private func attach() {
            guard let gesture = navigationController?.interactivePopGestureRecognizer else { return }
            gesture.delegate = self
            gesture.isEnabled = true
        }

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let navigationController else { return false }
            return navigationController.viewControllers.count > 1
                && navigationController.transitionCoordinator == nil
        }
    }

    func makeUIViewController(context: Context) -> Controller {
        let controller = Controller()
        controller.view.isUserInteractionEnabled = false
        controller.view.backgroundColor = .clear
        return controller
    }

    func updateUIViewController(_ controller: Controller, context: Context) {}
}
