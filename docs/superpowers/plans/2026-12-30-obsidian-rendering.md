# Obsidian Masthead and Callouts Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Render YAML frontmatter as a masthead and Obsidian callouts as styled, foldable blocks.

**Architecture:** A new `obsidian.js` resource holds the transforms and is inlined into `template.html` like the vendor scripts. Frontmatter is split off before `marked.parse`; the masthead and callouts are built with DOM APIs after DOMPurify has run. Swift changes are limited to resource loading and the Contents parser.

**Tech Stack:** Swift 5.9, WKWebView, marked 15.0.8, js-yaml 5.6.2, Swift Testing.

**Spec:** `docs/superpowers/specs/2026-12-30-obsidian-rendering-design.md`

## Global Constraints

- No Swift package dependencies. No network access at runtime. The CSP does not change.
- js-yaml is pinned to 5.6.2, file `dist/browser/js-yaml.umd.min.js`, SHA-256 `78115d4bf2f456a5acd5243364a1fa512e973080f5da2e699ff412c6e6a147e1`. It defines the global `jsyaml`.
- YAML is loaded with `{ schema: jsyaml.FAILSAFE_SCHEMA }`.
- User text reaches the DOM through `textContent` only. Links accept only `http` and `https`.
- Page JavaScript is ES5 style (`var`, `function`), matching `template.html`.
- Callout types, aliases and the unknown-type fallback are exactly those in the spec table.
- The chat panel is not touched.
- Commit messages follow the existing `feat:` / `fix:` / `test:` / `docs:` style. Do not push.

## Review Focus

1. A document that opens with a horizontal rule, then prose or a heading, then another rule: renders as today, nothing swallowed. (Tasks 1 and 2)
2. A Mermaid diagram inside a folded callout: has a real size once opened, because Mermaid cannot measure hidden text. (Task 3)
3. A masthead above a themed table: Google Docs copy still takes its colours from the document's table, not from the masthead. (Task 5)
4. Hostile YAML, meaning HTML in values, `javascript:` URLs and exponential aliases: shown as inert, length-capped text without hanging. (Task 1)
5. `> [!note]` inside a fenced code block, or an ordinary blockquote: left unchanged. (Task 3)

## Files

| File | Responsibility |
|------|----------------|
| Create `Sources/MarkdownViewerLib/Resources/obsidian.js` | All frontmatter, masthead and callout logic, exposed as `window.MVObsidian` |
| Modify `Sources/MarkdownViewerLib/Resources/template.html` | Placeholders, call sites, search, scroll, copy and export hooks |
| Modify `Sources/MarkdownViewerLib/Resources/style.css` | `.mv-masthead`, `.mv-title`, `.callout` styles, light and dark |
| Modify `Sources/MarkdownViewerLib/HTMLRenderer.swift` | Inline the two new scripts |
| Modify `Sources/MarkdownViewerLib/ContentView.swift` | `TOCEntry.parse` skips frontmatter |
| Modify `Makefile`, `vendor-checksums.sha256` | Fetch and verify js-yaml |
| Create `Tests/MarkdownViewerTests/RenderedPage.swift` | Offscreen `WKWebView` test helper |
| Create `Tests/MarkdownViewerTests/ObsidianRenderingTests.swift` | Rendering tests |
| Create `Tests/fixtures/obsidian.md` | Manual fixture |

**Running tests:** run `swift build --build-tests` once with the SDK flag the Makefile uses, or `make test` for everything. `make test` takes about 20 seconds, mostly compilation. For one suite, append `--filter <Suite>` to the Makefile's `swift test` command.

---

### Task 1: Masthead

**Files:** create `obsidian.js`, `RenderedPage.swift`, `ObsidianRenderingTests.swift`; modify `Makefile` (`deps`), `vendor-checksums.sha256`, `HTMLRenderer.swift`, `template.html`, `style.css`.

**Interfaces:**
- Produces, in JS:
  - `MVObsidian.splitFrontmatter(text) -> { yaml: string, body: string } | null`
  - `MVObsidian.renderMasthead(yaml, contentEl) -> void`, which prepends to `contentEl`
