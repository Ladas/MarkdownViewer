import SwiftUI
import WebKit
import AppKit
import UniformTypeIdentifiers

struct MarkdownWebView: NSViewRepresentable {
    let markdown: String
    var fileURL: URL?
    var overrideHTML: String?
    var searchText: String = ""
    var navigationTrigger: Int = 0
    var navigationForward: Bool = true
    var copyRenderedTrigger: Int = 0
    var copyGDocsTrigger: Int = 0
    var copyHTMLMode: String = "auto"
    var exportHTMLTrigger: Int = 0
    var exportHTMLMode: String = "auto"
    var zoomLevel: Double = 1.0
    var scrollToHeadingTrigger: Int = 0
    var scrollToHeadingIndex: Int = -1
    var appearanceMode: String = "auto"
    var contentWidth: Double = 980
    var mermaidThemeJSON: String = ""
    var themeCSS: String = ""
    var themeVersion: Int = 0
    var onSearchResult: ((Int, Int) -> Void)?
    var onCopyDone: (() -> Void)?
    var onExportHTML: ((String) -> Void)?
    var onEditNote: ((Int, String) -> Void)?
    var onAddNoteAtHeading: ((String) -> Void)?
    var onCommentNote: ((String) -> Void)?
    var onExplainWithClaude: ((String) -> Void)?
    var onAskClaude: ((String) -> Void)?

    /// Script message handlers registered on the user content controller.
    /// Keep in sync with the branches in `Coordinator.userContentController(_:didReceive:)`.
    static let scriptMessageHandlers = [
        "copyImage", "copyRendered", "exportHTML", "copyGoogleDocs", "captureGif",
        "renderSvgResvg", "saveDiagram", "editNote", "addNoteAtHeading", "scrollPosition"
    ]

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        for name in MarkdownWebView.scriptMessageHandlers {
            config.userContentController.add(context.coordinator, name: name)
        }
        let webView = MarkdownWKWebView(frame: .zero, configuration: config)
        webView.coordinator = context.coordinator
        webView.navigationDelegate = context.coordinator
        webView.allowsMagnification = true

        let coord = context.coordinator
        coord.lastMarkdown = markdown
        coord.lastOverrideHTML = overrideHTML
        coord.lastThemeVersion = themeVersion
        coord.lastAppearanceMode = appearanceMode
        coord.lastContentWidth = contentWidth
        coord.fileURL = fileURL
        let scope = MarkdownWebView.accessScope(markdown: markdown, fileURL: fileURL)
        coord.accessScope = scope

        coord.applyAppearance(appearanceMode, to: webView)
        coord.observeWindow(of: webView)
        coord.load(
            html: Self.injectTheme(
                into: overrideHTML ?? HTMLRenderer.render(markdown: markdown),
                mermaidJSON: mermaidThemeJSON, css: themeCSS),
            baseURL: fileURL?.deletingLastPathComponent(),
            scope: scope,
            in: webView
        )
        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        let coord = context.coordinator
        coord.onSearchResult = onSearchResult
        coord.onCopyDone = onCopyDone
        coord.onExportHTML = onExportHTML
        coord.onEditNote = onEditNote
        coord.onAddNoteAtHeading = onAddNoteAtHeading
        coord.onCommentNote = onCommentNote
        coord.onExplainWithClaude = onExplainWithClaude
        coord.onAskClaude = onAskClaude

        coord.fileURL = fileURL
        let baseURL = fileURL?.deletingLastPathComponent()
        let scope = MarkdownWebView.accessScope(markdown: markdown, fileURL: fileURL)
        coord.accessScope = scope

        let contentChanged = coord.lastMarkdown != markdown || coord.lastOverrideHTML != overrideHTML
        let themeChanged = coord.lastThemeVersion != themeVersion
        let appearanceChanged = coord.lastAppearanceMode != appearanceMode
        let needsReload = contentChanged || themeChanged || appearanceChanged

        // Apply NSAppearance immediately (before reload)
        if appearanceChanged {
            coord.lastAppearanceMode = appearanceMode
            coord.applyAppearance(appearanceMode, to: webView)
        }

        if needsReload {
            coord.lastMarkdown = markdown
            coord.lastOverrideHTML = overrideHTML
            coord.lastThemeVersion = themeVersion
            coord.lastSearchText = nil
            coord.load(
                html: Self.injectTheme(
                into: overrideHTML ?? HTMLRenderer.render(markdown: markdown),
                mermaidJSON: mermaidThemeJSON, css: themeCSS),
                baseURL: baseURL,
                scope: scope,
                in: webView
            )
            return
        }

        let searchChanged = coord.lastSearchText != searchText
        let navChanged = coord.lastNavTrigger != navigationTrigger
        let copyChanged = coord.lastCopyRenderedTrigger != copyRenderedTrigger
        let scrollChanged = coord.lastScrollTrigger != scrollToHeadingTrigger

        if searchChanged {
            coord.lastSearchText = searchText
            coord.lastNavTrigger = navigationTrigger
            coord.performSearch(searchText, in: webView)
        } else if navChanged {
            coord.lastNavTrigger = navigationTrigger
            coord.navigateSearch(navigationForward ? "next" : "prev", in: webView)
        }

        if coord.lastZoomLevel != zoomLevel {
            coord.lastZoomLevel = zoomLevel
            webView.pageZoom = zoomLevel
        }

