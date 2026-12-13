import Foundation
import Testing
import WebKit

/// Serves web/ of the repo as folio://app/ (scripts are only allowed from there by the CSP).
private final class WebDir: NSObject, WKURLSchemeHandler {
    static let root = URL(filePath: #filePath).appending(path: "../../../web").standardizedFileURL

    func webView(_ webView: WKWebView, start task: any WKURLSchemeTask) {
        let url = task.request.url!
        let file = Self.root.appending(path: url.path).standardizedFileURL
        guard url.host == "app", file.path.hasPrefix(Self.root.path + "/"), let data = try? Data(contentsOf: file) else {
            return task.didFailWithError(URLError(.fileDoesNotExist))
        }
        let mime = ["html": "text/html", "js": "text/javascript", "css": "text/css"][file.pathExtension] ?? "application/octet-stream"
        task.didReceive(URLResponse(url: url, mimeType: mime, expectedContentLength: data.count, textEncodingName: "utf-8"))
        task.didReceive(data)
        task.didFinish()
    }

    func webView(_ webView: WKWebView, stop task: any WKURLSchemeTask) {}
}

/// Raw HTML that must neither run nor load anything, in the view and in the export (which has no CSP).
private let hostile = """
    <h1>Titel</h1><h2>Titel</h2><h2>Links</h2>
    <script>alert(1)</script><img src="x" name="createElement" onerror="alert(1)"><iframe src="https://example.com"></iframe>
    <a href="javascript:alert(1)">a</a><a href="java\tscript:alert(1)">b</a><a href="https://example.com">ok</a>
    <base href="folio://doc/"><meta http-equiv="refresh" content="0"><link rel="stylesheet" href="e.css">
    <style>body{display:none}</style><form action="https://example.com"><button>f</button></form>
    <img src="https://example.com/r.png" alt="Remote"><img src="//example.com/r.png">
    <svg><a href="javascript:alert(1)"><text>s</text></a><a xlink:href="evil.html"><text id="x">x</text></a><set attributeName="href" to="javascript:alert(1)"/>
    <title>&lt;img src=x onerror=alert(1)&gt;</title><rect style="fill:url(https://example.com/x)"/></svg>
    <math><mtext href="evil.html" id="m">m</mtext></math>
    <math><mtext><table><mglyph><style><img src=x onerror=alert(1)></style></mglyph></table></mtext></math>
    <p style="background:url(https://example.com/x)">p</p>
    """

/// Returns the offending things in #doc or in the export body, as text; empty means clean.
private let check = """
    await folioRender(html, { base: "folio://doc/" });
    await folioPrepareExport();
    const bad = (root) => [
      ...[...root.querySelectorAll("script, iframe, base, meta, link, style, form, set, animate")].map((e) => e.localName),
      ...[...root.querySelectorAll("*")].flatMap((e) => [...e.attributes]
        .filter((a) => a.name.startsWith("on") || /^\\s*javascript:/i.test(a.value.replace(/\\s/g, "")) || /https?:|\\/\\//i.test(a.name === "href" ? "" : a.value))
        .map((a) => `${e.localName}@${a.name}=${a.value}`)),
    ];
    const t = document.createElement("template");
    t.innerHTML = folioExportBody();
    return JSON.stringify({
      view: bad(doc), export: bad(t.content),
      ids: [...doc.querySelectorAll("h1, h2")].map((h) => h.id),
      exportIds: [...t.content.querySelectorAll("h1, h2")].map((h) => h.id),
      placeholders: doc.querySelectorAll(".folio-placeholder").length,
      clobbered: typeof document.createElement !== "function",
      svgLinkBlocked: !doc.querySelector("#x").dispatchEvent(new MouseEvent("click", { bubbles: true, cancelable: true })),
      mathHref: doc.querySelector("#m").hasAttribute("href"),
      // Click handler as second line of defense: set the href again after sanitize() removed it.
      mathLinkBlocked: (doc.querySelector("#m").setAttribute("href", "evil.html"),
        !doc.querySelector("#m").dispatchEvent(new MouseEvent("click", { bubbles: true, cancelable: true }))),
      openable: ["//evil.com/x.md", "\\\\\\\\evil.com\\\\x.md", "/\\t/evil.com/x.md", "./other.md", "x.mdc", "a.pdf", "file:///tmp/x.md", "javascript:x", ""].map((h) => !!openable(h)),
    });
    """

// WebKit cannot start its content process inside the factory's command sandbox; CI and local runs have none.
@MainActor @Test(.enabled(if: ProcessInfo.processInfo.environment["SANDBOX_RUNTIME"] == nil), .timeLimit(.minutes(1)))
func renderTemplateDropsActiveContent() async throws {
    let web = try await loadTemplate()
    let json = try #require(try await run(web, check, ["html": hostile]))
    let result = try JSONSerialization.jsonObject(with: Data(json.utf8)) as! [String: Any]
    #expect(result["view"] as? [String] == [])
    #expect(result["export"] as? [String] == [])
    #expect(result["ids"] as? [String] == ["titel", "titel-1", "links"])
    #expect(result["exportIds"] as? [String] == ["titel", "titel-1", "links"]) // "links" is in document: must stay an anchor
    #expect(result["placeholders"] as? Int == 3) // remote, network path, missing x
    #expect(result["clobbered"] as? Bool == false) // <img name="createElement"> must not shadow document.createElement
    #expect(result["svgLinkBlocked"] as? Bool == true) // SVG <a xlink:href> must not navigate the view
    #expect(result["mathLinkBlocked"] as? Bool == true) // MathML href must not navigate the view
    #expect(result["mathHref"] as? Bool == false)
    #expect(result["openable"] as? [Bool] == [false, false, false, true, true, true, true, false, false]) // network paths never reach Swift
}

@MainActor private final class Once { var done = false }

/// callAsyncJavaScript ignores task cancellation, so .timeLimit cannot end a script that never settles
/// and the whole test run would hang; this fails the call after 30 s instead.
@MainActor private func run(_ web: WKWebView, _ js: String, _ args: [String: Any] = [:]) async throws -> String? {
    try await withCheckedThrowingContinuation { (cont: CheckedContinuation<String?, Error>) in
        let once = Once()
        web.callAsyncJavaScript(js, arguments: args, in: nil, in: .page) { result in
            guard !once.done else { return }
            once.done = true
            cont.resume(with: Result { try result.get() as? String })
        }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(30))
            guard !once.done else { return }
            once.done = true
            cont.resume(throwing: URLError(.timedOut))
        }
    }
}

