import Foundation
import Testing
@testable import MarkdownViewerLib

@MainActor
@Suite("Obsidian - Masthead")
struct MastheadTests {
    private func value(_ key: String) -> String {
        ".mv-masthead tr[data-key=\"\(key)\"] .mv-value"
    }

    @Test func rendersRowsInOrder() async throws {
        let page = try await RenderedPage("---\ntype: entity\ncreated: 2026-04-25\nv: 1.10\n---\n\n# Kronk\n")
        let keys = try await page.texts(".mv-masthead .mv-key")
        let version = try await page.text(value("v"))
        let created = try await page.text(value("created"))
        let phantom = try await page.count("h2, #content hr")
        #expect(keys == ["type", "created", "v"])
        #expect(version == "1.10")
        #expect(created == "2026-04-25")
        #expect(phantom == 0)
    }

    @Test func tagsArePills() async throws {
        let list = try await RenderedPage("---\ntags: [tool, go]\n---\n\n# A\n")
        let string = try await RenderedPage("---\ntags: tool, go\n---\n\n# A\n")
        let fromList = try await list.texts(".mv-tag")
        let fromString = try await string.texts(".mv-tag")
        #expect(fromList == ["tool", "go"])
        #expect(fromString == ["tool", "go"])
    }

    @Test func listsAndNested() async throws {
        let page = try await RenderedPage("---\nsources: [a.md, b.md]\nup: [[x]]\nm: {a: 1}\nempty:\n---\n\n# A\n")
        let sources = try await page.text(value("sources"))
        let up = try await page.text(value("up"))
        let map = try await page.text(value("m"))
        let empty = try await page.text(value("empty"))
        #expect(sources == "a.md, b.md")
        #expect(up == "[[x]]")
        #expect(map == "a: 1")
        #expect(empty == "")
    }

    @Test func titleMatchingH1IsHidden() async throws {
        let page = try await RenderedPage("---\ntitle: Kronk\ntype: x\n---\n\n# Kronk\n")
        let keys = try await page.texts(".mv-masthead .mv-key")
        let titles = try await page.count(".mv-title")
        #expect(keys == ["type"])
        #expect(titles == 0)
    }

    @Test func titleWithoutH1IsShown() async throws {
        let page = try await RenderedPage("---\ntitle: Kronk\ntype: x\n---\n\ntext\n")
        let title = try await page.text(".mv-title")
        let keys = try await page.texts(".mv-masthead .mv-key")
        let headings = try await page.count("h1")
        let first = try await page.eval("document.getElementById('content').firstElementChild.className") as? String
        #expect(title == "Kronk")
        #expect(keys == ["type"])
        #expect(headings == 0)
        #expect(first == "mv-title")
    }

    @Test func differentTitleIsRow() async throws {
        let page = try await RenderedPage("---\ntitle: A\n---\n\n# B\n")
        let title = try await page.text(value("title"))
        let big = try await page.count(".mv-title")
        #expect(title == "A")
        #expect(big == 0)
    }

    @Test func onlyMatchingTitleLeavesNoTable() async throws {
        let page = try await RenderedPage("---\ntitle: A\n---\n\n# A\n")
        let children = try await page.eval("document.getElementById('content').children.length") as? Int
        #expect(children == 1)
    }

    @Test func invalidYAMLIsShownRaw() async throws {
        let page = try await RenderedPage("---\nt: @foo\n---\n\n# A\n")
        let raw = try await page.text(".mv-frontmatter-raw")
        let heading = try await page.text("h1")
        #expect(raw == "t: @foo")
        #expect(heading == "A")
    }

    @Test func emptyFrontmatter() async throws {
        let page = try await RenderedPage("---\n---\n\n# A\n")
        let children = try await page.eval("document.getElementById('content').children.length") as? Int
        let heading = try await page.text("h1")
        #expect(children == 1)
        #expect(heading == "A")
    }

    @Test func crlfBomAndLeadingBlankLine() async throws {
        let page = try await RenderedPage("\u{FEFF}---\r\n\r\ntype: x\r\n---\r\n\r\n# A\r\n")
        let type = try await page.text(value("type"))
        #expect(type == "x")
    }

    @Test(arguments: ["---\n\nprose\n\n---\n\nmore\n", "---\n# T\n\n---\n"])
    func horizontalRuleDocumentUntouched(markdown: String) async throws {
        let page = try await RenderedPage(markdown)
        let rules = try await page.count("hr")
        let masthead = try await page.count(".mv-masthead, #content .mv-frontmatter-raw")
        #expect(rules == 2)
        #expect(masthead == 0)
    }