        if copyChanged {
            coord.lastCopyRenderedTrigger = copyRenderedTrigger
            guard coord.pageLoaded else { return }
            let safeMode = copyHTMLMode.replacingOccurrences(of: "'", with: "")
            webView.evaluateJavaScript("copyRenderedContent('\(safeMode)')") { _, _ in }
        }

        let gDocsChanged = coord.lastCopyGDocsTrigger != copyGDocsTrigger
        if gDocsChanged {
            coord.lastCopyGDocsTrigger = copyGDocsTrigger
            guard coord.pageLoaded else { return }
            webView.evaluateJavaScript("copyForGoogleDocs().catch(function(e){console.error('GDoc copy error:',e)})") { _, _ in }
        }

        let exportChanged = coord.lastExportHTMLTrigger != exportHTMLTrigger
        if exportChanged {
            coord.lastExportHTMLTrigger = exportHTMLTrigger
            guard coord.pageLoaded else { return }
            let safeExportMode = exportHTMLMode.replacingOccurrences(of: "'", with: "")
            webView.evaluateJavaScript("exportHTMLContent('\(safeExportMode)')") { _, _ in }
        }

        if scrollChanged {
            coord.lastScrollTrigger = scrollToHeadingTrigger
            if scrollToHeadingIndex >= 0 && coord.pageLoaded {
                webView.evaluateJavaScript("scrollToHeading(\(scrollToHeadingIndex))") { _, _ in }
            }
        }


