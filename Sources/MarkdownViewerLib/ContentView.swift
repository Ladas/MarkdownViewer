import SwiftUI
import AppKit
import UniformTypeIdentifiers

// MARK: - View Mode

public enum ViewMode: String, CaseIterable {
    case sourceMD = "Source MD"
    case preview = "Preview"
    case sourceHTML = "Source HTML"
}

// MARK: - Resolved Notes

public struct ResolvedBatch: Identifiable {
    public let id = UUID()
    public let resolvedAt: Date
    public let notes: [String]
    public let diff: String
}

// MARK: - Path Click Tracker

/// Distinguishes the single click that copies the path from the second click of
/// a double-click that reveals the file in Finder.
struct PathClickTracker {
    let doubleClickInterval: TimeInterval
    private(set) var lastClick: Date = .distantPast

    init(doubleClickInterval: TimeInterval = 0.5) {
        self.doubleClickInterval = doubleClickInterval
    }

    /// Records a click at `date` and reports whether it completed a double-click.
    /// The tracker resets after a double-click, so a following click starts over.
    mutating func registerClick(at date: Date) -> Bool {
        let isSecondClick = date.timeIntervalSince(lastClick) < doubleClickInterval
        lastClick = isSecondClick ? .distantPast : date
        return isSecondClick
    }
}

// MARK: - TOC Entry

public struct TOCEntry: Identifiable {
    public let id: Int
    public let level: Int
    public let title: String

    public static func parse(from markdown: String) -> [TOCEntry] {
        var entries = [TOCEntry]()
        var index = 0
        var inCodeBlock = false
        var codeBlockIsQuoted = false
        var commentEnd = -1

        let lines = bodyLines(of: markdown)
        for (lineNumber, line) in lines.enumerated() where lineNumber > commentEnd {
            // Headings inside quotes and callouts are headings in the page too,
            // and entries are matched to the page by position.
            let quoteMarker = line.range(of: "^(\\s{0,3}>)+", options: .regularExpression)
            if inCodeBlock && codeBlockIsQuoted && quoteMarker == nil { inCodeBlock = false }
            let ignoresMarker = inCodeBlock && !codeBlockIsQuoted
            let content = ignoresMarker ? line : String(line[(quoteMarker?.upperBound ?? line.startIndex)...])
            let trimmed = content.trimmingCharacters(in: .whitespaces)

            if trimmed.hasPrefix("```") {
                inCodeBlock = !inCodeBlock
                codeBlockIsQuoted = quoteMarker != nil
                continue
            }
            if inCodeBlock { continue }

            // Skip %% comments %%; keep in step with blockCommentLength in obsidian.js.
            if let open = content.range(of: "^ {0,3}%%", options: .regularExpression) {
                if !content[open.upperBound...].contains("%%") {
                    let following = lines[(lineNumber + 1)...]
                    let reachable = quoteMarker == nil ? following : following.prefix {
                        $0.range(of: "^\\s{0,3}>", options: .regularExpression) != nil
                    }
                    commentEnd = reachable.firstIndex { $0.contains("%%") } ?? commentEnd
                }
                continue
            }

            if let match = trimmed.range(of: "^#{1,6}\\s+", options: .regularExpression) {
                let level = trimmed[match].filter { $0 == "#" }.count
                var title = String(trimmed[match.upperBound...])
                // Remove trailing hashes
                if let trailing = title.range(of: "\\s+#+\\s*$", options: .regularExpression) {
                    title = String(title[..<trailing.lowerBound])
                }
                entries.append(TOCEntry(id: index, level: level, title: title))
                index += 1
            }
        }
        return entries
    }

    /// Lines of the document without its YAML frontmatter, whose `#` comments
    /// would otherwise be listed as headings.
    static func bodyLines(of markdown: String) -> [String] {
        let text = markdown.hasPrefix("\u{FEFF}") ? String(markdown.dropFirst()) : markdown
        let lines = text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")

        func isFence(_ line: String) -> Bool {
            line.range(of: "^---[ \\t]*$", options: .regularExpression) != nil
        }
        guard isFence(lines[0]), let end = lines.dropFirst().firstIndex(where: isFence) else { return lines }

        guard isFrontmatter(Array(lines[1..<end])) else { return lines }
        return Array(lines[(end + 1)...])
    }

    /// Tells frontmatter from Markdown between two horizontal rules. Keep in
    /// step with `isFrontmatter` in obsidian.js, which explains the rule.
    private static func isFrontmatter(_ lines: [String]) -> Bool {
        func matches(_ line: String, _ pattern: String) -> Bool {
            line.range(of: pattern, options: .regularExpression) != nil
        }
        func isBlank(_ line: String) -> Bool { !matches(line, "\\S") }

        var seenKey = false
        var seenComment = false
        for (i, line) in lines.enumerated() where !isBlank(line) {
            if matches(line, "^\\s*#") {
                if line.hasPrefix("#") && i + 1 < lines.count && isBlank(lines[i + 1]) { return false }
                seenComment = true
            } else if matches(line, "^[^\\s:][^:]*:(\\s|$)") {
                seenKey = true
            } else if !seenKey || !matches(line, "^(\\s|-(\\s|$)|[\\]}])") {
                return false
            }
        }
        return seenKey || !seenComment
    }
}

