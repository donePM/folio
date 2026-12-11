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

/// WKUserContentController keeps its handlers strongly; this breaks the cycle with the controller.
private final class WeakHandler: NSObject, WKScriptMessageHandler {
    weak var target: ViewerController?
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.received(message.body)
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
    static let template = URL(string: "folio://app/index.html")!

    private let web: WKWebView
    private var templateLoaded = false
    private var isReady = false
    private var content: (doc: RenderedDocument, fileURL: URL)?
    private var signpost: OSSignpostIntervalState?
    private var fontSizeObservation: NSKeyValueObservation?

    init() {
        let config = WKWebViewConfiguration()
        config.setURLSchemeHandler(FolioSchemeHandler(appRoot: Self.appRoot), forURLScheme: "folio")
        let handler = WeakHandler()
        config.userContentController.add(handler, name: "folio")
        web = WKWebView(frame: NSRect(x: 0, y: 0, width: 800, height: 750), configuration: config)
        super.init(nibName: nil, bundle: nil)
        handler.target = self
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

    func show(_ doc: RenderedDocument, fileURL: URL) {
        if content == nil { signpost = signposter.beginInterval("window", id: signposter.makeSignpostID()) }
        content = (doc, fileURL)
        render()
    }

    private func render() {
        guard isReady, let (doc, fileURL) = content else { return }
        let html = doc.isInvalidEncoding
            ? "<p class=\"folio-placeholder\">\(escape(String(localized: "This file is not valid UTF-8. Folio shows it once it is saved as UTF-8.")))</p>"
            : doc.html
        let options: [String: Any] = [
            // path(percentEncoded:) of a folder ends in "/", so relative images resolve inside it.
            "fontSize": ViewerSettings.fontSize(),
            "base": "folio://doc" + fileURL.deletingLastPathComponent().path(percentEncoded: true),
            "strings": ["imageMissing": String(localized: "Image not readable"),
                        "remoteImage": String(localized: "Remote image not loaded")],
        ]
        web.callAsyncJavaScript("return await folioRender(html, options)", arguments: ["html": html, "options": options],
                                in: nil, in: .page, completionHandler: nil)
    }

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
        web.callAsyncJavaScript(js, arguments: args, in: nil, in: .page) { result in
            let r = (try? result.get()) as? [String: Any]
            done?(r?["count"] as? Int ?? 0, r?["index"] as? Int ?? -1)
        }
    }

    // MARK: Export (FR-1.23, FR-1.24)

    /// Light diagrams and loaded images; call endExport() afterwards.
    func prepareExport() async throws {
        _ = try await web.callAsyncJavaScript("await folioPrepareExport()", contentWorld: .page)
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

    private func escape(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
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
        let allow = !templateLoaded && action.targetFrame?.isMainFrame == true && action.request.url == Self.template
        if allow { templateLoaded = true }
        decisionHandler(allow ? .allow : .cancel)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        templateLoaded = false
        isReady = false
        web.load(URLRequest(url: Self.template)) // "ready" renders the content again
    }
}