        if coord.lastContentWidth != contentWidth {
            coord.lastContentWidth = contentWidth
            if coord.pageLoaded {
                webView.evaluateJavaScript("setContentWidth(\(Int(contentWidth)))") { _, _ in }
            }
        }
    }

    static func injectTheme(into html: String, mermaidJSON: String, css: String) -> String {
        var result = html
        if !mermaidJSON.isEmpty {
            result = result.replacingOccurrences(
                of: "var _mermaidCustomInit = null;",
                with: "var _mermaidCustomInit = \(mermaidJSON);"
            )
        }
        if !css.isEmpty {
            let style = "<style id=\"theme-css\">\(css)</style>"
            if result.contains("<style id=\"theme-css\"></style>") {
                result = result.replacingOccurrences(of: "<style id=\"theme-css\"></style>", with: style)
            } else if let head = result.range(of: "</head>") {
                // The source and diff views are pages of their own.
                result.insert(contentsOf: style, at: head.lowerBound)
            }
        }
        return result
    }

    static func dismantleNSView(_ webView: WKWebView, coordinator: Coordinator) {
        let controller = webView.configuration.userContentController
        for name in scriptMessageHandlers {
            controller.removeScriptMessageHandler(forName: name)
        }
        coordinator.teardown()
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    enum LinkAction: Equatable {
        case openMarkdownTab(URL)
        case openExternal(URL)
        case cancel
    }

    static func classifyLink(url: URL, fileURL: URL?, accessScope: URL? = nil) -> LinkAction {
        let scheme = url.scheme?.lowercased() ?? ""

        if scheme == "file" || scheme.isEmpty {
            let raw: URL
            if scheme == "file" {
                raw = url
            } else if let base = fileURL?.deletingLastPathComponent() {
                raw = base.appendingPathComponent(url.path)
            } else {
                return .cancel
            }
            let resolved = raw.standardizedFileURL
            let scopeDir = (accessScope ?? fileURL?.deletingLastPathComponent())?.standardizedFileURL
            if let scopePath = scopeDir?.path {
                let prefix = scopePath.hasSuffix("/") ? scopePath : scopePath + "/"
                guard resolved.path.hasPrefix(prefix) || resolved.path == scopePath else {
                    return .cancel
                }
            }
            let ext = resolved.pathExtension.lowercased()
            if markdownExtensions.contains(ext) {
                return .openMarkdownTab(resolved)
            }
            return .cancel
        } else if allowedSchemes.contains(scheme) {
            return .openExternal(url)
        }
        return .cancel
    }

    /// Resolve a relative path within baseDir using directory listings as the
    /// trusted source, so that user-provided path components never flow into
    /// filesystem operations. Returns nil if any component is missing or
    /// contains traversal sequences.
    static func resolveInDirectory(relativePath: String, baseDir: URL) -> URL? {
        let parts = relativePath.components(separatedBy: "/").filter { !$0.isEmpty }
        guard !parts.isEmpty else { return nil }
        guard parts.allSatisfy({ $0 != ".." && $0 != "." }) else { return nil }

        var current = baseDir
        for (i, requested) in parts.enumerated() {
            guard let entries = try? FileManager.default.contentsOfDirectory(atPath: current.path),
                  let matched = entries.first(where: { $0 == requested }) else {
                return nil
            }
            current = current.appendingPathComponent(matched)
            if i < parts.count - 1 {
                var isDir: ObjCBool = false
                guard FileManager.default.fileExists(atPath: current.path, isDirectory: &isDir),
                      isDir.boolValue else { return nil }
            }
        }
        return current
    }

    /// Returns the URL of the temporary HTML file used to load content for a given
    /// directory. The temp file must live in the same directory as the markdown file
    /// so WKWebView resolves relative links against that directory.
    static func tempFileURL(inDirectory baseDir: URL) -> URL {
        baseDir.appendingPathComponent(".markdown-viewer-temp.html")
    }

    /// Returns the path of resolvedURL relative to baseDir, or nil if resolvedURL
    /// is not strictly inside baseDir (i.e. not a descendant).
    static func relativePathInDirectory(resolvedURL: URL, baseDir: URL) -> String? {
        let basePath = baseDir.standardizedFileURL.path
        let prefix = basePath.hasSuffix("/") ? basePath : basePath + "/"
        let resolvedPath = resolvedURL.standardizedFileURL.path
        guard resolvedPath.hasPrefix(prefix) else { return nil }
        let rel = String(resolvedPath.dropFirst(prefix.count))
        return rel.isEmpty ? nil : rel
    }

    static func extractLocalPaths(from markdown: String) -> [String] {
        let pattern = #"!?\[(?:[^\]\\]|\\.)*\]\(([^)\s]+)(?:\s+"[^"]*")?\)"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let nsString = markdown as NSString
        let matches = regex.matches(in: markdown, range: NSRange(location: 0, length: nsString.length))
        return matches.compactMap { match -> String? in
            guard match.numberOfRanges > 1 else { return nil }
            let path = nsString.substring(with: match.range(at: 1))
            if path.hasPrefix("#") { return nil }
            if path.contains("://") { return nil }
            if path.hasPrefix("data:") { return nil }
            if path.hasPrefix("mailto:") { return nil }
            return path
        }
    }

    static func commonAncestorDirectory(of urls: [URL]) -> URL? {
        guard let first = urls.first else { return nil }
        var commonComponents = first.standardizedFileURL.pathComponents
        for url in urls.dropFirst() {
            let components = url.standardizedFileURL.pathComponents
            let minLen = min(commonComponents.count, components.count)
            var matchLen = 0
            while matchLen < minLen && commonComponents[matchLen] == components[matchLen] {
                matchLen += 1
            }
            commonComponents = Array(commonComponents.prefix(matchLen))
        }
        guard !commonComponents.isEmpty else { return nil }
        var result = URL(fileURLWithPath: commonComponents[0], isDirectory: true)
        for component in commonComponents.dropFirst() {
            result = result.appendingPathComponent(component, isDirectory: true)
        }
        return result
    }

    static func accessScope(markdown: String, fileURL: URL?) -> URL? {
        guard let fileURL = fileURL else { return nil }
        let fileDir = fileURL.deletingLastPathComponent()
        let localPaths = extractLocalPaths(from: markdown)
        if localPaths.isEmpty { return fileDir }

        var dirs: [URL] = [fileDir]
        for path in localPaths {
            let resolved = URL(fileURLWithPath: path, relativeTo: fileDir).standardizedFileURL
            dirs.append(resolved.deletingLastPathComponent())
        }
        return commonAncestorDirectory(of: dirs) ?? fileDir
    }

    static let allowedSchemes: Set<String> = ["http", "https", "mailto"]
    static let markdownExtensions: Set<String> = ["md", "markdown", "mdown", "mkd", "mkdn"]

    class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {

        var fileURL: URL?
        var accessScope: URL?
        var lastMarkdown: String?
        var lastOverrideHTML: String?
        var lastThemeVersion: Int = 0
        var lastSearchText: String?
        var lastNavTrigger: Int = 0
        var lastCopyRenderedTrigger: Int = 0
        var lastCopyGDocsTrigger: Int = 0
        var lastExportHTMLTrigger: Int = 0
        var lastScrollTrigger: Int = 0
        var lastZoomLevel: Double = 1.0
        var lastAppearanceMode: String = "auto"
        var lastContentWidth: Double = 980
        var pageLoaded = false
        /// Last scroll offset reported by the page. Restored after a reload.
        var savedScrollY: Double = 0
        var pendingSearch: String?
        var onSearchResult: ((Int, Int) -> Void)?
        var onCopyDone: (() -> Void)?
        var onExportHTML: ((String) -> Void)?
        var onEditNote: ((Int, String) -> Void)?
        var onAddNoteAtHeading: ((String) -> Void)?
        var onCommentNote: ((String) -> Void)?
        var onExplainWithClaude: ((String) -> Void)?
        var onAskClaude: ((String) -> Void)?

        // MARK: - Load state

        /// What should be on screen. Kept so the coordinator can rebuild the
        /// page after a failed navigation or a web content process crash.
        private var currentHTML: String?
        private var currentBaseURL: URL?
        private var currentScope: URL?
        private weak var webView: WKWebView?
        private var isLoading = false
        private var pendingReload = false
        private var loadAttempt = 0
        private var restoreScrollY: Double = 0
        private var verifyingContent = false
        private var recovery = RecoveryBudget()
        private var windowObserver: NSObjectProtocol?

        /// A navigation that neither finishes nor fails leaves a blank view.
        /// Reload if it has been in flight this long.
        private static let loadTimeout: TimeInterval = 10

        // MARK: - Loading

        /// Shows `html` in the web view.
        ///
        /// Every content update goes through here. If a navigation is already in
        /// flight the request is coalesced into `pendingReload` and started from
        /// `didFinish` — issuing a second `loadFileRequest` for the same URL
        /// makes WebKit cancel the first one, which can leave an empty document.
        func load(html: String, baseURL: URL?, scope: URL?, in webView: WKWebView) {
            let previousHTML = currentHTML
            let documentChanged = currentBaseURL != baseURL

            self.webView = webView
            currentHTML = html
            currentBaseURL = baseURL
            currentScope = scope

            // Scroll offsets belong to the document, not to the view.
            if documentChanged { savedScrollY = 0 }

            if isLoading {
                if html != previousHTML || documentChanged { pendingReload = true }
                return
            }
            performLoad()
        }

        /// Starts a load of `currentHTML` and arms the watchdog for it.
        private func performLoad() {
            guard let webView, let html = currentHTML else { return }
            // Invalidate any watchdog left over from a previous attempt.
            loadAttempt += 1
            isLoading = true
            pendingReload = false
            pageLoaded = false
            verifyingContent = false
            restoreScrollY = savedScrollY
            savedScrollY = 0
            armWatchdog(attempt: loadAttempt)
            writeAndLoad(html: html, baseURL: currentBaseURL, scope: currentScope, in: webView)
        }

        private func armWatchdog(attempt: Int) {
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.loadTimeout) { [weak self] in
                guard let self, self.isLoading, self.loadAttempt == attempt else { return }
                self.recover("load did not finish within \(Int(Self.loadTimeout))s")
            }
        }

        /// Writes the page next to the markdown file so relative links resolve,
        /// then loads it. Falls back to `loadHTMLString` when that is not possible.
        private func writeAndLoad(html: String, baseURL: URL?, scope: URL?, in webView: WKWebView) {
            if let baseURL {
                let tempURL = MarkdownWebView.tempFileURL(inDirectory: baseURL)
                if (try? html.write(to: tempURL, atomically: true, encoding: .utf8)) != nil {
                    var request = URLRequest(url: tempURL)
                    // The file is rewritten on every load; never serve a stale copy.
                    request.cachePolicy = .reloadIgnoringLocalCacheData
                    _ = webView.loadFileRequest(request, allowingReadAccessTo: scope ?? baseURL)
                    return
                }
            }
            webView.loadHTMLString(html, baseURL: baseURL)
        }

        // MARK: - Recovery

        /// Rebuilds the page after a failed or stuck navigation. Attempts are
        /// capped by `recovery` so a page that cannot render does not loop.
        private func recover(_ reason: String) {
            guard webView != nil, currentHTML != nil else { return }
            isLoading = false
            pendingReload = false
            verifyingContent = false
            guard recovery.consume(at: Date()) else {
                NSLog("MarkdownViewer: giving up on reload (\(reason))")
                return
            }
            NSLog("MarkdownViewer: reloading page (\(reason))")
            performLoad()
        }

        /// A cancelled navigation is the expected result of superseding one
        /// load with another, or of cancelling a link click.
        static func isCancellation(_ error: Error) -> Bool {
            let nsError = error as NSError
            if nsError.domain == NSURLErrorDomain, nsError.code == NSURLErrorCancelled {
                return true
            }
            // WebKitErrorFrameLoadInterruptedByPolicyChange
            return nsError.domain == "WebKitErrorDomain" && nsError.code == 102
        }

        /// Checks that the page is not blank, reloading it if it is.
        private func verifyContent(in webView: WKWebView, context: String, attempt: Int = 0) {
            guard webView === self.webView, !verifyingContent else { return }
            verifyingContent = true
            webView.evaluateJavaScript(Self.contentHealthScript) { [weak self, weak webView] result, error in
                guard let self else { return }
                self.verifyingContent = false
                guard let webView, webView === self.webView, self.pageLoaded, !self.isLoading else { return }

                let state = (result as? String) ?? (error == nil ? "loading" : "blank")
                switch state {
                case "ok":
                    // A good page earns a fresh recovery budget.
                    self.recovery.reset()
                case "loading", "no-body":
                    guard attempt < 3 else {
                        self.recover("page stuck in '\(state)' after \(context)")
                        return
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
                        self?.verifyContent(in: webView, context: context, attempt: attempt + 1)
                    }
                default:
                    self.recover("blank page after \(context)")
                }
            }
        }

        func observeWindow(of webView: WKWebView) {
            if let observer = windowObserver {
                NotificationCenter.default.removeObserver(observer)
                windowObserver = nil
            }
            windowObserver = NotificationCenter.default.addObserver(
                forName: NSWindow.didBecomeKeyNotification, object: nil, queue: .main
            ) { [weak self, weak webView] note in
                guard let self, let webView,
                      let window = note.object as? NSWindow,
                      webView.window === window,
                      self.pageLoaded, !self.isLoading else { return }
                // The web content process can be killed while the window is in
                // the background; nothing reloads it until the user looks again.
                self.verifyContent(in: webView, context: "window activation")
            }
        }

        func teardown() {
            if let observer = windowObserver {
                NotificationCenter.default.removeObserver(observer)
                windowObserver = nil
            }
            // Invalidate any pending watchdog callback.
            loadAttempt += 1
            isLoading = false
            pendingReload = false
            currentHTML = nil
            currentBaseURL = nil
            currentScope = nil
            webView = nil
        }

        /// Reports whether the page actually produced something visible.
        /// Used to detect the "blank page" state and reload automatically.
        static let contentHealthScript = """
        (function() {
            if (document.readyState !== 'complete') return 'loading';
            if (!document.body) return 'no-body';
            // Empty documents are legitimate — the template flags them.
            if (document.body.getAttribute('data-mv-empty') === '1') return 'ok';
            var content = document.getElementById('content');
            if (content && content.children.length > 0) return 'ok';
            if ((document.body.innerText || '').trim().length > 0) return 'ok';
            if (document.querySelector('img, svg, canvas, video, table, hr, iframe')) return 'ok';
            return 'blank';
        })()
        """

        // MARK: - WKScriptMessageHandler

        func userContentController(
            _ userContentController: WKUserContentController,
            didReceive message: WKScriptMessage
        ) {
            if message.name == "copyImage" {
                handleCopyImage(message)
            } else if message.name == "copyGoogleDocs" {
                handleCopyGoogleDocs(message)
            } else if message.name == "copyRendered" {
                handleCopyRendered(message)
            } else if message.name == "exportHTML" {
                handleExportHTML(message)
            } else if message.name == "saveDiagram" {
                handleSaveDiagram(message)
            } else if message.name == "renderSvgResvg" {
                handleRenderSvg(message)
            } else if message.name == "captureGif" {
                if let dict = message.body as? [String: Any],
                   let webView = message.webView {
                    handleCaptureGif(dict, webView: webView)
                }
            } else if message.name == "editNote" {
                if let dict = message.body as? [String: Any],
                   let index = dict["index"] as? Int,
                   let content = dict["content"] as? String {
                    onEditNote?(index, content)
                }
            } else if message.name == "addNoteAtHeading" {
                if let dict = message.body as? [String: Any],
                   let heading = dict["heading"] as? String {
                    onAddNoteAtHeading?(heading)
                }
            } else if message.name == "scrollPosition" {
                if let number = message.body as? NSNumber {
                    savedScrollY = max(0, number.doubleValue)
                }
            }
        }

        private func handleCopyImage(_ message: WKScriptMessage) {
            guard let dataUrl = message.body as? String,
                  let commaIndex = dataUrl.firstIndex(of: ",") else { return }

            let base64 = String(dataUrl[dataUrl.index(after: commaIndex)...])
            guard let imageData = Data(base64Encoded: base64),
                  let image = NSImage(data: imageData) else { return }

            let pasteboard = NSPasteboard.general
            pasteboard.clearContents()
            pasteboard.writeObjects([image])
            onCopyDone?()
        }

        private func handleCopyRendered(_ message: WKScriptMessage) {
            guard let html = message.body as? String else { return }
            let pasteboard = NSPasteboard.general
            pasteboard.clearContents()
            // .html for rich paste (Google Docs), .string for plain text paste
            pasteboard.setString(html, forType: .html)
            pasteboard.setString(html, forType: .string)
            onCopyDone?()
        }

        private var svgExporter: SVGExporter?

        private func handleRenderSvg(_ message: WKScriptMessage) {
            guard let dict = message.body as? [String: Any],
                  let svgMarkup = dict["svg"] as? String,
                  let animated = dict["animated"] as? Bool,
                  let callbackId = dict["id"] as? String,
                  let sourceWebView = message.webView else { return }

            // Validate callbackId to prevent JS injection (Finding #1)
            let idRange = callbackId.range(of: "^svg_[a-z0-9]{1,20}$", options: .regularExpression)
            guard idRange != nil else { return }

            let exporter = SVGExporter()
            self.svgExporter = exporter

            exporter.export(svgString: svgMarkup, animated: animated) { [weak self] result in
                DispatchQueue.main.async {
                    let dataUrl: String?
                    switch result {
                    case .png(let data):
                        dataUrl = "data:image/png;base64," + data.base64EncodedString()
                    case .gif(let data):
                        dataUrl = "data:image/gif;base64," + data.base64EncodedString()
                    case .error(let msg):
                        print("SVG render error: \(msg)")
                        dataUrl = nil
                    }

                    // Use JSON encoding for safe callback invocation
                    if let url = dataUrl,
                       let jsonData = try? JSONSerialization.data(withJSONObject: url),
                       let jsonStr = String(data: jsonData, encoding: .utf8) {
                        sourceWebView.evaluateJavaScript("window._svgRenderCallbacks && window._svgRenderCallbacks['\(callbackId)'] && window._svgRenderCallbacks['\(callbackId)'](\(jsonStr))") { _, _ in }
                    } else {
                        sourceWebView.evaluateJavaScript("window._svgRenderCallbacks && window._svgRenderCallbacks['\(callbackId)'] && window._svgRenderCallbacks['\(callbackId)'](null)") { _, _ in }
                    }
                    self?.svgExporter = nil
                }
            }
        }

        private func handleSaveDiagram(_ message: WKScriptMessage) {
            guard let dataUrl = message.body as? String,
                  let commaIndex = dataUrl.firstIndex(of: ",") else { return }
            let base64 = String(dataUrl[dataUrl.index(after: commaIndex)...])
            guard let imageData = Data(base64Encoded: base64) else { return }

            DispatchQueue.main.async {
                let panel = NSSavePanel()
                panel.allowedContentTypes = [UTType.png]
                panel.canCreateDirectories = true
                panel.nameFieldStringValue = "diagram.png"
                let response = panel.runModal()
                if response == .OK, let url = panel.url {
                    try? imageData.write(to: url)
                }
            }
        }

        private func handleCaptureGif(_ params: [String: Any], webView: WKWebView) {
            guard let x = params["x"] as? Double,
                  let y = params["y"] as? Double,
                  let width = params["width"] as? Double,
                  let height = params["height"] as? Double,
                  let _ = params["duration"] as? Double,
                  let frameCount = params["frames"] as? Int else { return }

            let rect = CGRect(x: x, y: y, width: width, height: height)
            let fps = 6.0
            let delay = 1.0 / fps
            var frames: [CGImage] = []

            func captureFrame(_ index: Int) {
                if index >= frameCount {
                    // Encode GIF
                    encodeGif(frames: frames, size: CGSize(width: width, height: height), delay: delay, webView: webView)
                    return
                }

                let config = WKSnapshotConfiguration()
                config.rect = rect
                config.snapshotWidth = NSNumber(value: Int(width))

                webView.takeSnapshot(with: config) { image, error in
                    if let image = image, let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) {
                        frames.append(cgImage)
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                        captureFrame(index + 1)
                    }
                }
            }

            // Scroll to the SVG first
            webView.evaluateJavaScript("window.scrollTo(0, \(y - 50))") { _, _ in
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                    captureFrame(0)
                }
            }
        }

        private func encodeGif(frames: [CGImage], size: CGSize, delay: Double, webView: WKWebView) {
            guard !frames.isEmpty else {
                webView.evaluateJavaScript("if(window._gifCaptureReject) window._gifCaptureReject(new Error('no frames'))") { _, _ in }
                return
            }

            let data = NSMutableData()
            guard let dest = CGImageDestinationCreateWithData(data, "com.compuserve.gif" as CFString, frames.count, nil) else { return }

            let gifProps: [String: Any] = [
                kCGImagePropertyGIFDictionary as String: [
                    kCGImagePropertyGIFLoopCount as String: 0
                ]
            ]
            CGImageDestinationSetProperties(dest, gifProps as CFDictionary)

            for frame in frames {
                let frameProps: [String: Any] = [
                    kCGImagePropertyGIFDictionary as String: [
                        kCGImagePropertyGIFDelayTime as String: delay
                    ]
                ]
                CGImageDestinationAddImage(dest, frame, frameProps as CFDictionary)
            }

            CGImageDestinationFinalize(dest)

            let base64 = (data as Data).base64EncodedString()
            let dataUrl = "data:image/gif;base64,\(base64)"
            webView.evaluateJavaScript("if(window._gifCaptureResolve) { window._gifCaptureResolve('\(dataUrl)'); window._gifCaptureResolve=null; window._gifCaptureReject=null; }") { _, _ in }
        }

        private func handleCopyGoogleDocs(_ message: WKScriptMessage) {
            guard let html = message.body as? String,
                  let webView = message.webView else { return }
            // Convert local image paths to data URIs so they survive clipboard paste
            let baseURL = webView.url?.deletingLastPathComponent()
            let processed = Self.inlineLocalImages(html, baseURL: baseURL)
            let pasteboard = NSPasteboard.general
            pasteboard.clearContents()
            // Only .html — Google Docs reads this as rich content fragment
            pasteboard.setString(processed, forType: .html)
            onCopyDone?()
        }

        private static func inlineLocalImages(_ html: String, baseURL: URL?) -> String {
            guard let baseURL = baseURL else { return html }

            // Build an index of actual image files in the document's directory (no user input in paths)
            let imageExtensions: Set<String> = ["png", "jpg", "jpeg", "gif", "svg", "webp"]
            var fileIndex: [String: URL] = [:]
            if let enumerator = FileManager.default.enumerator(
                at: baseURL, includingPropertiesForKeys: [.isRegularFileKey],
                options: [.skipsHiddenFiles, .skipsPackageDescendants]
            ) {
                for case let fileURL as URL in enumerator {
                    if imageExtensions.contains(fileURL.pathExtension.lowercased()) {
                        let relativePath = fileURL.standardized.path
                            .dropFirst(baseURL.standardized.path.count)
                            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
                        fileIndex[relativePath] = fileURL
                    }
                }
            }

            var result = html
            let pattern = try! NSRegularExpression(pattern: #"<img\s[^>]*src="([^"]+)"[^>]*>"#, options: [])
            let matches = pattern.matches(in: html, range: NSRange(html.startIndex..., in: html))
            for match in matches.reversed() {
                guard let srcRange = Range(match.range(at: 1), in: html) else { continue }
                let src = String(html[srcRange])
                if src.hasPrefix("data:") || src.hasPrefix("http") { continue }

                // Look up src in the pre-built index of known image files
                let lookupKey = src.removingPercentEncoding ?? src
                guard let safeURL = fileIndex[lookupKey] else { continue }

                // Read from the index-derived path (not from user input)
                guard let data = try? Data(contentsOf: safeURL) else { continue }

                // Convert all images to PNG — Google Docs doesn't render SVG data URIs
                guard let image = NSImage(data: data),
                      let tiff = image.tiffRepresentation,
                      let bitmap = NSBitmapImageRep(data: tiff),
                      let pngData = bitmap.representation(using: .png, properties: [:]) else { continue }

                let dataURI = "data:image/png;base64,\(pngData.base64EncodedString())"
                result = result.replacingCharacters(in: Range(match.range(at: 1), in: result)!, with: dataURI)
            }
            return result
        }

        private func handleExportHTML(_ message: WKScriptMessage) {
            guard let html = message.body as? String else { return }
            onExportHTML?(html)
        }

        // MARK: - Search

        func performSearch(_ query: String, in webView: WKWebView) {
            if !pageLoaded {
                pendingSearch = query
                return
            }

            if query.isEmpty {
                webView.evaluateJavaScript("clearSearch()") { [weak self] _, _ in
                    self?.onSearchResult?(0, 0)
                }
                return
            }

            guard let jsonData = try? JSONEncoder().encode(query),
                  let jsonString = String(data: jsonData, encoding: .utf8) else { return }

            webView.evaluateJavaScript("performSearch(\(jsonString))") { [weak self] result, _ in
                self?.handleSearchResult(result)
            }
        }

        func navigateSearch(_ direction: String, in webView: WKWebView) {
            guard pageLoaded else { return }
            webView.evaluateJavaScript("navigateSearch('\(direction)')") { [weak self] result, _ in
                self?.handleSearchResult(result)
            }
        }

        private func handleSearchResult(_ result: Any?) {
            if let dict = result as? [String: Any],
               let total = dict["total"] as? Int,
               let current = dict["current"] as? Int {
                onSearchResult?(total, current)
            }
        }

        func applyAppearance(_ mode: String, to webView: WKWebView) {
            switch mode {
            case "light": webView.appearance = NSAppearance(named: .aqua)
            case "dark": webView.appearance = NSAppearance(named: .darkAqua)
            default: webView.appearance = nil
            }
        }

        // MARK: - WKNavigationDelegate

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            isLoading = false
            pageLoaded = true

            // A newer page arrived while this one was loading.
            if pendingReload {
                pendingReload = false
                performLoad()
                return
            }

            if restoreScrollY > 0 {
                let y = restoreScrollY
                restoreScrollY = 0
                webView.evaluateJavaScript("window.scrollTo(0, \(y))") { _, _ in }
            }
            webView.evaluateJavaScript("if (typeof setContentWidth === 'function') { setContentWidth(\(Int(lastContentWidth))); }") { _, _ in }
            if let search = pendingSearch {
                pendingSearch = nil
                performSearch(search, in: webView)
            }
            applyAppearance(lastAppearanceMode, to: webView)
            verifyContent(in: webView, context: "load")
        }

        func webView(
            _ webView: WKWebView,
            didFailProvisionalNavigation navigation: WKNavigation!,
            withError error: Error
        ) {
            navigationFailed(error, in: webView)
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            navigationFailed(error, in: webView)
        }

        /// A navigation can be killed while the page is in flight — most often
        /// the web content process exiting. That leaves the view blank; reload.
        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            guard webView === self.webView else { return }
            pageLoaded = false
            recover("web content process terminated")
        }

        private func navigationFailed(_ error: Error, in webView: WKWebView) {
            guard webView === self.webView else { return }
            if Self.isCancellation(error) {
                // Superseded on purpose; the load that replaced it reports back.
                return
            }
            recover("navigation failed: \(error.localizedDescription)")
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
        ) {
            // For all navigations, check if it's just a fragment change (anchor link)
            if let url = navigationAction.request.url,
               let currentURL = webView.url,
               url.fragment != nil {
                // Compare URLs without fragments
                var urlWithoutFragment = URLComponents(url: url, resolvingAgainstBaseURL: false)
                urlWithoutFragment?.fragment = nil

                var currentWithoutFragment = URLComponents(url: currentURL, resolvingAgainstBaseURL: false)
                currentWithoutFragment?.fragment = nil

                // If base URLs match, it's an anchor link within the same page - allow it
                if let urlBase = urlWithoutFragment?.url,
                   let currentBase = currentWithoutFragment?.url,
                   urlBase == currentBase {
                    decisionHandler(.allow)
                    return
                }
            }

            if navigationAction.navigationType == .linkActivated,
               let url = navigationAction.request.url {
                let scope = accessScope
                switch MarkdownWebView.classifyLink(url: url, fileURL: fileURL, accessScope: scope) {
                case .openMarkdownTab(let resolvedURL):
                    if let scopeDir = scope ?? fileURL?.deletingLastPathComponent(),
                       let relPath = MarkdownWebView.relativePathInDirectory(
                           resolvedURL: resolvedURL, baseDir: scopeDir),
                       let safeURL = MarkdownWebView.resolveInDirectory(
                           relativePath: relPath, baseDir: scopeDir) {
                        let sourceWindow = webView.window
                        let existingWindows = Set(NSApp.windows)
                        NSDocumentController.shared.openDocument(
                            withContentsOf: safeURL, display: true
                        ) { _, _, _ in
                            guard let sourceWindow = sourceWindow else { return }
                            if let newWindow = NSApp.windows.first(where: {
                                !existingWindows.contains($0) && $0 !== sourceWindow
                            }) {
                                sourceWindow.addTabbedWindow(newWindow, ordered: .above)
                                newWindow.makeKeyAndOrderFront(nil)
                            }
                        }
                    }
                case .openExternal(let externalURL):
                    NSWorkspace.shared.open(externalURL)
                case .cancel:
                    break
                }
                decisionHandler(.cancel)
                return
            }
            decisionHandler(.allow)
        }
    }
}

