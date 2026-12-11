import Testing
@testable import FolioCore

@Suite struct MarkdownTests {
    func html(_ md: String) -> String { Markdown.html(md, sourcepos: false) }

    @Test func headings() {
        #expect(html("# Eins\n\n## Zwei") == "<h1>Eins</h1>\n<h2>Zwei</h2>\n")
    }

    @Test func table() {
        let out = html("| a | b |\n|---|---|\n| 1 | 2 |")
        #expect(out.contains("<table>") && out.contains("<th>a</th>") && out.contains("<td>2</td>"))
    }

    @Test func strikethrough() {
        #expect(html("~~weg~~") == "<p><del>weg</del></p>\n")
    }

    @Test func autolink() {
        #expect(html("www.example.com").contains("<a href=\"http://www.example.com\">www.example.com</a>"))
    }

    @Test func footnote() {
        let out = html("Text[^1]\n\n[^1]: Notiz")
        #expect(out.contains("class=\"footnotes\"") && out.contains("Notiz"))
    }

    @Test func taskListIsDisplayOnly() {
        let out = html("- [ ] offen\n- [x] erledigt")
        #expect(out.contains("<input type=\"checkbox\" disabled=\"\" /> offen"))
        #expect(out.contains("<input type=\"checkbox\" checked=\"\" disabled=\"\" /> erledigt"))
    }

    @Test func sourcepos() {
        #expect(Markdown.html("# Titel").contains("data-sourcepos=\"1:1-1:7\""))
    }

    @Test func codeLanguageClasses() {
        #expect(html("```math\nx^2\n```").contains("<code class=\"language-math\">"))
        #expect(html("```mermaid\ngraph TD\n```").contains("<code class=\"language-mermaid\">"))
    }

    @Test func emptyInput() {
        #expect(html("") == "")
    }
}