// MARK: - FocusedValue keys for menu commands

struct ToggleSearchKey: FocusedValueKey {
    typealias Value = () -> Void
}
struct FindNextKey: FocusedValueKey {
    typealias Value = () -> Void
}
struct FindPreviousKey: FocusedValueKey {
    typealias Value = () -> Void
}
struct CopySourceKey: FocusedValueKey {
    typealias Value = () -> Void
}
struct CopyRenderedKey: FocusedValueKey {
    typealias Value = () -> Void
}
struct ZoomInKey: FocusedValueKey {
    typealias Value = () -> Void
}
struct ZoomOutKey: FocusedValueKey {
    typealias Value = () -> Void
}
struct ZoomResetKey: FocusedValueKey {
    typealias Value = () -> Void
}
struct ToggleTOCKey: FocusedValueKey {
    typealias Value = () -> Void
}
struct ToggleDiffKey: FocusedValueKey {
    typealias Value = () -> Void
}
struct ToggleChatKey: FocusedValueKey {
    typealias Value = () -> Void
}
struct ExportHTMLKey: FocusedValueKey {
    typealias Value = () -> Void
}
struct AddNoteKey: FocusedValueKey {
    typealias Value = () -> Void
}
struct SetAppearanceKey: FocusedValueKey {
    typealias Value = (String) -> Void
}

public extension FocusedValues {
    var toggleSearch: (() -> Void)? {
        get { self[ToggleSearchKey.self] }
        set { self[ToggleSearchKey.self] = newValue }
    }
    var findNext: (() -> Void)? {
        get { self[FindNextKey.self] }
        set { self[FindNextKey.self] = newValue }
    }
    var findPrevious: (() -> Void)? {
        get { self[FindPreviousKey.self] }
        set { self[FindPreviousKey.self] = newValue }
    }
    var copySource: (() -> Void)? {
        get { self[CopySourceKey.self] }
        set { self[CopySourceKey.self] = newValue }
    }
    var copyRendered: (() -> Void)? {
        get { self[CopyRenderedKey.self] }
        set { self[CopyRenderedKey.self] = newValue }
    }
    var zoomIn: (() -> Void)? {
        get { self[ZoomInKey.self] }
        set { self[ZoomInKey.self] = newValue }
    }
    var zoomOut: (() -> Void)? {
        get { self[ZoomOutKey.self] }
        set { self[ZoomOutKey.self] = newValue }
    }
    var zoomReset: (() -> Void)? {
        get { self[ZoomResetKey.self] }
        set { self[ZoomResetKey.self] = newValue }
    }
    var toggleTOC: (() -> Void)? {
        get { self[ToggleTOCKey.self] }
        set { self[ToggleTOCKey.self] = newValue }
    }
    var toggleDiff: (() -> Void)? {
        get { self[ToggleDiffKey.self] }
        set { self[ToggleDiffKey.self] = newValue }
    }
    var toggleChat: (() -> Void)? {
        get { self[ToggleChatKey.self] }
        set { self[ToggleChatKey.self] = newValue }
    }
    var exportHTML: (() -> Void)? {
        get { self[ExportHTMLKey.self] }
        set { self[ExportHTMLKey.self] = newValue }
    }
    var addNote: (() -> Void)? {
        get { self[AddNoteKey.self] }
        set { self[AddNoteKey.self] = newValue }
    }
    var setAppearance: ((String) -> Void)? {
        get { self[SetAppearanceKey.self] }
        set { self[SetAppearanceKey.self] = newValue }
    }
}

// MARK: - ContentView

public struct ContentView: View {
    let document: MarkdownDocument
    let fileURL: URL?

    @State private var currentText: String
    @State private var showSearch = false
    @State private var searchText = ""
    @State private var matchTotal = 0
    @State private var matchCurrent = 0
    @State private var navigationTrigger = 0
    @State private var navigationForward = true
    @State private var copyRenderedTrigger = 0
    @State private var copyGDocsTrigger = 0
    @State private var exportHTMLTrigger = 0
    @State private var zoomLevel: Double = 1.0
    @State private var showCopied = false
    @State private var copyingStatus = ""
    @State private var showTOC = false
    @State private var showDiff = false
    @State private var diffRef = "HEAD"
    @State private var diffHTML: String?
    @State private var availableRefs: [String] = ["HEAD"]
    @State private var isGitRepo = false
    @State private var scrollToHeadingTrigger = 0
    @State private var scrollToHeadingIndex = -1
    @State private var fileWatcher: FileWatcher?
    @State private var appearanceMode = "auto"
    @AppStorage("contentWidth") private var contentWidth: Double = 980
    @State private var viewMode: ViewMode = .preview
    private static let cachedThemes = MermaidThemeManager.loadThemes()
    @State private var mermaidTheme: MermaidTheme = cachedThemes[0]
    @State private var hasRestoredTheme = false
    @State private var themeVersion: Int = 0
    @State private var availableThemes: [MermaidTheme] = cachedThemes
    @State private var showComments = false
    @State private var resolvedNotes: [ResolvedBatch] = []
    @State private var previousNotes: [String] = []
    @State private var showNoteEditor = false
    @State private var noteContent = ""
    @State private var editingNoteIndex: Int?
    @State private var insertAfterHeading: String?
    @State private var voiceInputEnabled = false
    @State private var showChat = false
    @State private var chatPanelHeight: CGFloat = 400
    @State private var chatDragStartHeight: CGFloat? = nil
    @State private var pendingChatPrompt: String? = nil
    @State private var pendingChatInput: String? = nil
    @State private var inlineComments: [InlineComment] = []
    @State private var inlineCommentStore: InlineCommentStore?
    @State private var showInlineCommentEditor = false
    @State private var inlineCommentText = ""
    @State private var inlineCommentRef = ""
    @State private var editingInlineCommentId: UUID? = nil
    /// When the Path button was last clicked, used to tell a double-click
    /// (reveal in Finder) from a single click (copy path).
    @State private var pathClickTracker = PathClickTracker(doubleClickInterval: NSEvent.doubleClickInterval)
    @FocusState private var isSearchFocused: Bool
    @FocusState private var isNoteFocused: Bool