// MARK: - WKWebView subclass for context menu

class MarkdownWKWebView: WKWebView {
    weak var coordinator: MarkdownWebView.Coordinator?

    override func willOpenMenu(_ menu: NSMenu, with event: NSEvent) {
        menu.addItem(NSMenuItem.separator())

        let commentItem = NSMenuItem(
            title: "Comment",
            action: #selector(commentSelection(_:)),
            keyEquivalent: ""
        )
        commentItem.target = self
        commentItem.image = NSImage(systemSymbolName: "bubble.left", accessibilityDescription: "Comment")
        menu.addItem(commentItem)

        let claudeMenu = NSMenu(title: "Claude")

        let explainItem = NSMenuItem(
            title: "Explain",
            action: #selector(explainWithClaude(_:)),
            keyEquivalent: ""
        )
        explainItem.target = self
        claudeMenu.addItem(explainItem)

        let askItem = NSMenuItem(
            title: "Ask...",
            action: #selector(askClaude(_:)),
            keyEquivalent: ""
        )
        askItem.target = self
        claudeMenu.addItem(askItem)

        let claudeItem = NSMenuItem(title: "Claude", action: nil, keyEquivalent: "")
        claudeItem.image = NSImage(systemSymbolName: "sparkle", accessibilityDescription: "Claude")
        claudeItem.submenu = claudeMenu
        menu.addItem(claudeItem)

        // Diagram copy/save options
        let copyDiagramItem = NSMenuItem(
            title: "Copy Diagram as PNG",
            action: #selector(copyDiagramAsPNG(_:)),
            keyEquivalent: ""
        )
        copyDiagramItem.target = self
        copyDiagramItem.image = NSImage(systemSymbolName: "photo.on.rectangle", accessibilityDescription: "Copy Diagram")
        menu.addItem(copyDiagramItem)

        let saveDiagramItem = NSMenuItem(
            title: "Save Diagram...",
            action: #selector(saveDiagram(_:)),
            keyEquivalent: ""
        )
        saveDiagramItem.target = self
        saveDiagramItem.image = NSImage(systemSymbolName: "square.and.arrow.down", accessibilityDescription: "Save Diagram")
        menu.addItem(saveDiagramItem)

        let copyGifItem = NSMenuItem(
            title: "Copy as Animated GIF",
            action: #selector(copyDiagramAsGIF(_:)),
            keyEquivalent: ""
        )
        copyGifItem.target = self
        copyGifItem.image = NSImage(systemSymbolName: "play.rectangle", accessibilityDescription: "Copy GIF")
        menu.addItem(copyGifItem)

        super.willOpenMenu(menu, with: event)
    }