@MainActor private func loadTemplate(_ handler: (any WKScriptMessageHandler)? = nil) async throws -> WKWebView {
    let config = WKWebViewConfiguration()
    if let handler { config.userContentController.add(handler, name: "folio") }
    config.setURLSchemeHandler(WebDir(), forURLScheme: "folio")
    let web = WKWebView(frame: CGRect(x: 0, y: 0, width: 800, height: 600), configuration: config)
    web.load(URLRequest(url: URL(string: "folio://app/index.html")!))
    for _ in 0..<200 {
        if try await run(web, "return typeof folioRender") == "function" { break }
        try await Task.sleep(for: .milliseconds(50))
    }
    return web
}

/// Render B (cached), render A, render B again while A's diagram is still rendering: B must stay.
private let staleMermaid = """
    const diagram = (label) => `<pre><code class="language-mermaid">flowchart LR\n  ${label}</code></pre>`;
    await folioRender(diagram("Beta"));
    await renderMermaid(doc.querySelector(".mermaid"));
    await folioRender(diagram("Alpha"));
    const stale = renderMermaid(doc.querySelector(".mermaid"));
    await folioRender(diagram("Beta"));
    await stale;
    return doc.querySelector(".mermaid").textContent;
    """

@MainActor @Test(.enabled(if: ProcessInfo.processInfo.environment["SANDBOX_RUNTIME"] == nil), .timeLimit(.minutes(1)))
func staleMermaidRenderKeepsNewerDiagram() async throws {
    let web = try await loadTemplate()
    let text = try #require(try await run(web, staleMermaid))
    #expect(text.contains("Beta"))
    #expect(!text.contains("Alpha"))
}

/// A quadrantChart with umlauts (mixed-case axis/quadrant keywords, a styled point, a commented-out point) renders, not an error.
private let quadrantUmlauts = """
    const source = ["quadrantChart", "  X-Axis Aufwand niedrig --> Aufwand höher", "  y-axis Nutzen niedrig --> hoch",
      "  Quadrant-1 Später", "  quadrant-2 Prüfen", "  Größe: [0.3, 0.8]", "  Übung:::warm: [0.6, 0.2]",
      "  %% Gelöscht: [0.1, 0.2]", "  classDef warm color: #109060"].join("\\n");
    await folioRender(`<pre><code class="language-mermaid">${source}</code></pre>`);
    const block = doc.querySelector(".mermaid");
    await renderMermaid(block);
    return JSON.stringify([block.className, ...["höher", "Später", "Prüfen", "Größe", "Übung", "Gelöscht"].map((t) => block.textContent.includes(t))]);
    """

