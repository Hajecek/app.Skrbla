//
//  MascotView.swift
//  Skrbla
//
//  Plyšová květina do chatu. Látku umí jen webová verze knihovny bot-avatars,
//  proto ji kreslí WKWebView ze souboru Mascot.html (viz Tools/mascot).
//

import SwiftUI
import WebKit

/// Maskot Skrbly. Na ťuknutí vyskočí, při přemýšlení hopsá.
struct MascotView: UIViewRepresentable {
    /// Velikost květiny. Plátno je větší, aby se vešel i výskok.
    static let size: CGFloat = 220
    static let canvas: CGFloat = 340

    let isBusy: Bool

    func makeUIView(context: Context) -> Container {
        let container = Container()
        let web = MascotPage.shared.webView
        web.frame = container.bounds
        web.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        container.addSubview(web)
        return container
    }

    func updateUIView(_ container: Container, context: Context) {
        MascotPage.shared.isBusy = isBusy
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

    var isBusy = false {
        didSet { if isBusy != oldValue { sendState() } }
    }

    private override init() {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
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
        webView.evaluateJavaScript("window.setMascot?.({ state: '\(isBusy ? "working" : "default")' })")
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        sendState()
    }

    /// Systém může stránku na pozadí zabít.
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        load()
    }
}