    @objc private func copyDiagramAsPNG(_ sender: Any?) {
        // Find the SVG under the click point by asking JS
        evaluateJavaScript("""
            (function() {
                var el = document.elementFromPoint(\(lastClickPoint.x), \(lastClickPoint.y));
                var svg = el ? (el.closest('svg') || el.closest('.mermaid-container svg') || el.closest('pre.mermaid svg')) : null;
                if (!svg) return null;
                return { found: true };
            })()
        """) { [weak self] result, _ in
            if result != nil {
                self?.evaluateJavaScript("""
                    (function() {
                        var el = document.elementFromPoint(\(self?.lastClickPoint.x ?? 0), \(self?.lastClickPoint.y ?? 0));
                        var svg = el ? (el.closest('svg') || el.closest('.mermaid-container svg') || el.closest('pre.mermaid svg')) : null;
                        if (svg) {
                            svgToPngDataUrl(svg).then(function(url) {
                                postToHandler('copyImage', url);
                            });
                        }
                    })()
                """) { _, _ in }
            }
        }
    }

    @objc private func saveDiagram(_ sender: Any?) {
        evaluateJavaScript("""
            (function() {
                var el = document.elementFromPoint(\(lastClickPoint.x), \(lastClickPoint.y));
                var svg = el ? (el.closest('svg') || el.closest('.mermaid-container svg') || el.closest('pre.mermaid svg')) : null;
                if (svg) {
                    svgToPngDataUrl(svg).then(function(url) {
                        postToHandler('copyImage', url);
                    });
                }
            })()
        """) { _, _ in }
    }

