import Foundation
import Testing
@testable import FolioCore

@Suite struct HTMLExportTests {
    static let katex = """
        @font-face{font-family:KaTeX_Main;src:url(fonts/KaTeX_Main-Regular.woff2) format("woff2"),\
        url(fonts/KaTeX_Main-Regular.woff) format("woff"),url(fonts/KaTeX_Main-Regular.ttf) format("truetype")}
        """

    static func export(title: String = "Doc", lang: String = "de", body: String = "<p>x</p>") -> String {
        HTMLExport.document(title: title, lang: lang, body: body,
                            css: [(nil, katex), ("(prefers-color-scheme: dark)", ".hljs{color:#fff}")],
                            missingImage: "Bild nicht lesbar",
                            font: { $0 == "KaTeX_Main-Regular.woff2" ? Data([1, 2, 3]) : nil },
                            image: { $0.path == "/Users/a/b c.png" ? Data([1, 2, 3]) : nil })
    }

    @Test func fontsInlined() {
        let html = Self.export()
        #expect(html.contains("src:url(data:font/woff2;base64,AQID) format(\"woff2\")}"))
        #expect(!html.contains("fonts/"))
    }

    @Test func pinnedKatexFontsInlined() throws {
        let dir = URL(filePath: #filePath).appending(path: "../../../web/vendor/katex").standardizedFileURL
        let css = try String(contentsOf: dir.appending(path: "katex.min.css"), encoding: .utf8)
        let out = HTMLExport.inlineFonts(css) { try? Data(contentsOf: dir.appending(path: "fonts").appending(path: $0)) }
        #expect(!out.contains("fonts/"))
        let faces = out.matches(of: /@font-face\{[^}]*\}/)
        #expect(!faces.isEmpty)
        #expect(faces.allSatisfy { $0.output.contains("data:font/woff2;base64,") })
    }

    @Test func noScript() {
        #expect(!Self.export().lowercased().contains("<script"))
    }

    @Test func titleAndLangEscaped() {
        let html = Self.export(title: "<a & b>", lang: "de\"x")
        #expect(html.contains("<title>&lt;a &amp; b&gt;</title>"))
        #expect(html.contains("<html lang=\"de&quot;x\">"))
    }

    @Test func mediaWrapper() {
        #expect(Self.export().contains("@media (prefers-color-scheme: dark) {\n.hljs{color:#fff}\n}"))
    }

    @Test func lightCardOnlyForRenderedDiagrams() {
        let html = Self.export()
        #expect(html.contains(".mermaid:not(.folio-error) { background: #fff; }"))
        #expect(!html.contains(".mermaid { background"))
    }

    @Test func imagesInlined() {
        let html = Self.export(body: "<img src=\"folio://doc/Users/a/b%20c.png\" alt=\"Q\">")
        #expect(html.contains("<img src=\"data:image/png;base64,AQID\" alt=\"Q\">"))
        #expect(!html.contains("folio:"))
    }

    @Test func unreadableImageBecomesPlaceholder() {
        let html = Self.export(body: "<img data-folio-src=\"./x.png\" src=\"folio://doc/Users/a/x.png\" alt=\"A &amp; B\">")
        #expect(html.contains("<span class=\"folio-placeholder\">Bild nicht lesbar: A &amp; B (x.png)</span>"))
        #expect(!html.contains("/Users/"))
    }

    @Test func placeholderAltMasksMarkup() {
        let html = Self.export(body: "<img src=\"folio://doc/Users/a/x.png\" alt=\"<img src=x onerror=alert(1) \">")
        #expect(!html.contains("<img"))
        #expect(html.contains("&lt;img src=x onerror=alert(1) "))
    }

    @Test func placeholderAltWithClosingBracketDropsWholeTag() {
        let html = Self.export(body: "<img src=\"folio://doc/Users/a/x.png\" alt=\"a><script>alert(1)</script>\"><p>after</p>")
        #expect(!html.contains("<script"))
        #expect(html.contains("&lt;script&gt;alert(1)&lt;/script&gt; (x.png)</span><p>after</p>"))
    }

    @Test func srcInsideAltIsIgnored() {
        let html = Self.export(body: "<img alt=\"> src=&quot;folio://x\" src=\"folio://doc/Users/a/b%20c.png\">")
        #expect(html.contains("src=\"data:image/png;base64,AQID\""))
    }

    @Test func missingFontKeepsURL() {
        let css = HTMLExport.inlineFonts("src:url(fonts/X.woff2) format(\"woff2\")", font: { _ in nil })
        #expect(css == "src:url(fonts/X.woff2) format(\"woff2\")")
    }
}
