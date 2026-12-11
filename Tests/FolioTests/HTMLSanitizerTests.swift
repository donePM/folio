import Testing
@testable import FolioCore

@Suite struct HTMLSanitizerTests {
    func html(_ md: String) -> String { Markdown.html(md, sourcepos: false) }

    @Test func removesScriptWithContent() {
        let out = html("vorher\n\n<script>alert(1)</script>\n\nnachher")
        #expect(!out.contains("script") && !out.contains("alert"))
        #expect(out.contains("vorher") && out.contains("nachher"))
    }

    @Test func removesEventHandlers() {
        let out = html("<p onclick=\"alert(1)\" ONMOUSEOVER=x class=\"k\">Hi</p>")
        #expect(out.contains("<p class=\"k\">Hi</p>"))
        #expect(!out.lowercased().contains("on"))
    }

    @Test func escapesCDATAInForeignContent() {
        let out = HTMLSanitizer.clean("<svg>\n<![CDATA[><a title=\"]]><img src=x onerror=alert(1)>\">")
        #expect(!out.contains("<![CDATA["))
        #expect(out.contains("&lt;![CDATA["))
    }

    @Test func removesIframe() {
        #expect(!html("<iframe src=\"https://example.com\"></iframe>").contains("iframe"))
    }

    @Test(arguments: [
        "<a href=\"javascript:alert(1)\">x</a>",
        "<a href=\"JavaScript:alert(1)\">x</a>",
        "<a href=\"  java\tscript:alert(1)\">x</a>",
        "<a href=\"&#106;avascript:alert(1)\">x</a>",
        "<a href=\"&#x6A;avascript&colon;alert(1)\">x</a>",
        "<a href=\"java&Tab;script:alert(1)\">x</a>",
        "<a href=javascript:alert(1)>x</a>",
        "<a href='vbscript:x'>x</a>",
        "<a href=\"data:text/html,<script>\">x</a>",
        "[x](javascript:alert(1))",
        "[x](JAVASCRIPT:alert(1))",
        "<a href=\"javascript:\u{FF9E}=1,alert(1)\">x</a>",
        "<a href=\"javascript:\u{0301}alert(1)\">x</a>",
        "<a href=\"data:\u{0301}text/html,x\">x</a>",
    ])
    func removesDangerousURLs(md: String) {
        let out = html(md)
        #expect(!out.contains("href"), "\(out)")
        #expect(out.contains(">x</a>"))
    }

    @Test func keepsDataImageSrcAndSafeLinks() {
        #expect(html("<img src=\"data:image/png;base64,AA\">").contains("src=\"data:image/png;base64,AA\""))
        #expect(html("[x](https://example.com)").contains("href=\"https://example.com\""))
    }

    @Test func keepsHarmlessTags() {
        let md = "<details><summary>Mehr</summary>\n\nH<sub>2</sub>O x<sup>2</sup> <kbd>⌘</kbd><br>\n\n</details>"
        let out = html(md)
        for tag in ["<details>", "<summary>", "<sub>", "<sup>", "<kbd>", "<br>", "</details>"] {
            #expect(out.contains(tag), "\(tag)")
        }
    }

    @Test func nestedTagCannotReassemble() {
        let out = Markdown.html("<scr<script>x</script>ipt>alert(1)</script>", sourcepos: false)
        #expect(!out.contains("<script"), "\(out)")
    }

    @Test func inlineHTMLAcrossNodes() {
        // cmark emits `<script>`, the text and `</script>` as separate inline nodes.
        let out = html("Text <script>alert(**1**)</script> Ende")
        #expect(out == "<p>Text  Ende</p>\n", "\(out)")
    }

    @Test func keepsComments() {
        #expect(html("<!-- Notiz -->").contains("<!-- Notiz -->"))
    }

    @Test func abruptCommentDoesNotHideScript() {
        #expect(!html("<!--><script>alert(1)</script>-->").contains("<script"))
    }

    @Test func rawTextElementCannotSmuggleTag() {
        let out = html("<noframes><p title=\"</noframes><img src=x onerror=alert(1)>\"></p></noframes>")
        #expect(!out.contains("onerror"), "\(out)")
    }

    @Test func removesSrcdocAndSelfClosingScript() {
        #expect(!html("<p srcdoc=\"x\">a</p>").contains("srcdoc"))
        #expect(!html("<script/>alert(1)</script>").contains("alert"))
    }

    @Test(.timeLimit(.minutes(1))) func unclosedTagsStayLinear() {
        let start = ContinuousClock.now
        let out = HTMLSanitizer.clean("<div>\n" + String(repeating: "<a x='", count: 200_000))
        #expect(ContinuousClock.now - start < .seconds(5))
        #expect(out.hasPrefix("<div>\n&lt;a x='") && !out.dropFirst(5).contains("<"))
        let script = HTMLSanitizer.clean("<script>" + String(repeating: "</script x='", count: 200_000))
        #expect(script.isEmpty)
    }

    @Test(.timeLimit(.minutes(1))) func failedTagsStayLinear() {
        let start = ContinuousClock.now
        let out = HTMLSanitizer.clean(String(repeating: "<div b=<a b=", count: 100_000) + "\" x>")
        #expect(ContinuousClock.now - start < .seconds(5))
        #expect(!out.contains("<"))
        let script = HTMLSanitizer.clean("<script>" + String(repeating: "</script b=</script b=", count: 100_000) + "\" x>")
        #expect(script.isEmpty)
    }
}
