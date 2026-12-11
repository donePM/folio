// Spikes S3 (Quick Look with KaTeX and Mermaid) and S4 (relative images next to the file).
// Uses the shared template from spikes/template; results go to the unified log (subsystem app.folio.spike.quicklook).
import Cocoa
import QuickLookUI
import UniformTypeIdentifiers
import WebKit
import os

let log = Logger(subsystem: "app.folio.spike.quicklook", category: "preview")
let signposter = OSSignposter(subsystem: "app.folio.spike.quicklook", category: .pointsOfInterest)

/// folio://app/… comes from the bundled web folder, folio://doc/… from the folder of the previewed file (S4).
final class SchemeHandler: NSObject, WKURLSchemeHandler {
    let roots: [String: URL]
    init(doc: URL) {
        roots = ["app": Bundle.main.resourceURL!.appending(path: "web"), "doc": doc]
    }

    /// The file for a folio:// URL, or nil when the host is unknown or the path leaves its root.
    static func file(for url: URL, in roots: [String: URL]) -> URL? {
        guard let host = url.host(), let root = roots[host]?.standardizedFileURL else { return nil }
        let file = root.appending(path: url.path).standardizedFileURL
        return file.path.hasPrefix(root.path + "/") ? file : nil
    }

    func webView(_ webView: WKWebView, start task: any WKURLSchemeTask) {
        let url = task.request.url
        do {
            guard let url, let file = Self.file(for: url, in: roots) else { throw URLError(.fileDoesNotExist) }
            let data = try Data(contentsOf: file)  // a sandbox denial shows up here (S4)
            let mime = UTType(filenameExtension: file.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
            task.didReceive(URLResponse(url: url, mimeType: mime, expectedContentLength: data.count, textEncodingName: nil))
            task.didReceive(data)
            task.didFinish()
        } catch {
            log.error("S4 load failed \(url?.absoluteString ?? "-", privacy: .public): \(error.localizedDescription, privacy: .public)")
            task.didFailWithError(error)
        }
    }
    func webView(_ webView: WKWebView, stop task: any WKURLSchemeTask) {}
}

final class Messages: NSObject, WKScriptMessageHandler {
    var onMessage: (Any) -> Void = { _ in }
    func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage) { onMessage(m.body) }
}

final class PreviewViewController: NSViewController, QLPreviewingController {
    private let messages = Messages()
    private var web: WKWebView?

    override func loadView() { view = NSView() }

    func preparePreviewOfFile(at url: URL, completionHandler handler: @escaping (Error?) -> Void) {
        Task { @MainActor in
            do { try await self.prepare(url); handler(nil) } catch { handler(error) }
        }
    }

    @MainActor private func prepare(_ url: URL) async throws {
        let start = Date()
        let interval = signposter.beginInterval("preview")
        let config = WKWebViewConfiguration()
        config.setURLSchemeHandler(SchemeHandler(doc: url.deletingLastPathComponent()), forURLScheme: "folio")
        config.userContentController.add(messages, name: "folio")
        let web = WKWebView(frame: view.bounds, configuration: config)
        web.autoresizingMask = [.width, .height]
        view.addSubview(web)
        self.web = web

        let text = try String(contentsOf: url, encoding: .utf8)
        let html = text.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;")
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
            // shortcut: no timeout; a template that never sends "ready" leaves Quick Look spinning, fine for a spike.
            messages.onMessage = { if $0 as? String == "ready" { c.resume() } }
            web.load(URLRequest(url: URL(string: "folio://app/template/index.html")!))
        }
        // The render id arrives after the first painted frame, i.e. once Quick Look shows the view (S3: ≤ 300 ms).
        messages.onMessage = { _ in
            signposter.endInterval("preview", interval)
            log.notice("S3 first frame after \(Int(Date().timeIntervalSince(start) * 1000)) ms")
        }
        // Not awaited: Quick Look shows the text while Mermaid still renders.
        _ = try await web.callAsyncJavaScript("window.folioDone = folioRender(html, 'folio://doc/'); return null",
                                              arguments: ["html": html], contentWorld: .page)
        Task {
            let result = try? await web.callAsyncJavaScript("""
                await folioDone;
                // folioDone does not wait for images; an img that onerror replaced has fired its error, so it counts as done.
                await Promise.all([...document.images].map(i => i.complete ? null : new Promise(r => {
                  i.addEventListener('load', r); i.addEventListener('error', r);
                })));
                return JSON.stringify({
                  katex: document.querySelector('.katex') !== null,
                  mermaidSVG: document.querySelector('.mermaid svg') !== null,
                  images: [...document.images].map(i => i.naturalWidth > 0),
                  placeholders: document.querySelectorAll('.folio-image-missing').length
                })
                """, arguments: [:], contentWorld: .page)
            log.notice("S3/S4 checks \(result as? String ?? "failed", privacy: .public)")
        }
    }
}
