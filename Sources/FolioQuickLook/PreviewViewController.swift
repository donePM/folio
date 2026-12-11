import AppKit
import FolioCore
import QuickLookUI
import WebKit
import os

private let signposter = OSSignposter(subsystem: "com.donepm.folio.quicklook", category: .pointsOfInterest)

/// WKUserContentController keeps its handlers strongly; this breaks the cycle with the controller.
private final class WeakHandler: NSObject, WKScriptMessageHandler {
    weak var target: PreviewViewController?
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.received(message.body)
    }
}

/// Quick Look preview (FR-1.7): read only, no frontmatter, links and navigation blocked, theme follows the system (E11).
final class PreviewViewController: NSViewController, QLPreviewingController, WKNavigationDelegate {
    static let template = URL(string: "folio://app/index.html")!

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
        let handler = WeakHandler()
        handler.target = self
        config.userContentController.add(handler, name: "folio")
        let web = WKWebView(frame: view.bounds, configuration: config)
        web.autoresizingMask = [.width, .height]
        web.navigationDelegate = self
        view.addSubview(web)
        self.web = web

        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
            ready = c
            web.load(URLRequest(url: Self.template))
            // A template that never sends "ready" gives Quick Look an error instead of an endless spinner.
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(5))
                self?.ready?.resume(throwing: URLError(.timedOut))
                self?.ready = nil
            }
        }

        let html = doc.isInvalidEncoding
            ? "<p class=\"folio-placeholder\">\(String(localized: "This file is not valid UTF-8. Folio shows it once it is saved as UTF-8."))</p>"
            : doc.html
        let options: [String: Any] = [
            "base": "folio://doc" + url.deletingLastPathComponent().path(percentEncoded: true),
            "strings": ["imageMissing": String(localized: "Image not readable"),
                        "remoteImage": String(localized: "Remote image not loaded")],
        ]
        // Not awaiting the render promise: it resolves after two painted frames, which come only once Quick Look
        // shows the view. Text appears first, Mermaid follows (spike S3).
        _ = try await web.callAsyncJavaScript("folioRender(html, options); return null",
                                              arguments: ["html": html, "options": options], contentWorld: .page)
    }

    fileprivate func received(_ body: Any) {
        if body as? String == "ready" {
            ready?.resume()
            ready = nil
        } else if (body as? [String: Any])?["firstFrame"] != nil, let state = signpost {
            signposter.endInterval("preview", state)
            signpost = nil
        }
        // "open" messages (links) are ignored: the preview is read only.
    }

    // Only the bundled template may load; links never navigate the view (NFR-7).
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void) {
        let allow = !templateLoaded && action.targetFrame?.isMainFrame == true && action.request.url == Self.template
        if allow { templateLoaded = true }
        decisionHandler(allow ? .allow : .cancel)
    }
}
