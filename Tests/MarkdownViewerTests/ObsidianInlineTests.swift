import Foundation
import Testing
@testable import MarkdownViewerLib

@MainActor
@Suite("Obsidian - Inline syntax")
struct ObsidianInlineTests {
    // MARK: Highlights

    @Test func highlights() async throws {
        let page = try await RenderedPage("a ==**bold** and `x == y`== b, ==two==, ==a ` b==.\n")
        #expect(try await page.texts("mark") == ["bold and x == y", "two", "a ` b"])
        #expect(try await page.count("mark strong") == 1)
        #expect(try await page.count("mark code") == 1)
    }

    @Test(arguments: ["if x==1 and y==2 then", "a == b == c", "`==code==`", "====", "==open", "`x`==`1` and `y`==`2`", "==a `b== c`"])
    func comparisonsAreNotHighlights(markdown: String) async throws {
        let page = try await RenderedPage(markdown + "\n")
        #expect(try await page.count("mark") == 0)
        #expect(try await page.text("p") == markdown.replacingOccurrences(of: "`", with: ""))
    }

    // MARK: Comments

    @Test func inlineCommentHidden() async throws {
        let page = try await RenderedPage("before %%secret%% after\n\n%%lead%% shown\n")
        #expect(try await page.texts("p") == ["before  after", "shown"])
    }

    private static let blockComments = [
        "# A\n\n%%\n## Hidden\n\n```json\n# x\n```\n%%\n\n# B\n",
        "# A\n\ntext\n%%\n# Hidden\n%%\n# B\n",
        "# A\n\n%% one line %%\n# B\n",
        "> # A\n> %%\n> # Hidden\n> %%\n\n# B\n",
        "# A\n\n```\n%%\n```\n\n# B\n\n%%\n# Hidden\n%%\n",
    ]

    @Test(arguments: blockComments)
    func blockCommentHidden(markdown: String) async throws {
        let page = try await RenderedPage(markdown)
        let headings = try await page.texts(":is(h1, h2)")
        #expect(headings == ["A", "B"])
        #expect(TOCEntry.parse(from: markdown).map(\.title) == headings)
    }

    @Test(arguments: ["# A\n\n%%time\n\n# B\n", "# A\n\n> %%\n> q\n\n# B\n\n%%\n", "# A\n\n100%% or 50%% x\n\n# B\n"])
    func unclosedCommentHidesNothing(markdown: String) async throws {
        let page = try await RenderedPage(markdown)
        #expect(try await page.texts("h1") == ["A", "B"])
        #expect(TOCEntry.parse(from: markdown).map(\.title) == ["A", "B"])
        #expect(try await page.eval("document.getElementById('content').textContent.includes('%%')") as? Bool == true)
    }

    // MARK: Footnotes

    @Test func footnotes() async throws {
        let page = try await RenderedPage("""
            One[^b] two[^A], again[^b], inline^[an *aside*].

            [^a]: note
            [^b]: First **bold**
              more

              - item

            After.

            """)
        #expect(try await page.texts("sup.mv-fnref") == ["1", "2", "1", "3"])
        #expect(try await page.count(".mv-footnotes > ol > li") == 3)
        #expect(try await page.text(".mv-footnotes li:nth-child(1) strong") == "bold")
        #expect(try await page.text(".mv-footnotes li:nth-child(1) li") == "item")
        #expect(try await page.text(".mv-footnotes li:nth-child(2) p") == "note ↩")
        #expect(try await page.text(".mv-footnotes li:nth-child(3) em") == "aside")
        #expect(try await page.count("p > a[href='note']") == 0)
        #expect(try await page.texts("> p").last == "After.")
        let resolves = try await page.eval("""
            Array.from(document.querySelectorAll('.mv-fnref a, .mv-fnback'))
                .every(function(a) { return document.getElementById(a.getAttribute('href').slice(1)); })
            """) as? Bool
        #expect(resolves == true)
    }

    @Test func footnoteEdges() async throws {
        let page = try await RenderedPage("x[^missing] `[^u]`\n\n[^u]: unused text\n\n[^loop]: see[^loop]\n")
        #expect(try await page.text("> p") == "x[^missing] [^u]")
        let notes = try await page.text(".mv-footnotes") ?? ""
        #expect(notes.contains("unused text"))
        #expect(try await page.count(".mv-footnotes > ol > li") == 2)
    }

    // MARK: Tasks