    @objc private func copyDiagramAsGIF(_ sender: Any?) {
        evaluateJavaScript("""
            (function() {
                var el = document.elementFromPoint(\(lastClickPoint.x), \(lastClickPoint.y));
                var svg = el ? (el.closest('svg') || el.closest('.mermaid-container svg') || el.closest('pre.mermaid svg')) : null;
                if (svg && svgHasAnimation(svg)) {
                    requestGifCapture(svg).then(function(url) {
                        postToHandler('copyImage', url);
                    }).catch(function() {
                        svgToPngDataUrl(svg).then(function(url) {
                            postToHandler('copyImage', url);
                        });
                    });
                } else if (svg) {
                    svgToPngDataUrl(svg).then(function(url) {
                        postToHandler('copyImage', url);
                    });
                }
            })()
        """) { _, _ in }
    }

    private var lastClickPoint: CGPoint = .zero

    override func rightMouseDown(with event: NSEvent) {
        let loc = convert(event.locationInWindow, from: nil)
        lastClickPoint = CGPoint(x: loc.x, y: bounds.height - loc.y)
        super.rightMouseDown(with: event)
    }

    @objc private func commentSelection(_ sender: Any?) {
        evaluateJavaScript("window.getSelection().toString()") { [weak self] result, _ in
            guard let text = result as? String else { return }
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            self?.coordinator?.onCommentNote?(trimmed)
        }
    }

