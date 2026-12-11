// Spike S6: prints spikes/fixtures/print.md through the shared template with NSPrintOperation into build/s6.pdf,
// then checks with PDFKit that no table row and no Mermaid node is split across two pages.
// Build and run from the repo root, see docs/spikes/S0-6.md.
import AppKit
import PDFKit
import UniformTypeIdentifiers
import WebKit

let spikes = URL(filePath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "spikes", directoryHint: .isDirectory)
let pdf = URL(filePath: CommandLine.arguments.count > 2 ? CommandLine.arguments[2] : "build/s6.pdf")

/// folio://app/<path> serves spikes/<path>, the layout the template expects (template/, vendor/).
final class SchemeHandler: NSObject, WKURLSchemeHandler {
    func webView(_ webView: WKWebView, start task: any WKURLSchemeTask) {
        let root = spikes.standardizedFileURL
        let file = root.appending(path: task.request.url?.path ?? "").standardizedFileURL
        guard let url = task.request.url, file.path.hasPrefix(root.path + "/"), let data = try? Data(contentsOf: file) else {
            return task.didFailWithError(URLError(.fileDoesNotExist))
        }
        let mime = UTType(filenameExtension: file.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
        task.didReceive(URLResponse(url: url, mimeType: mime, expectedContentLength: data.count, textEncodingName: nil))
        task.didReceive(data)
        task.didFinish()
    }
    func webView(_ webView: WKWebView, stop task: any WKURLSchemeTask) {}
}

final class Messages: NSObject, WKScriptMessageHandler {
    var onMessage: (Any) -> Void = { _ in }
    func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage) { onMessage(m.body) }
}

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("S6 error: \(message)\n".utf8))
    exit(1)
}

/// Page indexes on which each marker occurs. A marker on two pages means its block was cut by a page break.
func pages(of markers: [String], in document: PDFDocument) -> [String: [Int]] {
    var found: [String: [Int]] = [:]
    for i in 0..<document.pageCount {
        let text = document.page(at: i)?.string ?? ""
        for m in markers where text.contains(m) { found[m, default: []].append(i) }
    }
    return found
}

@MainActor func run() async throws {
    let messages = Messages()
    let config = WKWebViewConfiguration()
    config.setURLSchemeHandler(SchemeHandler(), forURLScheme: "folio")
    config.userContentController.add(messages, name: "folio")
    let web = WKWebView(frame: NSRect(x: 0, y: 0, width: 800, height: 1000), configuration: config)
    // The print operation needs a view inside a window; the window is never shown.
    let window = NSWindow(contentRect: web.frame, styleMask: [.titled], backing: .buffered, defer: false)
    window.contentView = web

    let text = try String(contentsOf: spikes.appending(path: "fixtures/print.md"), encoding: .utf8)
    let html = text.replacingOccurrences(of: "&", with: "&amp;")
        .replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;")
    await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
        messages.onMessage = { if $0 as? String == "ready" { messages.onMessage = { _ in }; c.resume() } }
        web.load(URLRequest(url: URL(string: "folio://app/template/index.html")!))
    }
    // folioRender resolves after the last Mermaid diagram: that is the ready signal for printing.
    let svgs = try await web.callAsyncJavaScript(
        "await folioRender(html); return document.querySelectorAll('.mermaid svg').length",
        arguments: ["html": html], contentWorld: .page) as? Int ?? 0
    guard svgs == 3 else { fail("expected 3 Mermaid SVGs, got \(svgs)") }

    try? FileManager.default.removeItem(at: pdf)
    try FileManager.default.createDirectory(at: pdf.deletingLastPathComponent(), withIntermediateDirectories: true)
    let info = NSPrintInfo(dictionary: [.jobSavingURL: pdf])
    info.jobDisposition = .save
    info.paperSize = NSSize(width: 595, height: 842)  // A4 in points
    info.horizontalPagination = .fit
    info.verticalPagination = .automatic
    let operation = web.printOperation(with: info)
    operation.showsPrintPanel = false
    operation.showsProgressPanel = false
    // WebKit paginates only with a non-empty view frame; without it the PDF stays blank.
    operation.view?.frame = web.bounds
    await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
        operation.runModal(for: window, delegate: nil, didRun: nil, contextInfo: nil)
        // runModal returns at once; poll for the finished file.
        Task { @MainActor in
            while PDFDocument(url: pdf).map({ $0.pageCount == 0 }) ?? true { try? await Task.sleep(for: .milliseconds(100)) }
            c.resume()
        }
    }

    guard let document = PDFDocument(url: pdf) else { fail("no PDF at \(pdf.path)") }
    let rows = (1...220).map { String(format: "R%03d Ende", $0) }
    let nodes = (1...3).flatMap { d in (1...10).map { String(format: "Diagramm %d Knoten %02d", d, $0) } }
    let found = pages(of: rows + nodes, in: document)
    let missing = (rows + nodes).filter { found[$0] == nil }
    let split = (rows + nodes).filter { (found[$0]?.count ?? 0) > 1 }
    print("S6 pages \(document.pageCount), svgs \(svgs), missing \(missing.count), split \(split.count)")
    for m in split { print("  split: \(m) on pages \(found[m]!.map { $0 + 1 })") }
    for m in missing.prefix(10) { print("  missing: \(m)") }
    exit(split.isEmpty && missing.isEmpty ? 0 : 2)
}

let app = NSApplication.shared
app.setActivationPolicy(.prohibited)
// Without a WebContent process (e.g. inside another sandbox) WebKit never answers; fail instead of hanging.
DispatchQueue.main.asyncAfter(deadline: .now() + 60) { fail("timeout after 60 s, no ready signal or no PDF") }
Task { @MainActor in
    do { try await run() } catch { fail("\(error)") }
}
app.run()
