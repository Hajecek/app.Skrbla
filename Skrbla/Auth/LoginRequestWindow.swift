//
//  LoginRequestWindow.swift
//  Skrbla
//
//  Žádost má vlastní okno, aby ležela i nad otevřenými panely. Kryt obsahu (`PrivacyCover`) je ještě nad ní.
//

import SwiftUI
import UIKit

@MainActor
final class LoginRequestWindow {
    static let shared = LoginRequestWindow()

    /// Kde naposledy ležela lišta nad taby.
    var barFrame: CGRect?
    private var window: UIWindow?
    /// Žádost, která se shrnula do lišty. Otevře se zase z ní.
    private var minimizedID: LoginRequest.ID?

    /// Je pod žádostí vidět spodní lišta, nad kterou by šla shrnout?
    var hasBar: Bool {
        guard !LoginRequests.shared.isBarCovered, let root = appWindow?.rootViewController else { return false }
        return root.presentedViewController == nil && tabBar?.isHidden == false
    }

    /// Lišta se poprvé ukáže až se shrnutím, do té doby se její místo odhadne podle tabů.
    func barFrame(in screen: CGSize) -> CGRect {
        if let barFrame, barFrame.width > 0, barFrame.maxX <= screen.width, barFrame.maxY <= screen.height { return barFrame }
        let top = tabBar.map { $0.convert($0.bounds, to: nil).minY } ?? screen.height - 83
        return CGRect(x: 21, y: top - 56, width: screen.width - 42, height: 48)
    }

    private var scene: UIWindowScene? {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
    }

    private var appWindow: UIWindow? { scene?.windows.first { $0 !== window && $0.windowLevel == .normal && !$0.isHidden } }

    private var tabBar: UITabBar? {
        func find(in view: UIView) -> UITabBar? {
            if let bar = view as? UITabBar { return bar }
            for subview in view.subviews {
                if let bar = find(in: subview) { return bar }
            }
            return nil
        }
        return appWindow.flatMap(find)
    }

    /// Zámek ji schová hned, jinak se rozplyne nebo stáhne do lišty.
    func setVisible(_ isVisible: Bool, animated: Bool) {
        let requests = LoginRequests.shared
        guard isVisible else {
            guard let closing = window else { return }
            window = nil
            guard animated else {
                closing.isHidden = true
                return
            }
            closing.isUserInteractionEnabled = false
            if requests.isMinimized {
                // Do lišty se obrazovka stahuje sama, okno jen počká, až dosedne.
                minimizedID = requests.request?.id
                Task {
                    try? await Task.sleep(for: .seconds(0.6))
                    closing.isHidden = true
                }
                UIAccessibility.post(notification: .screenChanged, argument: nil)
                return
            }
            // Zavřená žádost se hned vrací na začátek. Bez posledního obrazu by při mizení probliklo „Jsi to ty?“.
            if let picture = closing.snapshotView(afterScreenUpdates: false) { closing.addSubview(picture) }
            UIView.animate(withDuration: 0.25) { closing.alpha = 0 } completion: { _ in closing.isHidden = true }
            return
        }
        guard window == nil, let scene else { return }

        // Klávesnice by ležela přes tlačítka.
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        let opensFromBar = minimizedID != nil && minimizedID == requests.request?.id
        minimizedID = nil
        let opened = UIWindow(windowScene: scene)
        opened.overrideUserInterfaceStyle = scene.keyWindow?.traitCollection.userInterfaceStyle ?? .unspecified
        opened.windowLevel = .alert
        let host = UIHostingController(rootView: LoginRequestView(requests: requests, opensFromBar: opensFromBar))
        // Při stahování je vidět aplikace pod ní.
        host.view.backgroundColor = .clear
        host.view.accessibilityViewIsModal = true
        opened.rootViewController = host
        opened.alpha = opensFromBar ? 1 : 0
        opened.isHidden = false
        if !opensFromBar { UIView.animate(withDuration: 0.25) { opened.alpha = 1 } }
        UIAccessibility.post(notification: .screenChanged, argument: nil)
        window = opened
    }
}