@MainActor @Test(.enabled(if: ProcessInfo.processInfo.environment["SANDBOX_RUNTIME"] == nil), .timeLimit(.minutes(1)))
func quadrantChartWithUmlautsRenders() async throws {
    let web = try await loadTemplate()
    let json = try #require(try await run(web, quadrantUmlauts))
    #expect(json == #"["mermaid",true,true,true,true,true,false]"#)
}

/// Tall blocks: a paragraph (line 1), a mermaid diagram (3-5) and a loose list (7, 10). A scroll to a line shows the
/// block it belongs to and reads back as its start, also with the top edge in the gap between two list items.
private let scrollLines = """
    const p = (line) => `<p data-sourcepos="${line}:1-${line}:1" style="height:2000px;margin:20px 0">${line}</p>`;
    const li = (line) => `<li data-sourcepos="${line}:1-${line + 1}:1">${p(line)}</li>`;
    await folioRender(p(1) + '<pre data-sourcepos="3:1-5:3"><code class="language-mermaid">graph TD; A</code></pre>'
      + `<ul data-sourcepos="7:1-11:1">${li(7)}${li(10)}</ul>`);
    doc.querySelector(".mermaid").style.height = "2000px";
    const at = (line) => (folioScrollToLine(line), folioTopLine());
    const gap = () => (scrollTo(0, scrollY + doc.querySelectorAll("li")[1].getBoundingClientRect().top - 5), folioTopLine());
    const focused = () => (folioScrollToLine(10), sourceStart(document.activeElement));
    return JSON.stringify([at(4), at(5), at(10), gap(), focused(), at(1), at(0)]);
    """

@MainActor @Test(.enabled(if: ProcessInfo.processInfo.environment["SANDBOX_RUNTIME"] == nil), .timeLimit(.minutes(1)))
func scrollToSourceLineRoundTrips() async throws {
    let web = try await loadTemplate()
    let json = try #require(try await run(web, scrollLines))
    #expect(json == "[3,3,10,10,10,1,1]")
}

/// Collects what the page posts to the app (window.webkit.messageHandlers.folio).
@MainActor private final class Posted: NSObject, WKScriptMessageHandler {
    var tasks: [String] = []
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        if let pos = (message.body as? [String: Any])?["toggleTask"] as? String { tasks.append(pos) }
    }
}

/// PRD v1: with tasks a task checkbox is enabled, named by its own text, posts its sourcepos and keeps its state
/// (the source decides); without it and in the export it only shows.
private let tasks = """
    const html = '<ul><li data-sourcepos="3:1-5:9"><input type="checkbox" disabled="" /> a\\n  <b>x</b>'
      + '<ul><li data-sourcepos="4:3-4:9"><input type="checkbox" disabled="" /> b</li></ul></li></ul>';
    const click = (box) => box.dispatchEvent(new MouseEvent("click", { bubbles: true, cancelable: true }));
    await folioRender(html, { tasks: true });
    const [outer, inner] = doc.querySelectorAll("input");
    const enabled = [!outer.disabled, outer.getAttribute("aria-label"), inner.getAttribute("aria-label"),
      click(outer), click(inner), outer.checked, folioExportBody().includes("disabled")];
    await folioRender(html);
    return JSON.stringify([...enabled, doc.querySelector("input").disabled, click(doc.querySelector("input"))]);
    """

@MainActor @Test(.enabled(if: ProcessInfo.processInfo.environment["SANDBOX_RUNTIME"] == nil), .timeLimit(.minutes(1)))
func taskCheckboxesToggleOnlyInTheApp() async throws {
    let posted = Posted()
    let web = try await loadTemplate(posted)
    let json = try #require(try await run(web, tasks))
    #expect(json == #"[true,"a x","b",false,false,false,true,true,false]"#)
    _ = try await run(web, "return ''") // a round trip, so every posted message has arrived
    #expect(posted.tasks == ["3:1-5:9", "4:3-4:9"]) // none without tasks
}
