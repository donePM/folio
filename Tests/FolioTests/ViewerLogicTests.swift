import Foundation
import Testing
@testable import FolioCore

@Suite struct ViewerLogicTests {
    let root = URL(filePath: "/App/web/")

    @Test func appFilesStayInRoot() {
        #expect(WebResources.file(for: URL(string: "folio://app/index.html")!, appRoot: root)?.path == "/App/web/index.html")
        #expect(WebResources.file(for: URL(string: "folio://app/vendor/k.js")!, appRoot: root)?.path == "/App/web/vendor/k.js")
        #expect(WebResources.file(for: URL(string: "folio://app/../../etc/passwd")!, appRoot: root) == nil)
        #expect(WebResources.file(for: URL(string: "folio://app/%2E%2E/secret")!, appRoot: root) == nil)
        #expect(WebResources.file(for: URL(string: "folio://other/index.html")!, appRoot: root) == nil)
        #expect(WebResources.file(for: URL(string: "file:///App/web/index.html")!, appRoot: root) == nil)
    }

    @Test func docServesImagesOnly() {
        #expect(WebResources.file(for: URL(string: "folio://doc/Users/a/My%20Docs/img/a.PNG")!, appRoot: root)?.path
            == "/Users/a/My Docs/img/a.PNG")
        #expect(WebResources.file(for: URL(string: "folio://doc/tmp/x.svg")!, appRoot: root)?.path == "/tmp/x.svg")
        #expect(WebResources.file(for: URL(string: "folio://doc/Users/a/notes.md")!, appRoot: root) == nil)
        #expect(WebResources.file(for: URL(string: "folio://doc/Users/a/../../etc/passwd")!, appRoot: root) == nil)
        #expect(WebResources.file(for: URL(string: "folio://doc/Users/a/.ssh/id_rsa")!, appRoot: root) == nil)
    }

    @Test func droppedMarkdownFiles() {
        let urls = [URL(filePath: "/a/x.MD"), URL(filePath: "/a/y.pdf"), URL(string: "https://e.com/z.md")!,
                    URL(filePath: "/a/w.mdc"), URL(filePath: "/a/noext")]
        #expect(LinkTarget.markdownFiles(urls) == [URL(filePath: "/a/x.MD"), URL(filePath: "/a/w.mdc")])
    }

    @Test func links() {
        let doc = URL(filePath: "/Users/a/My Docs/readme.md")
        let c = { LinkTarget.classify($0, documentURL: doc) }
        #expect(c("https://example.com/x") == .external(URL(string: "https://example.com/x")!))
        #expect(c("HTTP://example.com") == .external(URL(string: "HTTP://example.com")!))
        #expect(c("mailto:a@b.c") == .external(URL(string: "mailto:a@b.c")!))
        #expect(c("#formeln") == .anchor("formeln"))
        #expect(c("./other.md") == .document(URL(filePath: "/Users/a/My Docs/other.md")))
        #expect(c("../sub%20dir/b.markdown#top") == .document(URL(filePath: "/Users/a/sub dir/b.markdown")))
        #expect(c("c.MDC?x=1") == .document(URL(filePath: "/Users/a/My Docs/c.MDC")))
        #expect(c("file:///tmp/x.md") == .document(URL(filePath: "/tmp/x.md")))
        #expect(c("/tmp/y.md") == .document(URL(filePath: "/tmp/y.md")))
        #expect(c("report.pdf") == .file(URL(filePath: "/Users/a/My Docs/report.pdf")))
        #expect(c("//host/share/x.md") == .ignored)
        #expect(c("javascript:alert(1)") == .ignored)
        #expect(c("data:text/html,x") == .ignored)
        #expect(c("ftp://example.com/x.md") == .ignored)
    }

    @Test func renderArguments() {
        let file = URL(filePath: "/Users/a/My Docs/readme.md")
        let invalid = Viewer.renderArguments(Document.render(data: Data([0x66, 0xFF])), fileURL: file)
        #expect(invalid.html.hasPrefix("<p class=\"folio-placeholder\">"))
        #expect(!invalid.html.dropFirst(30).dropLast(4).contains("<"))
        #expect(invalid.options["base"] as? String == "folio://doc/Users/a/My%20Docs/")
        #expect(invalid.options["fontSize"] == nil)
        let valid = Viewer.renderArguments(Document.render(data: Data("# Hi".utf8)), fileURL: file)
        #expect(valid.html.contains("<h1"))
        #expect((valid.options["strings"] as? [String: String])?.keys.sorted() == ["imageMissing", "remoteImage"])
    }

    @Test func navigationOnlyToTemplateOnce() {
        let t = Viewer.template
        #expect(Viewer.allowsNavigation(to: t, isMainFrame: true, templateLoaded: false))
        #expect(!Viewer.allowsNavigation(to: t, isMainFrame: true, templateLoaded: true))
        #expect(!Viewer.allowsNavigation(to: t, isMainFrame: false, templateLoaded: false))
        #expect(!Viewer.allowsNavigation(to: URL(string: "https://example.com")!, isMainFrame: true, templateLoaded: false))
        #expect(!Viewer.allowsNavigation(to: nil, isMainFrame: true, templateLoaded: false))
    }
}