    @Test func valuesAreInert() async throws {
        let page = try await RenderedPage("""
            ---
            a: "<img src=x onerror=alert(1)>"
            b: "javascript:alert(1)"
            c: https://example.com
            ---

            # A
            """)
        let images = try await page.count("img")
        let links = try await page.texts(".mv-masthead a")
        #expect(images == 0)
        #expect(links == ["https://example.com"])
    }

    @Test func aliasBombIsCapped() async throws {
        var yaml = "a0: &a0 [x, x]\n"
        for i in 1..<26 { yaml += "a\(i): &a\(i) [*a\(i - 1), *a\(i - 1)]\n" }
        let page = try await RenderedPage("---\n\(yaml)---\n\n# A\n")
        let lengths = try await page.texts(".mv-value").map(\.count)
        #expect(lengths.count == 26)
        #expect(lengths.allSatisfy { $0 <= 2001 })
    }

    @Test func longValueIsCapped() async throws {
        let long = String(repeating: "word ", count: 1000)
        let page = try await RenderedPage("---\nl: [\(long), \(long)]\n---\n\n# A\n")
        let text = try await page.text(value("l")) ?? ""
        #expect(text.count == 2001)
        #expect(text.hasSuffix("…"))
    }
}

@MainActor
@Suite("Obsidian - Contents and Frontmatter")
struct TOCFrontmatterTests {
    private let withComment = "---\ntype: x\n# note\n---\n# A\n## B"

    @Test func yamlCommentIsNotAHeading() {
        let entries = TOCEntry.parse(from: withComment)
        #expect(entries.map(\.title) == ["A", "B"])
        #expect(entries.map(\.id) == [0, 1])
    }

    @Test func crlfFrontmatter() {
        let text = "\u{FEFF}" + withComment.replacingOccurrences(of: "\n", with: "\r\n")
        #expect(TOCEntry.parse(from: text).map(\.title) == ["A", "B"])
    }

    @Test(arguments: ["---\n# A\n\n---\n# B", "---\n\nprose\n\n# A\n\n---\n# B", "---\ntype: x\n# A\n# B"])
    func horizontalRuleKeepsHeadings(markdown: String) {
        #expect(TOCEntry.parse(from: markdown).map(\.title) == ["A", "B"])
    }

    @Test func indexesMatchDOM() async throws {
        let page = try await RenderedPage(withComment)
        let headings = try await page.texts(":is(h1, h2, h3, h4, h5, h6)")
        #expect(headings == TOCEntry.parse(from: withComment).map(\.title))
    }
}

@MainActor
@Suite("Obsidian - Callouts")
struct CalloutTests {
    @Test func basicCallout() async throws {
        let page = try await RenderedPage("> [!warning] Careful\n> body **bold**\n")
        let title = try await page.text(".callout[data-callout=warning] > .callout-title .callout-title-text")
        let body = try await page.text(".callout-content")
        let bold = try await page.count(".callout-content strong")
        let quotes = try await page.count("blockquote")
        #expect(title == "Careful")
        #expect(body == "body bold")
        #expect(bold == 1)
        #expect(quotes == 0)
    }

    @Test func aliasesAndCase() async throws {
        let types = [
            "note": "note", "abstract": "abstract", "summary": "abstract", "tldr": "abstract",
            "info": "info", "todo": "todo", "tip": "tip", "hint": "tip", "important": "tip",
            "success": "success", "check": "success", "done": "success",
            "question": "question", "help": "question", "faq": "question",
            "warning": "warning", "caution": "warning", "attention": "warning",
            "failure": "failure", "fail": "failure", "missing": "failure",
            "danger": "danger", "error": "danger", "bug": "bug", "example": "example",
            "quote": "quote", "cite": "quote", "WARNING": "warning"
        ].sorted { $0.key < $1.key }
        let page = try await RenderedPage(types.map { "> [!\($0.key)]\n> x\n" }.joined(separator: "\n"))
        let rendered = try await page.eval("""
            Array.from(document.querySelectorAll('.callout')).map(function(c) { return c.dataset.callout; })
            """) as? [String]
        #expect(rendered == types.map(\.value))
    }