- Produces, in DOM: `table.mv-masthead` with one `tr[data-key]` per property and two `td` (`.mv-key`, `.mv-value`); `span.mv-tag` pills; `div.mv-title`; `pre.mv-frontmatter-raw`.
- Produces, in Swift tests: `@MainActor final class RenderedPage { init(_ markdown: String) async throws; func eval(_ js: String) async throws -> Any?; func text(_ selector: String) async throws -> String?; func count(_ selector: String) async throws -> Int }`. `init` polls at most every 50 ms, for up to 10 s, until `document.readyState` is `complete` and `#content` has children or `body` has `data-mv-empty`.

- [ ] **Step 1: Add js-yaml.** Add `JSYAML_VERSION = 5.6.2` and a `deps` download from `https://cdn.jsdelivr.net/npm/js-yaml@$(JSYAML_VERSION)/dist/browser/js-yaml.umd.min.js` to `$(VENDOR_DIR)/js-yaml.min.js`. Add `78115d4b…e147e1  js-yaml.min.js` (full hash above) to the checksum file. Run `make deps verify-deps`. Expected: `js-yaml.min.js: OK`.

- [ ] **Step 2: Write `RenderedPage` and the failing tests** in suite `MastheadTests` (`@MainActor`):

| Test | Markdown | Assertions |
|------|----------|------------|
| `rendersRowsInOrder` | `type: entity`, `created: 2026-04-25`, `v: 1.10`, then `# Kronk` | `tr[data-key]` order is type, created, v; the last value is `1.10`; no `h2`; no `hr` |
| `tagsArePills` | `tags: [tool, go]` | two `.mv-tag`, texts `tool` and `go` |
| `listsAndNested` | `sources: [a.md, b.md]`, `up: [[x]]`, `m: {a: 1}` | `a.md, b.md`; `[[x]]`; `a: 1` |
| `titleMatchingH1IsHidden` | `title: Kronk`, `type: x`, `# Kronk` | no `tr[data-key="title"]`; no `.mv-title` |
| `titleWithoutH1IsShown` | `title: Kronk`, body `text` | `.mv-title` is `Kronk`; no title row; no `h1` |
| `differentTitleIsRow` | `title: A`, `# B` | title row is `A`; no `.mv-title` |
| `onlyMatchingTitleLeavesNoTable` | `title: A`, `# A` | no `.mv-masthead` |
| `invalidYAMLIsShownRaw` | `t: @foo` | `.mv-frontmatter-raw` contains `t: @foo`; the body still renders |
| `emptyFrontmatter` | `---\n---\n\n# A` | no `.mv-masthead`; one `h1`; no `hr` |
| `crlfBomAndLeadingBlankLine` | BOM, CRLF endings, blank line after the opening `---`, `type: x` | type row is `x` |
| `horizontalRuleDocumentUntouched` | `---\n\nprose\n\n---\n\nmore`, and `---\n# T\n\n---` | two `hr` each; no `.mv-masthead`; no `.mv-frontmatter-raw` |
| `valuesAreInert` | `a: "<img src=x onerror=alert(1)>"`, `b: "javascript:alert(1)"`, `c: https://example.com` | no `img`; the only link inside the masthead is `c` |
| `aliasBombIsCapped` | 26 levels of `aN: &aN [*aN-1, *aN-1]` | page renders; each value is at most 2,001 characters |

- [ ] **Step 3: Run** the suite. Expected: failures on missing `.mv-masthead` and related elements.

- [ ] **Step 4: Implement.**
  - `HTMLRenderer`: load `vendor/js-yaml.min.js` and `obsidian.js` into `/* {{JSYAML_JS}} */` and `/* {{OBSIDIAN_JS}} */`, placed after the hljs script in the template. `compose()` keeps its signature.
  - `template.html`: when `splitFrontmatter` returns a value, parse its `body` with marked, then call `renderMasthead` after heading IDs and highlighting are done.
  - Frontmatter rule: strip one BOM; the opening and closing lines match `/^---[ \t]*$/`; the first line between them that is neither blank nor starts with `#` must match `/^[^\s:][^:]*:(\s|$)/`; a block of only blank lines is valid and empty; a block with only comments is not frontmatter.
  - Value formatting: scalars verbatim; lists joined with `, `; a list whose only item is a one-item list of a string becomes `[[x]]`; maps as `key: value` joined with `, `. Stop recursing at depth 5 and stop building output at 2,000 characters, then add `…`. The cap applies while building, not afterwards.
  - `tags` accepts a list or a comma- or space-separated string.
  - The first H1 is `contentEl.querySelector('h1')`, compared by trimmed `textContent`.
  - Style: muted 0.85em table with no zebra stripes or cell borders, overriding github-markdown-css; `.mv-title` looks like an H1.

