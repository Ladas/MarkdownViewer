import AppKit
import WebKit
@testable import MarkdownViewerLib

/// Renders Markdown through the real template in an offscreen web view so
/// tests can inspect the resulting DOM.
@MainActor
final class RenderedPage {
    struct Timeout: Error { let condition: String }

    let webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 900, height: 700))

    convenience init(_ markdown: String) async throws {
        try await self.init(html: HTMLRenderer.render(markdown: markdown))
        try await wait(for: """
            !!document.getElementById('content') &&
            (document.getElementById('content').children.length > 0 ||
             document.body.hasAttribute('data-mv-empty'))
            """)
    }

    /// Loads a complete page in dark mode, as the dark-only themes do.
    static func dark(html: String) async throws -> RenderedPage {
        try await RenderedPage(html: html, appearance: NSAppearance(named: .darkAqua))
    }

    private init(html: String, appearance: NSAppearance? = nil) async throws {
        if let appearance { webView.appearance = appearance }
        webView.loadHTMLString(html, baseURL: nil)
        try await wait(for: "document.readyState === 'complete' && document.body.childNodes.length > 0")
    }

    /// Evaluates a JavaScript expression, awaiting it if it is a promise.
    func eval(_ expression: String) async throws -> Any? {
        try await webView.callAsyncJavaScript(
            "return (\(expression));", arguments: [:], in: nil, contentWorld: .page)
    }

    func wait(for condition: String) async throws {
        for _ in 0..<200 {
            if (try? await eval(condition)) as? Bool == true { return }
            try await Task.sleep(nanoseconds: 50_000_000)
        }
        throw Timeout(condition: condition)
    }

    /// Trimmed text of the first element matching the selector, or nil.
    func text(_ selector: String) async throws -> String? {
        try await texts(selector).first
    }

    func texts(_ selector: String) async throws -> [String] {
        try await webView.callAsyncJavaScript(
            """
            return Array.from(document.querySelectorAll('#content ' + selector))
                .map(function(e) { return e.textContent.trim(); });
            """,
            arguments: ["selector": selector], in: nil, contentWorld: .page) as? [String] ?? []
    }

    func count(_ selector: String) async throws -> Int {
        try await texts(selector).count
    }
}
