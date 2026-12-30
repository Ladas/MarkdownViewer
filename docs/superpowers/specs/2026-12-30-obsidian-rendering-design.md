# Obsidian Rendering: Masthead and Callouts

**Date:** 2026-12-30
**Status:** Approved

## Intent

Notes written for Obsidian should read properly in MarkdownViewer. Today the YAML
frontmatter renders as a horizontal rule followed by one large H2, and callouts
render as blockquotes with a literal `[!type]` in the text.

## Goals

- Render frontmatter as a masthead above the document.
- Render Obsidian callouts, including folding and nesting.
- Keep Contents navigation, search, copy and export working with both.

## Non-goals

- Wikilinks, embeds, `==highlights==`, custom callout CSS, Lucide icons.
- Editing properties, or making tags clickable.
- Frontmatter and callouts in the chat panel.

## Approaches

1. **Bundle js-yaml and transform in the page (chosen).** Handles all of YAML and
   lets marked parse callout bodies. Costs one more pinned vendor file (64 KB).
2. **Hand-written YAML subset in JS.** No new file, but block lists, multi-line
   strings and quoting become ours to maintain.
3. **Preprocess in Swift.** Easier to unit test, but needs a hand-written YAML
   parser and separate detection of callouts versus code blocks.

## Masthead

- Frontmatter counts only when the first line is `---`, a later line is `---`, and every
  unindented line between them is `key:`, a `- item`, a closing bracket or a `#` comment,
  starting with a key. A `#` line followed by a blank line is taken for a heading, not a
  comment. An empty block also counts. An optional BOM and CRLF line endings are accepted.
  Anything else renders as today, so a document that opens with a horizontal rule is left
  alone.
- Keys, values and tags share a length budget, so hostile YAML cannot stall the page.
- It is removed from the text before `marked.parse`.
- Parsed with js-yaml 5.6.2 (`js-yaml.umd.min.js`) using `FAILSAFE_SCHEMA`, so values
  display as written: `1.10` stays `1.10`, dates are not reformatted.
- Displayed as a small, muted two-column table in file order, always visible.
  - `tags`: pills.
  - Other lists: comma-separated.
  - Nested maps: compact YAML-like text.
  - Unquoted `[[x]]`, which YAML reads as a nested list: shown as `[[x]]`.
  - `http(s)` values: links.
  - Empty values: shown as an empty row.
- `title`:
  - Equal to the first H1 (trimmed): row hidden.
  - No H1 in the document: shown as the large title above the table, and not as a row.
    It is a styled `div`, not a heading, so Contents indexes stay aligned.
  - Different from the first H1: ordinary row.
- Empty frontmatter: no masthead.
- Invalid YAML, or YAML that is not a map: shown verbatim in a code block.

## Callouts

- A blockquote whose first line starts with `[!type]`, optionally followed by `+` or `-`
  and a title. Types are case-insensitive.
- Types and aliases, from the Obsidian help page:

| Type | Aliases |
|------|---------|
| note | |
| abstract | summary, tldr |
| info | |
| todo | |
| tip | hint, important |
| success | check, done |
| question | help, faq |
| warning | caution, attention |
| failure | fail, missing |
| danger | error |
| bug | |
| example | |
| quote | cite |

- Unknown types use the `note` style.
- Default title is the identifier as typed, in title case (`[!fixme]` gives "Fixme").
  Titles may contain inline Markdown.
- `+` and `-` make a `<details>` element, open or closed. Without either, the callout
  does not fold. Title-only callouts have no body.
- Icons use the bundled Font Awesome. Colours are defined for light and dark mode.

## Effects on existing features

- **Contents:** `TOCEntry.parse` skips frontmatter, because a YAML comment starting with
  `#` would otherwise be listed as a heading and shift every later entry. Headings inside
  quotes and callouts are listed, because entries are matched to the page by position.
- **Search:** going to a match inside a folded callout opens it.
- **Copy and HTML export:** folded callouts come out expanded. Icons are dropped, since
  the export already strips Font Awesome.
- **Google Docs copy:** callouts become blockquotes with a bold, coloured title. The
  masthead stays a table.

## Security

Masthead nodes are built with DOM APIs and `textContent`, never by concatenating HTML.
Callouts are transformed after DOMPurify has run. Links accept only `http` and `https`.
The CSP does not change.

## Build

Add js-yaml to `make deps`, `vendor-checksums.sha256` and `HTMLRenderer`.

## Testing

Swift Testing for the outline change and template composition. Rendering is checked by
loading rendered pages in an offscreen `WKWebView` and inspecting the DOM, with a new
fixture covering the cases above. A manual pass covers appearance in light and dark mode.

## Left to the builder

Exact colours, spacing, icon choices, function names and test layout.
