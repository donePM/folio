import AppKit
import FolioCore
import QuickLookUI
import WebKit
import os

private let signposter = OSSignposter(subsystem: "com.donepm.folio.quicklook", category: .pointsOfInterest)

/// Quick Look preview (FR-1.7): read only, frontmatter as pills above the text, links and navigation blocked, theme follows the system (E11).
final class PreviewViewController: NSViewController, QLPreviewingController, WKNavigationDelegate {
    private var web: WKWebView?
    private var templateLoaded = false
    private var ready: CheckedContinuation<Void, Error>?
    private var signpost: OSSignpostIntervalState?

    override func loadView() { view = NSView() }

    func preparePreviewOfFile(at url: URL) async throws {
        signpost = signposter.beginInterval("preview", id: signposter.makeSignpostID()) // NFR-3, ends at firstFrame
        let doc = Document.render(data: try Data(contentsOf: url))

        let config = WKWebViewConfiguration()
        config.setURLSchemeHandler(FolioSchemeHandler(appRoot: Bundle.main.resourceURL!.appending(path: "web")),
                                   forURLScheme: "folio")
        config.userContentController.add(ScriptMessageHandler { [weak self] in self?.received($0) }, name: "folio")
        let web = WKWebView(frame: view.bounds, configuration: config)
        web.autoresizingMask = [.width, .height]
        web.navigationDelegate = self
        web.setAccessibilityLabel(String(localized: "Document"))
        self.web?.removeFromSuperview()
        view.addSubview(web)
        self.web = web
        templateLoaded = false

        try await waitForReady { web.load(URLRequest(url: Viewer.template)) }

        let (body, options) = Viewer.renderArguments(doc, fileURL: url)
        let html = (doc.frontmatter?.pillsHTML() ?? "") + body
        // Not awaiting the render promise: it resolves after two painted frames, which come only once Quick Look
        // shows the view. Text appears first, Mermaid follows (spike S3).
        _ = try await web.callAsyncJavaScript("folioRender(html, options); return null",
                                              arguments: ["html": html, "options": options], contentWorld: .page)
    }

    /// The awaiting call keeps self alive, so the continuation always ends: by "ready", the timeout or a newer call.
    private func waitForReady(_ load: () -> Void) async throws {
        finishReady(CancellationError()) // a previous call still waiting
        // A template that never sends "ready" gives Quick Look an error instead of an endless spinner.
        let timeout = Task { [weak self] in
            try await Task.sleep(for: .seconds(5))
            self?.finishReady(URLError(.timedOut))
        }
        defer { timeout.cancel() }
        try await withCheckedThrowingContinuation { ready = $0; load() }
    }

    private func finishReady(_ error: Error? = nil) {
        guard let c = ready else { return }
        ready = nil
        if let error { c.resume(throwing: error) } else { c.resume() }
    }

    private func received(_ body: Any) {
        if body as? String == "ready" { return finishReady() }
        guard let message = body as? [String: Any] else { return }
        if message["firstFrame"] != nil, let state = signpost {
            signposter.endInterval("preview", state)
            signpost = nil
        }
        // Read only: links do not open, but beep like the app so the click is not silently lost.
        if message["open"] != nil || message["ignored"] != nil { NSSound.beep() }
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void) {
        let allow = Viewer.allowsNavigation(to: action.request.url, isMainFrame: action.targetFrame?.isMainFrame == true,
                                            templateLoaded: templateLoaded)
        if allow { templateLoaded = true }
        decisionHandler(allow ? .allow : .cancel)
    }
}