    @Test func customTasks() async throws {
        let page = try await RenderedPage("- [/] half *way*\n- [-] no\n- [x] done\n- [ ] open\n- [<] esc\n- [ab] text\n- [/](u) link\n")
        #expect(try await page.texts(".mv-task") == ["/", "-", "<"])
        #expect(try await page.texts("li").first == "/ half way")
        #expect(try await page.count("li input") == 2)
        #expect(try await page.texts("li")[5] == "[ab] text")
        #expect(try await page.count("li a[href='u']") == 1)
    }

    // MARK: Block IDs

    @Test func blockIDsBecomeAnchors() async throws {
        let page = try await RenderedPage("para ^abc123\n\n- item ^my-id\n\n> q\n\n^quote1\n\n[go](#^abc123)\n")
        #expect(try await page.texts("> p").first == "para")
        #expect(try await page.text("li") == "item")
        #expect(try await page.eval("document.getElementById('content').textContent.includes('quote1')") as? Bool == false)
        for id in ["^abc123", "^my-id", "^quote1"] {
            #expect(try await page.eval("!!document.getElementById('\(id)')") as? Bool == true)
        }
    }

    @Test(arguments: ["r ^2", "x ^10", "e ^n", "a ^abc in the middle", "a^abc", "`x ^abc`"])
    func exponentsStay(markdown: String) async throws {
        let page = try await RenderedPage(markdown + "\n")
        #expect(try await page.text("p") == markdown.replacingOccurrences(of: "`", with: ""))
    }

    // MARK: Images

    @Test func imageSizes() async throws {
        let png = "data:image/gif;base64,R0lGODlhAQABAAAAACw="
        let page = try await RenderedPage("![Alt|120](\(png)) ![B|100x145](\(png)) ![a|b](\(png))\n\n| i |\n|---|\n| ![T\\|50](\(png)) |\n")
        let found = try await page.eval("""
            Array.from(document.querySelectorAll('#content img'))
                .map(function(i) { return [i.alt, i.getAttribute('width'), i.getAttribute('height')].join(','); }).join(' ')
            """) as? String
        #expect(found == "Alt,120, B,100,145 a|b,, T,50,")
    }

    // MARK: Safety and copying

    @Test func outputIsSanitized() async throws {
        let page = try await RenderedPage("==<img src=x onerror=alert(1)>== ^[<script>alert(1)</script>]\n\nx[^\"><b>]\n\n[^\"><b>]: <img src=x onerror=alert(1)>\n")
        #expect(try await page.count("script") == 0)
        #expect(try await page.count("[onerror]") == 0)
    }

    @Test func docsCopyKeepsMeaning() async throws {
        let page = try await RenderedPage("- [/] half ==hi==\n")
        _ = try await page.eval("void (window.postToHandler = function(name, body) { window.posted = body; })")
        _ = try await page.eval("copyForGoogleDocs()")
        let html = try await page.eval("window.posted") as? String ?? ""
        #expect(html.contains("[/]"))
        #expect(html.range(of: "<span style=\"background-color:[^\"]+\">hi</span>", options: .regularExpression) != nil)
    }

    @Test func rawCodeIsLeftAlone() async throws {
        let page = try await RenderedPage("Use <code>%%x%% ==y== ^[z]</code> here\n\n[^1]:\n")
        #expect(try await page.text("code") == "%%x%% ==y== ^[z]")
        #expect(try await page.count(".mv-footnotes") == 0)
    }

    // Measured against marked alone: in the WebKit of macOS 15 marked itself
    // needs seconds for thousands of paragraphs.
    @Test(arguments: ["a ==b %%c [^d ^[e\\n\\n", "==a ", "==a `b` ", "a %%b ", "[^a ", "^[a ", "%%a\\n\\n", "[^a]: b\\n"])
    func repeatedMarkersParseQuickly(unit: String) async throws {
        let page = try await RenderedPage("x\n")
        let times = try await page.eval("""
            (function() {
                var text = '\(unit)'.repeat(5001), plain = new marked.Marked();
                function time(parse) {
                    var start = performance.now();
                    parse(text);
                    return performance.now() - start;
                }
                return [time(function(t) { plain.parse(t); }), time(MVObsidian.toHTML)];
            })()
            """) as? [Double] ?? []
        try #require(times.count == 2)
        #expect(times[1] < 3000 + 2 * times[0], "marked alone took \(times[0]) ms")
    }
}
