import Foundation
import Testing
@testable import FolioCore

@Suite struct HTMLExportTests {
    static let katex = """
        @font-face{font-family:KaTeX_Main;src:url(fonts/KaTeX_Main-Regular.woff2) format("woff2"),\
        url(fonts/KaTeX_Main-Regular.woff) format("woff"),url(fonts/KaTeX_Main-Regular.ttf) format("truetype")}
        """

    static func export(title: String = "Doc", body: String = "<p>x</p>") -> String {
        HTMLExport.document(title: title, body: body,
                            css: [(nil, katex), ("(prefers-color-scheme: dark)", ".hljs{color:#fff}")],
                            font: { $0 == "KaTeX_Main-Regular.woff2" ? Data([1, 2, 3]) : nil })
    }

    @Test func fontsInlined() {
        let html = Self.export()
        #expect(html.contains("src:url(data:font/woff2;base64,AQID) format(\"woff2\")}"))
        #expect(!html.contains("fonts/"))
    }

    @Test func noScript() {
        #expect(!Self.export().lowercased().contains("<script"))
    }

    @Test func titleEscaped() {
        #expect(Self.export(title: "<a & b>").contains("<title>&lt;a &amp; b&gt;</title>"))
    }

    @Test func mediaWrapper() {
        #expect(Self.export().contains("@media (prefers-color-scheme: dark) {\n.hljs{color:#fff}\n}"))
    }

    @Test func missingFontKeepsURL() {
        let css = HTMLExport.inlineFonts("src:url(fonts/X.woff2) format(\"woff2\")", font: { _ in nil })
        #expect(css == "src:url(fonts/X.woff2) format(\"woff2\")")
    }
}
