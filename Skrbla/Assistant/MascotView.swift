//
//  MascotView.swift
//  Skrbla
//
//  Náš bot v chatu. Kreslí ho WKWebView ze souboru Mascot.html, který se
//  sestavuje ze složky Bot (vzhled je v Bot/bot.json).
//

import SwiftUI
import WebKit

/// Maskot Skrbly. Na ťuknutí vyskočí, při přemýšlení hopsá, z nudy usne.
struct MascotView: UIViewRepresentable {
    /// Velikost květiny. Plátno je větší, aby se vešel i výskok.
    static let size: CGFloat = 220
    static let canvas: CGFloat = 360

    /// Hodnoty jsou názvy stavů v Bot/engine.
    enum Mood: String {
        case calm = "default"
        case thinking = "working"
        case asleep = "sleeping"
    }

    let mood: Mood
    let onTap: () -> Void

    func makeUIView(context: Context) -> Container {
        let container = Container()
        let web = MascotPage.shared.webView
        web.frame = container.bounds
        web.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        container.addSubview(web)

        // Skok si stránka obslouží sama, aplikace se o ťuknutí jen dozví.
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tapped))
        tap.cancelsTouchesInView = false
        tap.delegate = context.coordinator
        container.addGestureRecognizer(tap)
        return container
    }

    func updateUIView(_ container: Container, context: Context) {
        context.coordinator.onTap = onTap
        MascotPage.shared.mood = mood
    }

    func makeCoordinator() -> Coordinator { Coordinator(onTap: onTap) }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var onTap: () -> Void

        init(onTap: @escaping () -> Void) { self.onTap = onTap }

        @objc func tapped() { onTap() }

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
        ) -> Bool { true }
    }

    /// Průhledný okraj plátna nesmí brát ťuknutí okolním prvkům.
    final class Container: UIView {
        override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
            let margin = (MascotView.canvas - MascotView.size) / 2
            return bounds.insetBy(dx: margin, dy: margin).contains(point)
        }
    }
}

/// Jedna stránka pro celou aplikaci: plyš se peče jen jednou a při dalším
/// otevření chatu je hned vidět.
@MainActor
final class MascotPage: NSObject, WKNavigationDelegate {
    static let shared = MascotPage()

    let webView: WKWebView

    var mood = MascotView.Mood.calm {
        didSet { if mood != oldValue { sendState() } }
    }

    private override init() {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        // Mimo obrazovku by systém stránku uspal a plyš by se dopékal až před očima.
        configuration.preferences.inactiveSchedulingPolicy = .none
        webView = WKWebView(
            frame: CGRect(x: 0, y: 0, width: MascotView.canvas, height: MascotView.canvas),
            configuration: configuration
        )
        super.init()
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.scrollView.backgroundColor = .clear
        webView.scrollView.isScrollEnabled = false
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        webView.allowsLinkPreview = false
        webView.isAccessibilityElement = false
        webView.accessibilityElementsHidden = true
        webView.navigationDelegate = self
        load()
    }

    /// Připraví květinu předem, aby se při otevření chatu nečekalo.
    static func preload() { _ = shared }

    private func load() {
        guard let url = Bundle.main.url(forResource: "Mascot", withExtension: "html"),
              let html = try? String(contentsOf: url, encoding: .utf8) else {
            assertionFailure("Chybí Mascot.html")
            return
        }
        webView.loadHTMLString(html, baseURL: nil)
    }

    private func sendState() {
        webView.evaluateJavaScript("window.setMascot?.({ state: '\(mood.rawValue)' })")
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        sendState()
    }

    /// Systém může stránku na pozadí zabít.
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        load()
    }
}
