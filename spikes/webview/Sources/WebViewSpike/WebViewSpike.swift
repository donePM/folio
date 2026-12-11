// Spikes S1 (cold start) and S2 (SwiftUI WebView/WebPage). Default: WebPage; `--wk`: WKWebView via NSViewRepresentable.
import SwiftUI
import UniformTypeIdentifiers
import WebKit
import os

let useWK = CommandLine.arguments.contains("--wk")
let engine = useWK ? "wkwebview" : "webpage"
let signposter = OSSignposter(subsystem: "app.folio.spike", category: .pointsOfInterest)

/// Process start from the kernel, so the log includes the time before `main`.
let processStart: Date = {
    var info = kinfo_proc()
    var size = MemoryLayout<kinfo_proc>.stride
    var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
    guard sysctl(&mib, 4, &info, &size, nil, 0) == 0 else { return Date() }
    let t = info.kp_proc.p_un.__p_starttime
    return Date(timeIntervalSince1970: Double(t.tv_sec) + Double(t.tv_usec) / 1e6)
}()

func ms(since date: Date) -> Int { Int(Date().timeIntervalSince(date) * 1000) }

// MARK: folio:// scheme

enum WebRoot {
    /// Bundle: Contents/Resources/web; `swift run`: the spikes/ folder of the repo.
    static let root: URL = (Bundle.main.resourceURL?.appending(path: "web") ?? URL(filePath: "/"))
        .standardizedFileURL
    static let devRoot = URL(filePath: #filePath).appending(path: "../../../..").standardizedFileURL
    static var base: URL { FileManager.default.fileExists(atPath: root.path) ? root : devRoot }
    static let index = URL(string: "folio://app/template/index.html")!

    /// The file for a folio:// URL, or nil when the path leaves the web root.
    static func file(for url: URL) -> URL? {
        let file = base.appending(path: url.path).standardizedFileURL
        return file.path.hasPrefix(base.path + "/") ? file : nil
    }

    static func load(_ url: URL?) throws -> (URLResponse, Data) {
        guard let url, let file = file(for: url) else { throw URLError(.fileDoesNotExist) }
        let data = try Data(contentsOf: file)
        let mime = UTType(filenameExtension: file.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
        return (URLResponse(url: url, mimeType: mime, expectedContentLength: data.count, textEncodingName: nil), data)
    }
}

struct FolioSchemeHandler: URLSchemeHandler {
    func reply(for request: URLRequest) -> AsyncThrowingStream<URLSchemeTaskResult, any Error> {
        AsyncThrowingStream { c in
            do {
                let (response, data) = try WebRoot.load(request.url)
                c.yield(.response(response))
                c.yield(.data(data))
                c.finish()
            } catch { c.finish(throwing: error) }
        }
    }
}

final class WKFolioSchemeHandler: NSObject, WKURLSchemeHandler {
    func webView(_ webView: WKWebView, start task: any WKURLSchemeTask) {
        do {
            let (response, data) = try WebRoot.load(task.request.url)
            task.didReceive(response)
            task.didReceive(data)
            task.didFinish()
        } catch { task.didFailWithError(error) }
    }
    func webView(_ webView: WKWebView, stop task: any WKURLSchemeTask) {}
}

// MARK: prewarmed web views

/// Receives "ready" once the template has loaded and the render id after the first painted frame.
@MainActor final class Messages: NSObject, WKScriptMessageHandler {
    var isReady = false
    private var waiting: [CheckedContinuation<Void, Never>] = []
    var onFrame: () -> Void = {}
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.body as? String == "ready" else { return onFrame() }
        isReady = true
        waiting.forEach { $0.resume() }
        waiting = []
    }
    func ready() async {
        if isReady { return }
        await withCheckedContinuation { waiting.append($0) }
    }
}

/// One web view that loads the template before a window needs it.
@MainActor final class Slot {
    let messages = Messages()
    let view: AnyView
    let call: (String, [String: Any]) async throws -> Any?

