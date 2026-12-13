import AppKit
import FolioCore
import WebKit
import os

private let signposter = OSSignposter(subsystem: "com.donepm.folio", category: .pointsOfInterest)

/// Keeps one viewer with the loaded template ready, so a new window only has to render (NFR-1, NFR-2).
@MainActor enum ViewerPool {
    private static var next: ViewerController?

    static func prewarm() { if next == nil { next = ViewerController() } }

    static func take() -> ViewerController {
        let viewer = next ?? ViewerController()
        next = nil
        return viewer
    }
}

/// The rendered document: a WKWebView with the template web/index.html.
final class ViewerController: NSViewController, WKNavigationDelegate {
    static let appRoot: URL = {
        let bundled = Bundle.main.resourceURL!.appending(path: "web")
        // `swift run` has no bundle: use web/ of the repo.
        return FileManager.default.fileExists(atPath: bundled.path)
            ? bundled : URL(filePath: #filePath).appending(path: "../../../web").standardizedFileURL
    }()
    static let template = Viewer.template

    private let web: WKWebView
    private var templateLoaded = false
    private var isReady = false
    private var content: (doc: RenderedDocument, fileURL: URL)?
    private var signpost: OSSignpostIntervalState?
    private var fontSizeObservation: NSKeyValueObservation?
    /// A task checkbox was clicked; gets the item's data-sourcepos (unchecked, from the page).
    var onToggleTask: ((String) -> Void)?

    init() {
        let config = WKWebViewConfiguration()
        config.setURLSchemeHandler(FolioSchemeHandler(appRoot: Self.appRoot), forURLScheme: "folio")
        weak var weakSelf: ViewerController?
        config.userContentController.add(ScriptMessageHandler { weakSelf?.received($0) }, name: "folio")
        web = DropWebView(frame: NSRect(x: 0, y: 0, width: 800, height: 750), configuration: config)
        super.init(nibName: nil, bundle: nil)
        weakSelf = self
        web.navigationDelegate = self
        web.setAccessibilityLabel(String(localized: "Document"))
        web.load(URLRequest(url: Self.template))
        // FR-1.12: a zoom in any window or in the settings changes all windows at once.
        fontSizeObservation = UserDefaults.standard.observe(\.viewerFontSize) { [weak self] _, _ in
            Task { @MainActor in self?.call("folioSetFontSize(px)", ["px": ViewerSettings.fontSize()]) }
        }
    }

    required init?(coder: NSCoder) { fatalError("no nib") }

    override func loadView() { view = web }

    private var rendering: Task<Void, Never>?

    func show(_ doc: RenderedDocument, fileURL: URL) {
        if content == nil { signpost = signposter.beginInterval("window", id: signposter.makeSignpostID()) }
        content = (doc, fileURL)
        render()
    }

    private func render() {
        guard isReady, let (doc, fileURL) = content else { return }
        let (html, shared) = Viewer.renderArguments(doc, fileURL: fileURL)
        let options = shared.merging(["fontSize": ViewerSettings.fontSize(), "tasks": true]) { $1 }
        let line = pendingLine ?? 0
        pendingLine = nil
        rendering = Task { [web] in
            _ = try? await web.callAsyncJavaScript("await folioRender(html, options); if (line) folioScrollToLine(line); return null",
                                                   arguments: ["html": html, "options": options, "line": line], contentWorld: .page)
        }
    }

    // MARK: Scroll position across the switch (FR-1.9)

    private var pendingLine: Int?

    /// First source line at the top of the view (1-based); 1 while the template is not ready.
    func topLine() async -> Int {
        guard isReady else { return pendingLine ?? 1 }
        return (try? await web.callAsyncJavaScript("return folioTopLine()", contentWorld: .page)) as? Int ?? 1
    }

    /// Scrolls after the running render, so the lines are those of the new text; before "ready" the next render does it.
    func scroll(toLine line: Int) async {
        guard isReady else { pendingLine = line; return }
        await rendering?.value
        _ = try? await web.callAsyncJavaScript("return folioScrollToLine(line)", arguments: ["line": line], contentWorld: .page)
    }

    /// Waits for the last render; export and print call it so they never take an older page.
    func renderDone() async { await rendering?.value }

    // FR-1.11: the search runs in render.js and highlights with CSS.highlights.
    func find(_ query: String, done: @escaping (_ count: Int, _ index: Int) -> Void) {
        call("return folioFind(q)", ["q": query], done)
    }

    func findNext(backwards: Bool, done: @escaping (_ count: Int, _ index: Int) -> Void) {
        call("return folioFindNext(b)", ["b": backwards], done)
    }

    func clearFind() { call("folioFindClear()") }

    private func call(_ js: String, _ args: [String: Any] = [:], _ done: ((Int, Int) -> Void)? = nil) {
        guard isReady else { done?(0, -1); return }
        // An undefined result fails as "A JavaScript exception occurred" on macOS 26 (see prepareExport).
        let js = js.hasPrefix("return ") ? js : js + "; return null"
        web.callAsyncJavaScript(js, arguments: args, in: nil, in: .page) { result in
            let r = (try? result.get()) as? [String: Any]
            done?(r?["count"] as? Int ?? 0, r?["index"] as? Int ?? -1)
        }
    }

    // MARK: Export (FR-1.23, FR-1.24)

    /// Light diagrams and loaded images; call endExport() afterwards.
    func prepareExport() async throws {
        // return null: on macOS 26 an undefined result fails as "A JavaScript exception occurred" (as in Quick Look).
        _ = try await web.callAsyncJavaScript("await folioPrepareExport(); return null", contentWorld: .page)
    }

    func endExport() { call("folioEndExport()") }

    func exportBody() async throws -> (body: String, lang: String) {
        defer { endExport() } // prepareExport() switches to light before it can throw
        try await prepareExport()
        let r = try await web.callAsyncJavaScript("return [folioExportBody(), document.documentElement.lang]",
                                                  contentWorld: .page) as? [String]
        return (r?.first ?? "", r?.last ?? "")
    }

    func printOperation(_ info: NSPrintInfo) -> NSPrintOperation {
        let operation = web.printOperation(with: info)
        operation.view?.frame = web.bounds // WebKit paginates only with a non-empty frame (spike S6)
        return operation
    }

    fileprivate func received(_ body: Any) {
        if body as? String == "ready" {
            isReady = true
            return render()
        }
        guard let message = body as? [String: Any] else { return }
        if message["firstFrame"] != nil, let state = signpost {
            signposter.endInterval("window", state)
            signposter.emitEvent("firstFrame")
            signpost = nil
            ViewerPool.prewarm() // after the first frame, so warming stays out of the measured window
        }
        if message["ignored"] != nil { NSSound.beep() }
        if let pos = message["toggleTask"] as? String { onToggleTask?(pos) }
        if let href = message["open"] as? String, let fileURL = content?.fileURL { open(href, from: fileURL) }
    }

    private func open(_ href: String, from fileURL: URL) {
        switch LinkTarget.classify(href, documentURL: fileURL) {
        case let .external(url):
            NSWorkspace.shared.open(url)
        case let .document(url):
            NSDocumentController.shared.openDocument(withContentsOf: url, display: true) { _, _, error in
                if let error { Task { @MainActor in NSApp.presentError(error) } }
            }
        case let .file(url):
            // Reveal instead of open: opening could launch an app or script the document points at.
            NSWorkspace.shared.activateFileViewerSelecting([url])
        case .ignored:
            NSSound.beep()
        case .anchor:
            break
        }
    }

    // NFR-7: the view only ever shows the bundled template; links go through the "open" message.
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void) {
        let allow = Viewer.allowsNavigation(to: action.request.url, isMainFrame: action.targetFrame?.isMainFrame == true,
                                            templateLoaded: templateLoaded)
        if allow { templateLoaded = true }
        decisionHandler(allow ? .allow : .cancel)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        templateLoaded = false
        isReady = false
        web.load(URLRequest(url: Self.template)) // "ready" renders the content again
    }
}
