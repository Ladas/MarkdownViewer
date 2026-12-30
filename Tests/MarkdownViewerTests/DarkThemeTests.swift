import AppKit
import Testing
import WebKit
@testable import MarkdownViewerLib

@MainActor
@Suite("Dark themes")
struct DarkThemeTests {
    static let ids = ["codely", "graphite", "solarized-deep"]
    private let backgrounds = ["codely": "rgb(26, 34, 51)", "graphite": "rgb(36, 39, 46)", "solarized-deep": "rgb(6, 33, 43)"]
    private let nodes = ["codely": "rgb(43, 56, 82)", "graphite": "rgb(56, 61, 71)", "solarized-deep": "rgb(21, 60, 74)"]
    private let markdown = """
        ---
        tags: [a]
        ---

        # Title

        Text with a [link](https://example.com), `code` and ==mark==.

        > quote

        | H |
        |---|
        | 1 |
        | 2 |

        ```swift
        // comment
        let answer = "42"
        ```

        > [!bug] Bug
        > body

        > [!example] Example
        > body

        """

    private func theme(_ id: String) throws -> MermaidTheme {
        try #require(MermaidThemeManager.loadThemes().first { $0.id == id })
    }

    private func page(_ html: String, _ theme: MermaidTheme) async throws -> RenderedPage {
        let html = MarkdownWebView.injectTheme(into: html, mermaidJSON: theme.initJSON, css: theme.css)
        return try await RenderedPage.dark(html: html)
    }

    /// Lowest WCAG contrast of any visible text against what is painted behind it.
    private let worstContrast = """
        (function() {
            function rgba(c) { var p = c.match(/[\\d.]+/g).map(Number); return p.length < 4 ? p.concat(1) : p; }
            function over(a, b) { return [0, 1, 2].map(function(i) { return a[i] * a[3] + b[i] * (1 - a[3]); }).concat(1); }
            function lum(c) {
                var l = c.slice(0, 3).map(function(v) { v /= 255; return v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4); });
                return 0.2126 * l[0] + 0.7152 * l[1] + 0.0722 * l[2];
            }
            function behind(el) {
                var own = rgba(getComputedStyle(el).backgroundColor);
                if (own[3] === 1) return own;
                return over(own, el.parentElement ? behind(el.parentElement) : [255, 255, 255, 1]);
            }
            var worst = [99, ''];
            var walker = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT);
            while (walker.nextNode()) {
                var el = walker.currentNode.parentElement;
                if (!walker.currentNode.data.trim() || el.closest('script, style, svg, button')) continue;
                var back = behind(el), front = over(rgba(getComputedStyle(el).color), back);
                var a = lum(front), b = lum(back), ratio = (Math.max(a, b) + 0.05) / (Math.min(a, b) + 0.05);
                if (ratio < worst[0]) worst = [ratio, el.tagName + '.' + el.className + ' ' + walker.currentNode.data.trim().slice(0, 20)];
            }
            return worst;
        })()
        """

    @Test(arguments: ids)
    func readableAndNotBlack(id: String) async throws {
        let theme = try theme(id)
        #expect(theme.supportedAppearances == ["dark"])
        for html in [HTMLRenderer.render(markdown: markdown), SourceHighlighter.render(markdown),
                     SourceHighlighter.renderHTMLPreview(markdown),
                     GitHelper.diffToHTML("diff --git a/x b/x\n--- a/x\n+++ b/x\n@@ -1 +1 @@\n-old\n+new\n same")] {
            let page = try await page(html, theme)
            let worst = try #require(try await page.eval(worstContrast) as? [Any])
            #expect(try #require(worst[0] as? Double) >= 4.5, "\(worst[1])")
            let background = try await page.eval("getComputedStyle(document.body).backgroundColor") as? String
            #expect(background == backgrounds[id])
        }
    }

    @Test(arguments: ids)
    func exportKeepsBackground(id: String) async throws {
        let html = HTMLRenderer.render(markdown: markdown)
        let exported = try await page(html, theme(id)).eval("buildStandaloneHTML('dark')") as? String ?? ""
        let page = try await RenderedPage.dark(html: exported)
        let background = try await page.eval("getComputedStyle(document.body).backgroundColor") as? String
        #expect(background == backgrounds[id])
    }

    @Test(arguments: ids)
    func diagramsUseThePalette(id: String) async throws {
        let html = HTMLRenderer.render(markdown: "```mermaid\ngraph LR; A[One] --> B[Two]\n```\n")
        let page = try await page(html, theme(id))
        try await page.wait(for: "!!document.querySelector('.mermaid svg .node rect')")
        let fill = try await page.eval("getComputedStyle(document.querySelector('.mermaid .node rect')).fill") as? String
        #expect(fill == nodes[id])
    }
}