- [ ] **Step 5: Run** `make test`. Expected: all pass.
- [ ] **Step 6: Commit** `feat: render YAML frontmatter as a masthead`.

---

### Task 2: Contents ignores frontmatter

**Files:** modify `ContentView.swift` (`TOCEntry.parse`); test in `ObsidianRenderingTests.swift`.

**Interfaces:** Produces `static func TOCEntry.bodyLines(of markdown: String) -> [String]`, applying the same frontmatter rule as Task 1. The signature of `parse(from:)` does not change.

- [ ] **Step 1: Write the failing tests** in suite `TOCFrontmatterTests`:
  - `yamlCommentIsNotAHeading`: `---\ntype: x\n# note\n---\n# A\n## B` gives titles `["A", "B"]` with ids `[0, 1]`.
  - `crlfFrontmatter`: the same input with CRLF and a BOM gives titles `["A", "B"]`.
  - `horizontalRuleKeepsHeadings`: `---\n# A\n\n---\n# B` gives `["A", "B"]`.
  - `indexesMatchDOM`: for the first input, the `h1`–`h6` texts in `RenderedPage` equal the parsed titles.
- [ ] **Step 2: Run.** Expected: `yamlCommentIsNotAHeading` fails with an extra `note` entry.
- [ ] **Step 3: Implement** `bodyLines` and use it in `parse`. Trim `\r` from lines before matching.
- [ ] **Step 4: Run** `make test`. Expected: all pass.
- [ ] **Step 5: Commit** `fix: keep Contents aligned when a file has frontmatter`.

---

### Task 3: Callouts

**Files:** modify `obsidian.js`, `template.html`, `style.css`; test in `ObsidianRenderingTests.swift`.

**Interfaces:**
- Produces, in JS: `MVObsidian.renderCallouts(contentEl) -> void` and `MVObsidian.closeFolded(contentEl) -> void`.
- Produces, in DOM: `.callout[data-callout="<canonical type>"]`, a `div`, or a `details` when foldable. Children are `.callout-title` (a `summary` in `details`), holding `i.callout-icon` and `span.callout-title-text`, then an optional `div.callout-content`. Callouts that start closed carry `data-start-closed`.

- [ ] **Step 1: Write the failing tests** in suite `CalloutTests`:

| Test | Markdown | Assertions |
|------|----------|------------|
| `basicCallout` | `> [!warning] Careful\n> body **bold**` | canonical type `warning`; title `Careful`; content has `strong`; no `blockquote` |
| `aliasesAndCase` | every alias in the spec, one in upper case | each maps to its canonical type |
| `defaultAndUnknownTitle` | `> [!fixme]\n> x` | type `note`; title `Fixme` |
| `titleInlineMarkdown` | `> [!tip] Use **this**` | title contains `strong`; no `.callout-content` |
| `folding` | `[!faq]-` and `[!faq]+` | both are `details`; the first ends closed, the second open |
| `nested` | `> [!question] A\n> > [!todo] B` | `.callout .callout[data-callout="todo"]` exists |
| `blockContentKept` | callout with a list and a fenced code block | `ul` and `pre` are inside `.callout-content` |
| `ordinaryQuotesAndCodeUntouched` | `> plain`, and a fence containing `> [!note]` | one `blockquote`; no `.callout` |
| `mermaidInFoldedCallout` | `[!note]-` containing a `graph TD; A-->B` fence | after rendering, the callout is closed; once opened, the `svg` is more than 20 px wide and high |

- [ ] **Step 2: Run.** Expected: failures on missing `.callout`.
- [ ] **Step 3: Implement.**
  - Header pattern, on the first text node of the blockquote's first `p`: `/^\[!([^\]\n]+)\]([+-]?)[ \t]*/`. The title is every node up to the first newline in a direct child text node, or the first `br`; the rest stays in the body. Move nodes, never re-parse HTML.
  - Process blockquotes innermost first, so nesting survives.
  - Call `renderCallouts` before the Mermaid step. Every `details` starts open. Call `closeFolded` straight away when the page has no Mermaid, otherwise when `mermaid.run()` settles, whether it succeeds or fails.
  - Icons: one Font Awesome solid icon per canonical type. Colours: one `--callout-color` per type, with a dark-mode set.