    init() {
        if useWK {
            let config = WKWebViewConfiguration()
            config.setURLSchemeHandler(WKFolioSchemeHandler(), forURLScheme: "folio")
            config.userContentController.add(messages, name: "folio")
            let web = WKWebView(frame: .zero, configuration: config)
            web.load(URLRequest(url: WebRoot.index))
            view = AnyView(WKView(web: web))
            call = { js, args in try await web.callAsyncJavaScript(js, arguments: args, contentWorld: .page) }
        } else {
            var config = WebPage.Configuration()
            config.urlSchemeHandlers[URLScheme("folio")!] = FolioSchemeHandler()
            config.userContentController.add(messages, name: "folio")
            let page = WebPage(configuration: config)
            _ = page.load(URLRequest(url: WebRoot.index))  // readiness comes from the "ready" message
            view = AnyView(WebView(page))
            call = { js, args in try await page.callJavaScript(js, arguments: args) }
        }
    }

    func render(markdown: String) async throws {
        await messages.ready()
        let html = markdown.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;")
        _ = try await call("return await folioRender(html)", ["html": html])
    }
}

struct WKView: NSViewRepresentable {
    let web: WKWebView
    func makeNSView(context: Context) -> WKWebView { web }
    func updateNSView(_ view: WKWebView, context: Context) {}
}

@MainActor enum Pool {
    static var next: Slot?
    static var windows = 0
    static func prewarm() { if next == nil { next = Slot() } }
    /// Hands out the warm slot; the next one is warmed after the first frame, so it stays out of the measured window.
    static func take() -> Slot {
        let slot = next ?? Slot()
        next = nil
        return slot
    }
}

// MARK: app

struct MarkdownFile: FileDocument {
    static let readableContentTypes = [UTType(importedAs: "net.daringfireball.markdown"), .plainText]
    let text: String
    init(configuration: ReadConfiguration) throws {
        text = String(decoding: configuration.file.regularFileContents ?? Data(), as: UTF8.self)
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { throw CocoaError(.featureUnsupported) }
}

struct Viewer: View {
    let text: String
    @State private var slot: Slot?

    var body: some View {
        ZStack { slot?.view }
            .frame(minWidth: 600, minHeight: 500)
            .onAppear(perform: open)
    }

    private func open() {
        guard slot == nil else { return }
        Pool.windows += 1
        let window = Pool.windows, opened = Date()
        let slot = Pool.take()
        let state = signposter.beginInterval("window", id: signposter.makeSignpostID(), "\(window)")
        slot.messages.onFrame = {
            signposter.endInterval("window", state)
            signposter.emitEvent("firstFrame", "\(window)")
            print("S1 [\(engine)] window \(window): first frame \(ms(since: processStart)) ms after process start, "
                + "\(ms(since: opened)) ms after window open")
            Pool.prewarm()
        }
        self.slot = slot
        Task { do { try await slot.render(markdown: text) } catch { print("S2 [\(engine)] render failed: \(error)") } }
    }
}

/// `--selftest`: S2 without a window. Scheme (template + KaTeX load), JS call and prewarm, then exit.
@MainActor func selftest() async {
    let start = Date()
    let slot = Slot()
    // Without "ready" (CSP, missing file, scheme error) the test must fail instead of hanging.
    let timeout = Task {
        do { try await Task.sleep(for: .seconds(10)) } catch { return }
        print("S2 [\(engine)] timeout: template sent no \"ready\""); exit(1)
    }
    await slot.messages.ready()
    timeout.cancel()
    print("S2 [\(engine)] prewarm: template loaded via folio:// in \(ms(since: start)) ms")
    do {
        try await slot.render(markdown: "```math\nE = mc^2\n```\n")
        let katex = try await slot.call("return document.querySelector('.katex') !== null", [:])
        print("S2 [\(engine)] callJavaScript: KaTeX rendered = \(katex as? Bool ?? false)")
        exit(katex as? Bool == true ? 0 : 1)
    } catch {
        print("S2 [\(engine)] callJavaScript failed: \(error)")
        exit(1)
    }
}

@main
struct WebViewSpike: App {
    init() {
        precondition(WebRoot.file(for: URL(string: "folio://app/../../etc/passwd")!) == nil, "folio:// must stay in the web root")
        if CommandLine.arguments.contains("--selftest") {
            Task { await selftest() }
        } else {
            Pool.prewarm()
        }
    }

    var body: some Scene {
        DocumentGroup(viewing: MarkdownFile.self) { file in Viewer(text: file.document.text) }
    }
}
