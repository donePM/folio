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
            "base": "folio://doc" + fileURL.deletingLastPathComponent().path(percentEncoded: true),
            "strings": ["imageMissing": String(localized: "Image not readable"),
                        "remoteImage": String(localized: "Remote image not loaded")],
        ]
        web.callAsyncJavaScript("return await folioRender(html, options)", arguments: ["html": html, "options": options],
                                in: nil, in: .page, completionHandler: nil)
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