    public init(document: MarkdownDocument, fileURL: URL? = nil) {
        self.document = document
        self.fileURL = fileURL
        self._currentText = State(initialValue: document.text)
    }

    @State private var tocEntries: [TOCEntry] = []

    private var activeNotes: [String] {
        ReviewNote.extract(from: currentText)
    }

    private var commentsButtonLabel: String {
        let total = activeNotes.count + inlineComments.count
        let resolved = resolvedNotes.flatMap(\.notes).count
        if total == 0 && resolved == 0 { return "Comments" }
        if resolved == 0 { return "\(total)" }
        return "\(total)/\(resolved)"
    }

    private var markdownForRendering: String {
        HTMLRenderer.wrapForRendering(currentText, fileExtension: fileURL?.pathExtension)
    }

    private var effectiveOverrideHTML: String? {
        if showDiff { return diffHTML }
        switch viewMode {
        case .preview: return nil
        case .sourceMD: return SourceHighlighter.render(currentText)
        case .sourceHTML: return SourceHighlighter.renderHTMLPreview(currentText)
        }
    }

    public var body: some View {
        HStack(spacing: 0) {
            if showTOC {
                tocSidebar
                Divider()
            }
            VStack(spacing: 0) {
                actionBar
                Divider()
                if showSearch {
                    searchBar
                    Divider()
                }
                if showDiff {
                    diffToolbar
                    Divider()
                }
                MarkdownWebView(
                    markdown: markdownForRendering,
                    fileURL: fileURL,
                    overrideHTML: effectiveOverrideHTML,
                    searchText: showSearch ? searchText : "",
                    navigationTrigger: navigationTrigger,
                    navigationForward: navigationForward,
                    copyRenderedTrigger: copyRenderedTrigger,
                    copyGDocsTrigger: copyGDocsTrigger,
                    copyHTMLMode: appearanceMode,
                    exportHTMLTrigger: exportHTMLTrigger,
                    exportHTMLMode: appearanceMode,
                    zoomLevel: zoomLevel,
                    scrollToHeadingTrigger: scrollToHeadingTrigger,
                    scrollToHeadingIndex: scrollToHeadingIndex,
                    appearanceMode: appearanceMode,
                    contentWidth: contentWidth,
                    mermaidThemeJSON: mermaidTheme.initJSON,
                    themeCSS: mermaidTheme.css,
                    themeVersion: themeVersion,
                    onSearchResult: { total, current in
                        matchTotal = total
                        matchCurrent = current
                    },
                    onCopyDone: { showCopiedToast() },
                    onExportHTML: { html in saveHTMLFile(html) },
                    onEditNote: { index, content in openNoteEditor(index: index, content: content) },
                    onAddNoteAtHeading: { heading in openNoteEditor(afterHeading: heading) },
                    onCommentNote: { text in commentOnSelection(text) },
                    onExplainWithClaude: { text in explainWithClaude(text) },
                    onAskClaude: { text in askClaude(text) }
                )

                if showChat {
                    chatDivider
                    ChatPanelView(fileURL: fileURL, pendingPrompt: $pendingChatPrompt, pendingInput: $pendingChatInput)
                        .frame(height: chatPanelHeight)
                }
            }
            if showComments {
                Divider()
                commentsPanel
            }
        }
        .frame(minWidth: 1100, minHeight: 750)
        .overlay(alignment: .topTrailing) {
            VStack(spacing: 6) {
                if !copyingStatus.isEmpty {
                    HStack(spacing: 6) {
                        ProgressView()
                            .controlSize(.small)
                        Text(copyingStatus)
                            .font(.caption)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 6))
                    .transition(.opacity)
                }
                if showCopied {
                    Text("Copied!")
                        .font(.caption)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 6))
                        .transition(.opacity)
                }
            }
            .padding(12)
        }
        .focusedValue(\.toggleSearch, toggleSearch)
        .focusedValue(\.findNext, findNext)
        .focusedValue(\.findPrevious, findPrevious)
        .focusedValue(\.copySource, copySource)
        .focusedValue(\.copyRendered, copyRendered)
        .focusedValue(\.exportHTML, exportHTML)
        .focusedValue(\.addNote, { openNoteEditor() })
        .focusedValue(\.zoomIn, { zoomLevel = min(zoomLevel + 0.1, 3.0) })
        .focusedValue(\.zoomOut, { zoomLevel = max(zoomLevel - 0.1, 0.5) })
        .focusedValue(\.zoomReset, { zoomLevel = 1.0 })
        .focusedValue(\.toggleTOC, { showTOC.toggle() })
        .focusedValue(\.toggleDiff, toggleDiff)
        .focusedValue(\.toggleChat, { showChat.toggle() })
        .focusedValue(\.setAppearance, { mode in appearanceMode = mode })
        .onExitCommand {
            if showSearch { dismissSearch() }
        }
        .onAppear {
            tocEntries = TOCEntry.parse(from: currentText)
            previousNotes = ReviewNote.extract(from: currentText)
            startFileWatcher()
            checkGitRepo()
            if let url = fileURL {
                inlineCommentStore = InlineCommentStore(fileURL: url)
                inlineComments = inlineCommentStore?.load() ?? []
            }
            if !hasRestoredTheme {
                hasRestoredTheme = true
                if let savedId = UserDefaults.standard.string(forKey: "selectedThemeId"),
                   let saved = availableThemes.first(where: { $0.id == savedId }) {
                    selectMermaidTheme(saved)
                }
            }
        }
        .onDisappear {
            fileWatcher?.stop()
            fileWatcher = nil
        }
        .onChange(of: currentText) { _ in
            tocEntries = TOCEntry.parse(from: currentText)
            if showDiff { updateDiff() }
            detectResolvedNotes()
        }
        .sheet(isPresented: $showNoteEditor) {
            noteEditorSheet
        }
        .sheet(isPresented: $showInlineCommentEditor) {
            inlineCommentEditorSheet
        }
    }

    // MARK: - Note Editor Sheet

    private var noteEditorSheet: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(editingNoteIndex != nil ? "Edit Review Note" : "New Review Note")
                    .font(.headline)
                Spacer()
                if voiceInputEnabled {
                    Image(systemName: "mic.fill")
                        .foregroundStyle(.red)
                        .font(.caption)
                    Text("Voice input enabled")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            if let heading = insertAfterHeading, !heading.isEmpty {
                Text("After: \(heading)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            TextEditor(text: $noteContent)
                .font(.body)
                .frame(minHeight: 120)
                .focused($isNoteFocused)

            VStack(alignment: .leading, spacing: 2) {
                Text("Cmd+double-click in the document to add a note at a section")
                Text("Cmd+Shift+M to toggle voice input")
                Text("Notes are saved as ```review blocks — Claude Code can read them")
            }
            .font(.caption2)
            .foregroundStyle(.tertiary)

            HStack {
                Button("Cancel") {
                    dismissNoteEditor()
                }
                .keyboardShortcut(.cancelAction)

                Spacer()

                Button("Delete Note") {
                    deleteNote()
                }
                .foregroundStyle(.red)
                .opacity(editingNoteIndex != nil ? 1 : 0)
                .disabled(editingNoteIndex == nil)

                Button("Save") {
                    saveNote()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(noteContent.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(20)
        .frame(minWidth: 500, minHeight: 250)
        .onAppear {
            isNoteFocused = true
        }
    }

    // MARK: - Inline Comment Editor Sheet

    private var inlineCommentEditorSheet: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(editingInlineCommentId != nil ? "Edit Comment" : "New Comment")
                .font(.headline)

            if !inlineCommentRef.isEmpty {
                HStack(alignment: .top, spacing: 4) {
                    Image(systemName: "text.quote")
                        .foregroundStyle(.secondary)
                        .font(.caption)
                    Text(inlineCommentRef.prefix(200))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(3)
                }
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.secondary.opacity(0.08))
                .cornerRadius(6)
            }

            TextEditor(text: $inlineCommentText)
                .font(.body)
                .frame(minHeight: 100)

            Text("Comments are stored in a sidecar file and shown in the Comments panel")
                .font(.caption2)
                .foregroundStyle(.tertiary)

            HStack {
                Button("Cancel") {
                    showInlineCommentEditor = false
                }
                .keyboardShortcut(.cancelAction)

                Spacer()

                if editingInlineCommentId != nil {
                    Button("Delete") {
                        deleteInlineComment()
                    }
                    .foregroundStyle(.red)
                }

                Button("Save") {
                    saveInlineComment()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(inlineCommentText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(20)
        .frame(minWidth: 500, minHeight: 220)
    }

    // MARK: - TOC Sidebar

    private var tocSidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Contents")
                .font(.headline)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(tocEntries) { entry in
                        Button(action: { scrollToHeading(entry.id) }) {
                            Text(entry.title)
                                .font(.system(size: 12))
                                .lineLimit(1)
                                .truncationMode(.tail)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.leading, CGFloat(entry.level - 1) * 12)
                                .padding(.vertical, 3)
                                .padding(.horizontal, 8)
                        }
                        .buttonStyle(.plain)
                        .contentShape(Rectangle())
                    }
                }
                .padding(.horizontal, 4)
                .padding(.vertical, 4)
            }
        }
        .frame(width: 220)
        .background(.background)
    }

    // MARK: - Action Bar

    private var actionBar: some View {
        HStack(spacing: 4) {
            // Left: navigation
            actionButton("Contents", icon: "list.bullet.indent", active: showTOC) {
                showTOC.toggle()
            }
            .help("Toggle table of contents sidebar (Ctrl+Cmd+T)")
            if isGitRepo {
                actionButton("Diff", icon: "arrow.left.arrow.right", active: showDiff) {
                    toggleDiff()
                }
                .help("Compare file against last commit or remote (Cmd+D)")
            }
            actionButton("Note", icon: "plus.bubble") {
                openNoteEditor()
            }
            .help("Add a review note — saved as ```review block in the file (Cmd+Shift+N)")
            PanelToggles(showChat: $showChat, showComments: $showComments, commentsLabel: commentsButtonLabel)

            Spacer()

            // Center: view mode + theme
            Picker("", selection: $viewMode) {
                ForEach(ViewMode.allCases, id: \.self) { mode in
                    Text(mode.rawValue).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .frame(width: 220)

            Spacer()

            // Right: width + copy/export
            Slider(value: $contentWidth, in: 400...2400, step: 20)
                .frame(width: 60)
                .controlSize(.mini)
                .help("Content width: \(Int(contentWidth))px")
            if let url = fileURL {
                actionButton("Path", icon: "doc.on.clipboard") {
                    handlePathButton(for: url)
                }
                .help("\(url.path)\n\nClick to copy path · double-click to reveal in Finder")
            }
            if let url = fileURL {
                actionButton("Agent", icon: "arrow.up.doc.on.clipboard") {
                    copyAgentPrompt(url: url)
                }
                .help("Copy file path and review note instructions for your AI agent")
                actionButton("Address", icon: "checkmark.bubble") {
                    addressFeedback(url: url)
                }
                .help("Open chat with review note instructions — edit before sending")
            }
            Menu {
                ForEach(availableThemes) { theme in
                    Button(action: { selectMermaidTheme(theme) }) {
                        if theme.id == mermaidTheme.id {
                            Label(theme.name, systemImage: "checkmark")
                        } else {
                            Text(theme.name)
                        }
                    }
                }
            } label: {
                Image(systemName: "paintpalette")
                    .font(.system(size: 11))
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .help("Mermaid diagram theme: \(mermaidTheme.name)")
            Button(action: cycleAppearance) {
                Image(systemName: appearanceIcon)
                    .font(.system(size: 11))
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .disabled(appearanceDisabled)
            .help(appearanceTooltip)
            actionButton("MD", icon: "doc.on.doc") { copySource() }
                .help("Copy raw markdown source to clipboard (Cmd+Shift+C)")
            actionButton("HTML", icon: "doc.richtext") { copyRendered() }
                .help("Copy as standalone HTML with CSS and diagrams as PNG (Cmd+Option+C)")
            actionButton("GDoc", icon: "doc.on.doc") {
                copyingStatus = "Preparing for Google Docs..."
                copyGDocsTrigger += 1
            }
            .help("Copy for Google Docs — optimized paste with inline styles and diagrams as PNG")
            actionButton("Export", icon: "square.and.arrow.up") { exportHTML() }
                .help("Save as standalone HTML file (Cmd+E)")
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(.bar)
    }

    private func actionButton(_ title: String, icon: String, active: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.system(size: 11))
                .labelStyle(.titleAndIcon)
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .tint(active ? .accentColor : nil)
    }

    // MARK: - Comments Panel

    private var commentsPanel: some View {
        VStack(alignment: .leading, spacing: 0) {
            commentsPanelHeader
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    inlineCommentsSection
                    activeNotesSection
                    resolvedNotesSection
                    if activeNotes.isEmpty && resolvedNotes.isEmpty && inlineComments.isEmpty {
                        Text("No comments yet.\nRight-click selected text to add one.")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                            .padding(12)
                    }
                }
                .padding(.vertical, 8)
            }
        }
        .frame(width: 260)
        .background(.background)
    }

    private var commentsPanelHeader: some View {
        HStack {
            Text("Comments")
                .font(.headline)
            Spacer()
            if !resolvedNotes.isEmpty {
                Button("Clear Resolved") {
                    resolvedNotes.removeAll()
                }
                .font(.caption)
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    @ViewBuilder
    private var inlineCommentsSection: some View {
        if !inlineComments.isEmpty {
            Text("Inline Comments (\(inlineComments.count))")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)

            ForEach(inlineComments) { comment in
                inlineCommentCard(comment)
            }
        }
    }

    private func inlineCommentCard(_ comment: InlineComment) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if !comment.referenceText.isEmpty {
                HStack(alignment: .top, spacing: 4) {
                    Image(systemName: "text.quote")
                        .font(.system(size: 8))
                        .foregroundStyle(.tertiary)
                    Text(comment.referenceText.prefix(80))
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .italic()
                }
            }
            Text(comment.comment)
                .font(.system(size: 11))
                .lineLimit(3)
            HStack(spacing: 4) {
                Button("Edit") { editInlineComment(comment) }
                    .font(.caption2)
                Button("Address") { addressInlineComment(comment) }
                    .font(.caption2)
                    .foregroundStyle(.blue)
                Button("Delete") {
                    inlineCommentStore?.delete(id: comment.id)
                    inlineComments = inlineCommentStore?.load() ?? []
                }
                .font(.caption2)
                .foregroundStyle(.red)
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.orange.opacity(0.08))
        .cornerRadius(6)
        .padding(.horizontal, 8)
    }

    @ViewBuilder
    private var activeNotesSection: some View {
        if !activeNotes.isEmpty {
            Text("Active (\(activeNotes.count))")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)

            ForEach(Array(activeNotes.enumerated()), id: \.offset) { index, note in
                activeNoteCard(index: index, note: note)
            }
        }
    }

    private func activeNoteCard(index: Int, note: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(note)
                .font(.system(size: 11))
                .lineLimit(3)
            HStack(spacing: 4) {
                Button("Edit") { openNoteEditor(index: index, content: note) }
                    .font(.caption2)
                Button("Delete") { deleteNoteAt(index) }
                    .font(.caption2)
                    .foregroundStyle(.red)
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.accentColor.opacity(0.08))
        .cornerRadius(6)
        .padding(.horizontal, 8)
    }

    @ViewBuilder
    private var resolvedNotesSection: some View {
        if !resolvedNotes.isEmpty {
            Text("Resolved (\(resolvedNotes.flatMap(\.notes).count))")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
                .padding(.top, activeNotes.isEmpty ? 0 : 8)

            ForEach(resolvedNotes) { batch in
                resolvedBatchCard(batch: batch)
            }
        }
    }

    private func resolvedBatchCard(batch: ResolvedBatch) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(batch.notes, id: \.self) { note in
                HStack(spacing: 4) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                        .font(.caption)
                    Text(note)
                        .font(.system(size: 11))
                        .lineLimit(2)
                        .strikethrough()
                        .foregroundStyle(.secondary)
                }
            }
            Text(batch.resolvedAt, style: .relative)
                .font(.caption2)
                .foregroundStyle(.tertiary)
            if !batch.diff.isEmpty {
                DisclosureGroup {
                    Text(batch.diff)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                } label: {
                    Text("View Diff")
                        .font(.caption2)
                        .foregroundColor(.accentColor)
                        .underline()
                }
                .tint(.accentColor)
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.green.opacity(0.05))
        .cornerRadius(6)
        .padding(.horizontal, 8)
    }

    private func deleteNoteAt(_ index: Int) {
        guard let url = fileURL else { return }
        let content = ReviewNote.replace(at: index, with: nil, in: currentText)
        try? content.write(to: url, atomically: true, encoding: .utf8)
    }

    private func detectResolvedNotes() {
        let newNotes = ReviewNote.extract(from: currentText)
        let disappeared = previousNotes.filter { !newNotes.contains($0) }

        if !disappeared.isEmpty {
            let diff = computeSimpleDiff(old: previousNotes, new: newNotes)
            let batch = ResolvedBatch(
                resolvedAt: Date(),
                notes: disappeared,
                diff: diff
            )
            resolvedNotes.insert(batch, at: 0)
        }

        previousNotes = newNotes
    }

    private func computeSimpleDiff(old: [String], new: [String]) -> String {
        var lines = [String]()
        for note in old where !new.contains(note) {
            lines.append("- \(note.prefix(60))...")
        }
        for note in new where !old.contains(note) {
            lines.append("+ \(note.prefix(60))...")
        }
        return lines.joined(separator: "\n")
    }

    // MARK: - Search Bar

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)

            TextField("Search...", text: $searchText)
                .textFieldStyle(.plain)
                .focused($isSearchFocused)
                .onSubmit { findNext() }

            if !searchText.isEmpty {
                Text("\(matchCurrent) of \(matchTotal)")
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .fixedSize()
            }

            Button(action: findPrevious) {
                Image(systemName: "chevron.up")
            }
            .buttonStyle(.borderless)
            .disabled(matchTotal == 0)

            Button(action: findNext) {
                Image(systemName: "chevron.down")
            }
            .buttonStyle(.borderless)
            .disabled(matchTotal == 0)

            Button(action: dismissSearch) {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.borderless)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(.bar)
        .onAppear { isSearchFocused = true }
    }

    // MARK: - Diff Toolbar

    private var diffToolbar: some View {
        HStack(spacing: 8) {
            Text("Diff against:")
                .foregroundStyle(.secondary)
                .font(.system(size: 12))

            Picker("", selection: $diffRef) {
                ForEach(availableRefs, id: \.self) { ref in
                    Text(ref).tag(ref)
                }
            }
            .pickerStyle(.menu)
            .frame(width: 150)
            .onChange(of: diffRef) { _ in
                updateDiff()
            }

            Spacer()

            if diffHTML == nil {
                Text("No changes")
                    .foregroundStyle(.secondary)
                    .font(.system(size: 12))
                    .italic()
            }

            Button(action: { showDiff = false; diffHTML = nil }) {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.borderless)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(.bar)
    }

    // MARK: - Chat Divider

    private var chatDivider: some View {
        Rectangle()
            .fill(Color.clear)
            .frame(height: 6)
            .overlay(
                Rectangle()
                    .fill(Color(nsColor: .separatorColor))
                    .frame(height: 1)
            )
            .contentShape(Rectangle())
            .onHover { hovering in
                if hovering {
                    NSCursor.resizeUpDown.push()
                } else {
                    NSCursor.pop()
                }
            }
            .gesture(
                DragGesture()
                    .onChanged { value in
                        if chatDragStartHeight == nil {
                            chatDragStartHeight = chatPanelHeight
                        }
                        chatPanelHeight = max(150, min(1200, (chatDragStartHeight ?? 400) - value.translation.height))
                    }
                    .onEnded { _ in
                        chatDragStartHeight = nil
                    }
            )
    }

    // MARK: - Actions

    private func toggleSearch() {
        showSearch.toggle()
        if showSearch {
            isSearchFocused = true
        } else {
            dismissSearch()
        }
    }

    private func dismissSearch() {
        showSearch = false
        searchText = ""
        matchTotal = 0
        matchCurrent = 0
    }

    private func findNext() {
        if !showSearch { showSearch = true; isSearchFocused = true; return }
        navigationForward = true
        navigationTrigger += 1
    }

    private func findPrevious() {
        if !showSearch { showSearch = true; isSearchFocused = true; return }
        navigationForward = false
        navigationTrigger += 1
    }

    private var appearanceIcon: String {
        switch appearanceMode {
        case "light": return "sun.max.fill"
        case "dark": return "moon.fill"
        default: return "circle.lefthalf.filled"
        }
    }

    private var appearanceDisabled: Bool {
        mermaidTheme.supportedAppearances.count <= 1
    }

    private var appearanceTooltip: String {
        if appearanceDisabled {
            let only = mermaidTheme.supportedAppearances.first ?? "auto"
            return "Appearance locked to \(only) — \(mermaidTheme.name) theme doesn't support switching"
        }
        return "Appearance: \(appearanceMode) (affects preview and copy)"
    }

    private func selectMermaidTheme(_ theme: MermaidTheme) {
        mermaidTheme = theme
        UserDefaults.standard.set(theme.id, forKey: "selectedThemeId")
        // If current appearance isn't supported by new theme, switch to a supported one
        if !theme.supportedAppearances.contains(appearanceMode) {
            if theme.supportedAppearances.contains("light") {
                appearanceMode = "light"
            } else if theme.supportedAppearances.contains("dark") {
                appearanceMode = "dark"
            } else {
                appearanceMode = "auto"
            }
        }
        // Increment themeVersion to trigger reload in MarkdownWebView
        themeVersion += 1
    }

    private func cycleAppearance() {
        let supported = mermaidTheme.supportedAppearances
        let modes = ["auto", "light", "dark"].filter { supported.contains($0) }
        guard modes.count > 1 else { return }
        let current = modes.firstIndex(of: appearanceMode) ?? 0
        appearanceMode = modes[(current + 1) % modes.count]
    }

    private func copySource() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(currentText, forType: .string)
        showCopiedToast()
    }

    private func copyRendered() {
        copyRenderedTrigger += 1
    }

    private func exportHTML() {
        exportHTMLTrigger += 1
    }

    private func copyAgentPrompt(url: URL) {
        let noteCount = activeNotes.count
        let prompt = """
        Read the file at: \(url.path)

        This file contains \(noteCount) review note\(noteCount == 1 ? "" : "s") marked as fenced code blocks with the language tag `review`. They look like this:

        ```review
        The reviewer's feedback or request goes here.
        ```

        Find all ```review blocks in the file, address each one, then remove the block once resolved. Keep the rest of the document intact.
        """
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(prompt, forType: .string)
        showCopiedToast()
    }

    private func commentOnSelection(_ selectedText: String) {
        inlineCommentRef = selectedText
        inlineCommentText = ""
        editingInlineCommentId = nil
        showInlineCommentEditor = true
    }

    private func explainWithClaude(_ selectedText: String) {
        let prompt = "Explain the following:\n\n```\n\(selectedText)\n```"
        pendingChatPrompt = prompt
        if !showChat {
            showChat = true
        }
    }

    private func askClaude(_ selectedText: String) {
        let input = "Regarding:\n```\n\(selectedText)\n```\n\n"
        pendingChatInput = input
        if !showChat {
            showChat = true
        }
    }

    private func addressFeedback(url: URL) {
        var parts = [String]()
        parts.append("Read the file at: \(url.path)")

        let noteCount = activeNotes.count
        if noteCount > 0 {
            parts.append("""
            This file contains \(noteCount) review note\(noteCount == 1 ? "" : "s") marked as ```review blocks. \
            Find each one, address the feedback, then remove the block once resolved.
            """)
        }

        if !inlineComments.isEmpty {
            parts.append("Additionally, address these inline comments:")
            for comment in inlineComments {
                if comment.referenceText.isEmpty {
                    parts.append("- \(comment.comment)")
                } else {
                    parts.append("- Re \"\(comment.referenceText.prefix(100))\": \(comment.comment)")
                }
            }
        }

        parts.append("Keep the rest of the document intact.")

        pendingChatInput = parts.joined(separator: "\n\n")
        if !showChat {
            showChat = true
        }
    }

    private func addressInlineComment(_ comment: InlineComment) {
        guard let url = fileURL else { return }
        var prompt = "Read the file at: \(url.path)\n\nAddress this comment"
        if !comment.referenceText.isEmpty {
            prompt += " about \"\(comment.referenceText.prefix(100))\""
        }
        prompt += ":\n\n\(comment.comment)\n\nKeep the rest of the document intact."
        pendingChatInput = prompt
        if !showChat {
            showChat = true
        }
    }

    private func saveHTMLFile(_ html: String) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.html]
        panel.canCreateDirectories = true
        if let url = fileURL {
            panel.directoryURL = url.deletingLastPathComponent()
            panel.nameFieldStringValue = url.deletingPathExtension().lastPathComponent + ".html"
        } else {
            panel.nameFieldStringValue = "export.html"
        }
        panel.begin { response in
            guard response == .OK, let saveURL = panel.url else { return }
            do {
                try html.write(to: saveURL, atomically: true, encoding: .utf8)
                showCopiedToast()
            } catch {
                NSAlert(error: error).runModal()
            }
        }
    }

    // MARK: - Path Button

    /// A single click copies the path. A second click within the system
    /// double-click interval reveals the file in Finder instead.
    private func handlePathButton(for url: URL) {
        if pathClickTracker.registerClick(at: Date()) {
            NSWorkspace.shared.activateFileViewerSelecting([url])
            return
        }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(url.path, forType: .string)
        showCopiedToast()
    }

    private func showCopiedToast() {
        withAnimation { copyingStatus = ""; showCopied = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            withAnimation { showCopied = false }
        }
    }

    private func scrollToHeading(_ index: Int) {
        scrollToHeadingIndex = index
        scrollToHeadingTrigger += 1
    }

    private func toggleDiff() {
        showDiff.toggle()
        if showDiff {
            updateDiff()
        } else {
            diffHTML = nil
        }
    }

    private func updateDiff() {
        guard let url = fileURL else { diffHTML = nil; return }
        let diff = GitHelper.diff(for: url, against: diffRef)
        if let d = diff, !d.isEmpty {
            diffHTML = GitHelper.diffToHTML(d)
        } else {
            diffHTML = nil
        }
    }

    // MARK: - Inline Comments

    private func saveInlineComment() {
        let trimmed = inlineCommentText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if let id = editingInlineCommentId {
            inlineCommentStore?.update(id: id, newComment: trimmed)
        } else {
            let comment = InlineComment(referenceText: inlineCommentRef, comment: trimmed)
            inlineCommentStore?.append(comment)
            // Also insert as review block near the referenced text in the markdown
            insertReviewBlockNearReference(referenceText: inlineCommentRef, note: trimmed)
        }
        inlineComments = inlineCommentStore?.load() ?? []
        showInlineCommentEditor = false
    }

    private func insertReviewBlockNearReference(referenceText: String, note: String) {
        guard let url = fileURL, !referenceText.isEmpty else { return }
        var content = currentText
        let sanitized = ReviewNote.sanitizeContent(note)
        let block = "\n\n```review\n\(sanitized)\n```\n"

        // Find the referenced text and insert the review block after the line containing it
        if let range = content.range(of: referenceText) {
            // Find the end of the line containing the reference
            let lineEnd = content[range.upperBound...].firstIndex(of: "\n") ?? content.endIndex
            content.insert(contentsOf: block, at: lineEnd)
        } else {
            // Fallback: append at end
            content += block
        }
        try? content.write(to: url, atomically: true, encoding: .utf8)
    }

    private func deleteInlineComment() {
        if let id = editingInlineCommentId {
            inlineCommentStore?.delete(id: id)
            inlineComments = inlineCommentStore?.load() ?? []
        }
        showInlineCommentEditor = false
    }

    private func editInlineComment(_ comment: InlineComment) {
        editingInlineCommentId = comment.id
        inlineCommentRef = comment.referenceText
        inlineCommentText = comment.comment
        showInlineCommentEditor = true
    }

    // MARK: - Review Notes

    private func dismissNoteEditor() {
        showNoteEditor = false
        noteContent = ""
        editingNoteIndex = nil
        insertAfterHeading = nil
    }

    private func openNoteEditor(index: Int? = nil, content: String = "", afterHeading: String? = nil) {
        editingNoteIndex = index
        noteContent = content
        insertAfterHeading = afterHeading
        showNoteEditor = true
    }

    private func saveNote() {
        guard let url = fileURL else { return }
        let trimmed = noteContent.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        let sanitized = ReviewNote.sanitizeContent(trimmed)
        var content = currentText
        let noteBlock = "\n\n```review\n\(sanitized)\n```\n"

        if let index = editingNoteIndex {
            content = ReviewNote.replace(at: index, with: sanitized, in: content)
        } else if let heading = insertAfterHeading, !heading.isEmpty {
            content = ReviewNote.insertAfterHeading(heading, note: noteBlock, in: content)
        } else {
            content += noteBlock
        }

        try? content.write(to: url, atomically: true, encoding: .utf8)
        dismissNoteEditor()
    }

    private func deleteNote() {
        guard let url = fileURL, let index = editingNoteIndex else { return }
        let content = ReviewNote.replace(at: index, with: nil, in: currentText)
        try? content.write(to: url, atomically: true, encoding: .utf8)
        dismissNoteEditor()
    }

    // MARK: - File Watcher

    private func startFileWatcher() {
        guard let url = fileURL else { return }
        fileWatcher = FileWatcher(url: url) { newText in
            currentText = newText
        }
    }

    // MARK: - Git

    private func checkGitRepo() {
        guard let url = fileURL else { return }
        isGitRepo = GitHelper.isGitRepo(at: url)
        if isGitRepo {
            availableRefs = GitHelper.availableRefs(for: url)
        }
    }
}