    @Test func defaultAndUnknownTitle() async throws {
        let page = try await RenderedPage("> [!fixme]\n> x\n")
        let title = try await page.text(".callout[data-callout=note] .callout-title-text")
        #expect(title == "Fixme")
    }

    @Test func titleInlineMarkdown() async throws {
        let page = try await RenderedPage("> [!tip] Use **this**\n")
        let title = try await page.text(".callout-title-text")
        let bold = try await page.text(".callout-title-text strong")
        let bodies = try await page.count(".callout-content")
        #expect(title == "Use this")
        #expect(bold == "this")
        #expect(bodies == 0)
    }

    @Test func folding() async throws {
        let page = try await RenderedPage("> [!faq]- A\n> x\n\ntext\n\n> [!faq]+ B\n> y\n\ntext\n\n> [!faq] C\n> z\n")
        let states = try await page.eval("""
            Array.from(document.querySelectorAll('.callout')).map(function(c) {
                return c.tagName + ':' + !!c.open + ':' + c.firstElementChild.tagName;
            })
            """) as? [String]
        #expect(states == ["DETAILS:false:SUMMARY", "DETAILS:true:SUMMARY", "DIV:false:DIV"])
    }

    @Test func nested() async throws {
        let page = try await RenderedPage("> [!question] A\n> > [!todo] B\n> > inner\n")
        let outer = try await page.text(".callout[data-callout=question] > .callout-title")
        let inner = try await page.text(".callout .callout-content .callout[data-callout=todo] .callout-content")
        #expect(outer == "A")
        #expect(inner == "inner")
    }

    @Test func blockContentKept() async throws {
        let page = try await RenderedPage("> [!note] T\n> - a\n> - b\n>\n> ```swift\n> let x = 1\n> ```\n")
        let items = try await page.texts(".callout-content li")
        let code = try await page.text(".callout-content pre")
        #expect(items == ["a", "b"])
        #expect(code == "let x = 1")
    }

    @Test func ordinaryQuotesAndCodeUntouched() async throws {
        let page = try await RenderedPage("> plain\n\n```\n> [!note]\n```\n\n> see [!note] here\n")
        let quotes = try await page.count("blockquote")
        let callouts = try await page.count(".callout")
        #expect(quotes == 2)
        #expect(callouts == 0)
    }

    @Test func diagramsGetCopyButtons() async throws {
        let page = try await RenderedPage("```mermaid\ngraph TD; A-->B\n```\n")
        try await page.wait(for: "!!document.querySelector('.mermaid-container .mermaid-copy-btn')")
    }

    @Test func mermaidInFoldedCallout() async throws {
        let page = try await RenderedPage("> [!note]- D\n> ```mermaid\n> graph TD; A-->B\n> ```\n")
        try await page.wait(for: """
            !!document.querySelector('.callout svg') && !document.querySelector('details.callout').open
            """)
        let size = try await page.eval("""
            (function() {
                document.querySelector('details.callout').open = true;
                var svg = document.querySelector('.callout svg').getBoundingClientRect();
                var label = document.querySelector('.callout svg .nodeLabel').getBoundingClientRect();
                return [svg.width, svg.height, label.width];
            })()
            """) as? [Double] ?? []
        #expect(size.count == 3)
        #expect(size.allSatisfy { $0 > 5 })
        #expect(size.prefix(2).allSatisfy { $0 > 20 })
    }
}

@MainActor
@Suite("Obsidian - Navigation into folded callouts")
struct FoldedNavigationTests {
    private func openStates(_ page: RenderedPage) async throws -> [Bool]? {
        try await page.eval("""
            Array.from(document.querySelectorAll('details.callout')).map(function(c) { return c.open; })
            """) as? [Bool]
    }

    @Test func searchOpensOnlyTheCurrentMatch() async throws {
        let page = try await RenderedPage("> [!note]- A\n> needle\n\ntext\n\n> [!note]- B\n> needle\n")
        _ = try await page.eval("performSearch('needle')")
        let afterSearch = try await openStates(page)
        _ = try await page.eval("navigateSearch('next')")
        let afterNext = try await openStates(page)
        #expect(afterSearch == [true, false])
        #expect(afterNext == [true, true])
    }

    @Test func matchInTitleLeavesCalloutClosed() async throws {
        let page = try await RenderedPage("> [!note]- needle\n> body\n")
        _ = try await page.eval("performSearch('needle')")
        let states = try await openStates(page)
        #expect(states == [false])
    }

