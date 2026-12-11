import Foundation
import Testing
@testable import FolioCore

@Suite struct DocumentTests {
    @Test func bomIsDropped() {
        let doc = Document.render(data: Data([0xEF, 0xBB, 0xBF]) + Data("# Hi".utf8))
        #expect(!doc.isInvalidEncoding && doc.html.contains(">Hi</h1>"))
    }

    @Test func invalidBytes() {
        let doc = Document.render(data: Data([0x23, 0x20, 0xFF, 0xFE]))
        #expect(doc.isInvalidEncoding && doc.html.isEmpty && doc.frontmatter == nil)
        #expect(TextDecoding.decodeUTF8(Data([0xC3])) == nil)
    }

    @Test func sourceposCountsFrontmatterLines() {
        let doc = Document.render(data: Data("---\na: 1\n---\n\n# Titel\n".utf8))
        #expect(doc.html.contains("<h1 data-sourcepos=\"5:1-5:7\">"))
        #expect(doc.frontmatter == .entries([.init(key: "a", value: .text("1"))]))
    }
}
