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