    @objc private func explainWithClaude(_ sender: Any?) {
        evaluateJavaScript("window.getSelection().toString()") { [weak self] result, _ in
            guard let text = result as? String, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
            self?.coordinator?.onExplainWithClaude?(text)
        }
    }

    @objc private func askClaude(_ sender: Any?) {
        evaluateJavaScript("var s = window.getSelection(); var t = s.toString(); s.removeAllRanges(); t") { [weak self] result, _ in
            guard let text = result as? String, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
            self?.coordinator?.onAskClaude?(text)
        }
    }
}

// MARK: - Recovery budget

/// Bounds automatic reload attempts so that a page which cannot render does not
/// produce an endless reload loop. Refills once a reload succeeds.
struct RecoveryBudget {
    let maxAttempts: Int
    let window: TimeInterval
    private var attempts: [Date] = []

    init(maxAttempts: Int = 3, window: TimeInterval = 60) {
        self.maxAttempts = maxAttempts
        self.window = window
    }

    /// Records an attempt at `date` and reports whether it is within budget.
    mutating func consume(at date: Date) -> Bool {
        attempts.removeAll { date.timeIntervalSince($0) > window }
        guard attempts.count < maxAttempts else { return false }
        attempts.append(date)
        return true
    }

    mutating func reset() {
        attempts.removeAll()
    }
}