    @Test func contentsClickOpens() async throws {
        let page = try await RenderedPage("> [!note]- A\n> ## Inside\n")
        _ = try await page.eval("scrollToHeading(0)")
        let states = try await openStates(page)
        #expect(states == [true])
    }

    @Test func anchorLinkOpens() async throws {
        let page = try await RenderedPage("[go](#inside)\n\n> [!note]- A\n> ## Inside\n")
        _ = try await page.eval("document.querySelector('#content a').click()")
        let states = try await openStates(page)
        #expect(states == [true])
    }
}

@MainActor
@Suite("Obsidian - Copy and export")
struct ObsidianExportTests {
    private let table = "| H | I |\n|---|---|\n| a | b |\n| c | d |\n"

    /// HTML the Google Docs copy would put on the clipboard.
    private func docsHTML(_ page: RenderedPage) async throws -> String {
        _ = try await page.eval("void (window.postToHandler = function(name, body) { window.posted = body; })")
        _ = try await page.eval("copyForGoogleDocs()")
        return try await page.eval("window.posted") as? String ?? ""
    }

    @Test func exportExpandsFolded() async throws {
        let page = try await RenderedPage("> [!note]- T\n> hidden body\n")
        let html = try await page.eval("buildStandaloneHTML('light')") as? String ?? ""
        let article = html.components(separatedBy: "<article").last ?? ""
        let liveOpen = try await page.eval("document.querySelector('details').open") as? Bool
        #expect(article.range(of: "<details[^>]* open", options: .regularExpression) != nil)
        #expect(article.contains("hidden body"))
        #expect(!article.contains("callout-icon"))
        #expect(liveOpen == false)
    }

    @Test func exportKeepsMastheadUnboxed() async throws {
        let page = try await RenderedPage("---\ntype: x\n---\n\n\(table)")
        let html = try await page.eval("buildStandaloneHTML('light')") as? String ?? ""
        #expect(html.contains("<table class=\"mv-masthead\"><tbody>"))
        #expect(html.contains("<td class=\"mv-value\">x</td>"))
    }

    @Test func docsCopyFlattensCallouts() async throws {
        let page = try await RenderedPage("> [!warning]- Careful\n> body\n>\n> > [!tip] Inner\n> > deep\n")
        let html = try await docsHTML(page)
        #expect(html.components(separatedBy: "<blockquote").count == 3)
        #expect(html.range(of: "<b><font color=\"#[0-9a-f]{6}\">Careful</font></b>", options: .regularExpression) != nil)
        #expect(html.contains(">Inner</font></b>"))
        #expect(html.contains("deep"))
        #expect(!html.contains("<details"))
        #expect(!html.contains("<summary"))
    }

    @Test func docsCopySeparatesTags() async throws {
        let page = try await RenderedPage("---\ntags: [tool, go]\n---\n\n# A\n")
        let html = try await docsHTML(page)
        #expect(html.contains(">tool, go</td>"))
    }

    @Test func docsCopyColoursIgnoreMasthead() async throws {
        let theme = "#content th { background: rgb(1,2,3); color: rgb(4,5,6); } "
            + "#content table:not(.mv-masthead) td { border: 1px solid rgb(7,8,9); } "
            + "#content table:not(.mv-masthead) tr:nth-child(2n) td { background: rgb(10,11,12); }"
        var tables: [String] = []
        for frontmatter in ["", "---\ntype: x\n---\n\n"] {
            let page = try await RenderedPage(frontmatter + table)
            _ = try await page.eval("setThemeCSS('\(theme)')")
            let html = try await docsHTML(page)
            tables.append(html.components(separatedBy: "<table").last ?? "")
        }
        #expect(tables[0].contains("rgb(7, 8, 9)") || tables[0].contains("#070809"))
        #expect(tables[0] == tables[1])
    }

    @Test func foldedMermaidExportsLikeAnOpenOne() async throws {
        var images: [String] = []
        for fold in ["+", "-"] {
            let page = try await RenderedPage("> [!note]\(fold) D\n> ```mermaid\n> graph TD; A-->B\n> ```\n")
            try await page.wait(for: """
                !!document.querySelector('.callout svg') && document.querySelector('details').open === \(fold == "+")
                """)
            // The exact rendered pixels depend on Mermaid's generated ids, so compare sizes.
            _ = try await page.eval("""
                void (window.sizes = [], window.realToPng = svgToPngDataUrl,
                    window.svgToPngDataUrl = function(svg) {
                        var box = svg.getBoundingClientRect();
                        window.sizes.push(Math.round(box.width) + 'x' + Math.round(box.height));
                        return window.realToPng(svg);
                    })
                """)
            let html = try await docsHTML(page)
            #expect(html.contains("src=\"data:image/png"))
            images.append((try await page.eval("window.sizes") as? [String] ?? []).joined())
            let stillOpen = try await page.eval("document.querySelector('details').open") as? Bool
            #expect(stillOpen == (fold == "+"))
        }
        #expect(images[0] == images[1])
        #expect(!images[0].hasPrefix("0x"))
    }
}