- [ ] **Step 4: Run** `make test`. Expected: all pass.
- [ ] **Step 5: Commit** `feat: render Obsidian callouts`.

---

### Task 4: Navigation into folded callouts

**Files:** modify `obsidian.js`, `template.html` (`performSearch`, `navigateSearch`, `scrollToHeading`, the `#` link click handler); test in `ObsidianRenderingTests.swift`.

**Interfaces:** Produces `MVObsidian.reveal(el) -> void`, which opens every `details` ancestor of `el`.

- [ ] **Step 1: Write the failing tests** in suite `FoldedNavigationTests`, each with a `[!note]-` callout:
  - `searchOpensOnlyTheCurrentMatch`: two folded callouts both contain `needle`. After `performSearch('needle')` only the first is open; after `navigateSearch('next')` the second is open too.
  - `contentsClickOpens`: a heading inside the callout; `scrollToHeading(0)` opens it.
  - `anchorLinkOpens`: clicking `[go](#inside)` opens the callout containing `## Inside`.
- [ ] **Step 2: Run.** Expected: callouts stay closed.
- [ ] **Step 3: Implement** by calling `reveal` before each `scrollIntoView`.
- [ ] **Step 4: Run** `make test`. Expected: all pass.
- [ ] **Step 5: Commit** `feat: open folded callouts when navigating to their content`.

---

### Task 5: Copy and export

**Files:** modify `obsidian.js`, `template.html` (`prepareCleanContent`, `copyForGoogleDocs`); test in `ObsidianRenderingTests.swift`.

**Interfaces:** Produces `MVObsidian.flattenForDocs(cloneEl, liveEl) -> void`. It turns callouts into `blockquote` with a first `p` of `<b><font color>` title, using the computed title colour from `liveEl`, and turns pills into `, `-separated text.

- [ ] **Step 1: Write the failing tests** in suite `ObsidianExportTests`. Replace `window.postToHandler` with a function that stores its arguments, then `await` the copy function through `callAsyncJavaScript`:
  - `exportExpandsFolded`: `buildStandaloneHTML('light')` on a `[!note]-` callout gives `<details` with `open`, the body text, and no `callout-icon`. The live callout is closed afterwards.
  - `docsCopyFlattensCallouts`: output has `blockquote`, the title inside `<b>`, and no `details` or `summary`.
  - `docsCopySeparatesTags`: `tags: [tool, go]` gives `tool, go`.
  - `docsCopyColoursIgnoreMasthead`: with a theme that sets `td` and `th` colours, the document table's HTML is identical with and without frontmatter.
  - `foldedMermaidExports`: a folded callout with a Mermaid diagram gives an `img` with a `data:image/png` source in the Google Docs output.
- [ ] **Step 2: Run.** Expected: all five fail or show the wrong content.
- [ ] **Step 3: Implement.**
  - In `prepareCleanContent`, open live `details` while SVGs are measured and restore them in `finally`. Set `open` on every `details` in the clone and remove `.callout-icon`.
  - Both `cs` colour samplers, and the `tr:nth-child(2n) td` lookup, skip elements inside `.mv-masthead` and `.callout`. Zebra striping counts rows without the masthead's.
  - Call `flattenForDocs` before `copyForGoogleDocs` strips classes.
- [ ] **Step 4: Run** `make test`. Expected: all pass.
- [ ] **Step 5: Commit** `feat: carry masthead and callouts through copy and export`.

---

### Task 6: Documentation and visual check

**Files:** create `Tests/fixtures/obsidian.md`; modify `README.md` (features, vendor list), `CLAUDE.md` (architecture tree, `make deps` row).

- [ ] **Step 1: Write the fixture** with every property kind from Task 1, all 13 callout types, folding, nesting, an unknown type, and a Mermaid diagram in a folded callout.
- [ ] **Step 2: Update** `README.md` and `CLAUDE.md`.
- [ ] **Step 3: Check the look.** Render the fixture through `HTMLRenderer` and take `WKWebView` snapshots in light and dark appearance. Check that text is readable, icons show and the masthead is muted. Do the same for one real wiki note, read-only.
- [ ] **Step 4: Run** `make test` and `make app`. Expected: tests pass and the app bundle builds. Do not install it.
- [ ] **Step 5: Commit** `docs: describe Obsidian rendering`.
