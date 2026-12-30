/// Colours of a built-in dark theme, from which its page and diagram styles
/// are derived. Values are CSS hex colours.
struct DarkPalette {
    /// Page background.
    let background: String
    /// Code blocks, table stripes and other raised areas.
    let surface: String
    /// Diagram nodes and table headers.
    let raised: String
    let border: String
    let text: String
    let muted: String
    let accent: String
    let red: String
    let green: String
    let yellow: String
    let magenta: String
    let cyan: String

    /// Based on https://github.com/CodelyTV/terminal-theme (MIT).
    static let codely = DarkPalette(
        background: "#1a2233", surface: "#232d42", raised: "#2b3852", border: "#46557a",
        text: "#ffffff", muted: "#b3bdd1", accent: "#8dc8f2",
        red: "#ff8f9a", green: "#5cf19e", yellow: "#fef878", magenta: "#f8add6", cyan: "#75f4f4")

    static let graphite = DarkPalette(
        background: "#24272e", surface: "#2d3139", raised: "#383d47", border: "#525966",
        text: "#e8eaee", muted: "#b0b6c1", accent: "#85bdff",
        red: "#ff9a94", green: "#9fdc9f", yellow: "#f0d080", magenta: "#dcb0f7", cyan: "#8adbde")

    /// Solarized Dark's hues on a darker background, with lighter text and accents.
    static let solarizedDeep = DarkPalette(
        background: "#06212b", surface: "#0d2e3a", raised: "#153c4a", border: "#2f5c6b",
        text: "#eee8d5", muted: "#a9babc", accent: "#74bdf2",
        red: "#ff938a", green: "#b9cc4f", yellow: "#e8c455", magenta: "#f4a3cd", cyan: "#62d2c7")

    func theme(id: String, name: String) -> MermaidTheme {
        MermaidTheme(id: id, name: name, initJSON: mermaidJSON, css: css, supportedAppearances: ["dark"])
    }

    /// Covers the preview as well as the source and diff views.
    private var css: String {
        """
        :root { --mv-page-background: \(background); --mv-page-text: \(text); }
        body { background: \(background); color: \(text); }
        ::selection { background: \(border); }
        ::-webkit-scrollbar-thumb { background: \(border); }
        .markdown-body {
            --fgColor-default: \(text); --fgColor-muted: \(muted); --fgColor-accent: \(accent);
            --bgColor-default: \(background); --bgColor-muted: \(surface); --bgColor-neutral-muted: \(raised);
            --borderColor-default: \(border); --borderColor-muted: \(border); --borderColor-neutral-muted: \(border);
        }
        .markdown-body table th { background-color: \(raised); }
        .markdown-body table.mv-masthead { color: \(muted); border-bottom-color: \(border); }
        .markdown-body .mv-tag { background: \(raised); color: \(accent); }
        .markdown-body .mv-footnotes { border-top-color: \(border); }
        .callout { --callout-color: \(rgb(accent)); }
        .callout[data-callout="abstract"], .callout[data-callout="tip"] { --callout-color: \(rgb(cyan)); }
        .callout[data-callout="success"] { --callout-color: \(rgb(green)); }
        .callout[data-callout="question"], .callout[data-callout="warning"] { --callout-color: \(rgb(yellow)); }
        .callout[data-callout="failure"], .callout[data-callout="danger"],
        .callout[data-callout="bug"] { --callout-color: \(rgb(red)); }
        .callout[data-callout="example"] { --callout-color: \(rgb(magenta)); }
        .callout[data-callout="quote"] { --callout-color: \(rgb(muted)); }
        .review-note { border-left-color: \(accent); background: \(surface); }
        .review-note-label, .review-note-edit { color: \(accent); }
        .hljs { color: \(text); background: transparent; }
        .hljs-comment, .hljs-code, .hljs-formula { color: \(muted); }
        .hljs-keyword, .hljs-doctag, .hljs-template-tag, .hljs-template-variable, .hljs-type,
        .hljs-variable.language_, .hljs-meta .hljs-keyword { color: \(magenta); }
        .hljs-string, .hljs-regexp, .hljs-meta .hljs-string { color: \(green); }
        .hljs-title, .hljs-title.class_, .hljs-title.function_, .hljs-section { color: \(accent); }
        .hljs-number, .hljs-literal, .hljs-bullet, .hljs-built_in, .hljs-symbol { color: \(yellow); }
        .hljs-attr, .hljs-attribute, .hljs-meta, .hljs-operator, .hljs-variable, .hljs-selector-attr,
        .hljs-selector-class, .hljs-selector-id { color: \(cyan); }
        .hljs-name, .hljs-quote, .hljs-selector-pseudo, .hljs-selector-tag { color: \(red); }
        .hljs-subst, .hljs-emphasis, .hljs-strong { color: \(text); }
        .sh-heading, .sh-link { color: \(accent); }
        .sh-bold, .sh-list-marker, .sh-tag-name { color: \(red); }
        .sh-italic, .sh-image { color: \(magenta); }
        .sh-inline-code, .sh-code, .sh-attr-val { color: \(green); }
        .sh-attr { color: \(cyan); }
        .sh-table { color: \(text); }
        .diff-add { color: \(green); }
        .diff-del { color: \(red); }
        .diff-hunk, .diff-header, .diff-empty { color: \(muted); }
        .sh-fence, .sh-quote, .sh-hr, .sh-table-sep, .sh-tag { color: \(muted); }
        """
    }

    private var mermaidJSON: String {
        let variables: KeyValuePairs = [
            "background": background, "mainBkg": raised, "nodeBorder": accent, "textColor": text,
            "primaryColor": raised, "primaryTextColor": text, "primaryBorderColor": accent,
            "secondaryColor": surface, "secondaryTextColor": text, "secondaryBorderColor": border,
            "tertiaryColor": surface, "tertiaryTextColor": text, "tertiaryBorderColor": border,
            "lineColor": muted, "titleColor": text, "edgeLabelBackground": background,
            "clusterBkg": surface, "clusterBorder": border,
            "actorBkg": raised, "actorTextColor": text, "actorBorder": accent,
            "signalColor": muted, "signalTextColor": text, "labelTextColor": text,
            "noteBkgColor": surface, "noteTextColor": text, "noteBorderColor": yellow,
        ]
        let pairs = variables.map { "\"\($0.key)\":\"\($0.value)\"" }.joined(separator: ",")
        return "{\"theme\":\"base\",\"themeVariables\":{\"darkMode\":true,\(pairs)}}"
    }

    /// "#0a1420" as "10, 20, 32".
    private func rgb(_ hex: String) -> String {
        let value = Int(hex.dropFirst(), radix: 16) ?? 0
        return "\(value >> 16), \(value >> 8 & 0xff), \(value & 0xff)"
    }
}