@MainActor
@Suite("Obsidian - Review regressions")
struct ObsidianRegressionTests {
    /// Contents entries must match the headings in the page, by position.
    @Test(arguments: [
        // Opens with a horizontal rule; the prose merely contains "Word:".
        "---\n# My Title\n\nSummary: this is prose\n\n---\n\n# B\n",
        "---\n\nNote: this is prose.\n\nMore **prose** here.\n\n## Sub\n\n---\nend\n",
        "---\nSummary: prose\n\n## Sub\n\n---\nend\n"
    ])
    func proseAfterRuleIsNotFrontmatter(markdown: String) async throws {
        let page = try await RenderedPage(markdown)
        let masthead = try await page.count(":is(.mv-masthead, .mv-frontmatter-raw)")
        let headings = try await page.texts(":is(h1, h2, h3)")
        #expect(masthead == 0)
        #expect(!headings.isEmpty)
        #expect(headings == TOCEntry.parse(from: markdown).map(\.title))
    }

    @Test func realFrontmatterShapesStillRecognised() async throws {
        let page = try await RenderedPage("""
            ---
              # indented comment
            type: x
            # comment
            list:
            - a
            - b
            flow: [
              c
              ]
            text: |
              Free prose here.

              # not a heading
            last: y
            ---

            # A
            """)
        let keys = try await page.texts(".mv-key")
        let headings = try await page.texts(":is(h1, h2)")
        #expect(keys == ["type", "list", "flow", "text", "last"])
        #expect(headings == ["A"])
    }

    @Test func contentsMatchHeadingsInsideQuotes() async throws {
        let markdown = "# A\n\n> [!note]- N\n> ## Inside\n>\n> ```\n> # code\n\n> > ### Deep\n\n```\n> # code\n```\n\n# B\n"
        let page = try await RenderedPage(markdown)
        let headings = try await page.texts(":is(h1, h2, h3)")
        #expect(headings == ["A", "Inside", "Deep", "B"])
        #expect(TOCEntry.parse(from: markdown).map(\.title) == headings)
    }

    @Test func manyLongTagsAreCapped() async throws {
        let long = String(repeating: "t", count: 1900)
        let aliases = Array(repeating: "*a", count: 2000).joined(separator: ",")
        let page = try await RenderedPage("---\na: &a \(long)\ntags: [\(aliases)]\n---\n\n# A\n")
        let length = try await page.text(".mv-masthead")?.count ?? 0
        #expect(length > 1900)
        #expect(length < 110_000)
    }

    @Test func longKeyDoesNotWidenPage() async throws {
        let key = String(repeating: "k", count: 900)
        let page = try await RenderedPage("---\n\(key): value\n---\n\n# A\n")
        let width = try await page.eval("document.documentElement.scrollWidth") as? Int ?? 0
        let valueWidth = try await page.eval("document.querySelector('.mv-value').offsetWidth") as? Int ?? 0
        #expect(width <= 900)
        #expect(valueWidth > 200)
    }

    @Test func searchIgnoresDiagramButtons() async throws {
        let page = try await RenderedPage("```mermaid\ngraph TD; A-->B\n```\n\nplain copy\n")
        try await page.wait(for: "!!document.querySelector('.mermaid-copy-btn')")
        let result = try await page.eval("performSearch('copy').total") as? Int
        #expect(result == 1)
    }

    @Test func themeStripesSkipMasthead() async throws {
        let page = try await RenderedPage("---\na: 1\nb: 2\n---\n\n# A\n")
        _ = try await page.eval("setThemeCSS('.markdown-body table tr:nth-child(2n) td { background-color: red !important; }')")
        let color = try await page.eval("getComputedStyle(document.querySelectorAll('.mv-value')[1]).backgroundColor") as? String
        #expect(color == "rgba(0, 0, 0, 0)")
    }
}
