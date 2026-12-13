import AppKit
import SwiftTreeSitterLayer
import Testing
@testable import FolioEditor

@Suite struct MarkdownHighlighterTests {
    /// Runs the same layered queries as Neon and returns token name -> highlighted texts.
    func tokens(_ text: String) throws -> [String: [String]] {
        let (markdown, provider) = try MarkdownHighlighter.languages()
        let layer = try LanguageLayer(languageConfig: markdown, configuration: .init(languageProvider: provider))
        _ = layer.replaceContent(with: text)
        let content = LanguageLayer.Content(string: text)
        let all = NSRange(location: 0, length: (text as NSString).length)
        _ = try layer.resolveSublayers(with: content, in: all)
        return try layer.highlights(in: all, provider: content.textProvider)
            .reduce(into: [:]) { $0[$1.name, default: []].append((text as NSString).substring(with: $1.range)) }
    }

    @Test func coversFrontmatterCommonMarkGFMAndFences() throws {
        let tokens = try tokens("""
            ---
            title: Folio
            ---
            # Head

            *emph* **strong** ~~gone~~ [link](https://x.y)

            | a | b |
            |---|---|
            | 1 | 2 |

            - [x] done

            ```mermaid
            graph TD
            ```

            ```swift
            let x = 1
            ```

            """)
        #expect(tokens["property"]?.contains("title") == true)
        #expect(tokens["text.title"]?.contains("Head") == true)
        #expect(tokens["text.emphasis"]?.contains("*emph*") == true)
        #expect(tokens["text.strong"]?.contains("**strong**") == true)
        #expect(tokens["text.strike"]?.contains("~~gone~~") == true)
        #expect(tokens["text.uri"]?.contains("https://x.y") == true)
        #expect(tokens["text.title"]?.contains { $0.contains("| a | b |") } == true)
        #expect(tokens["punctuation.special"]?.contains("[x]") == true)
        #expect(tokens["embedded"] == ["mermaid"])
        #expect(tokens["text.literal"]?.contains("graph TD\n") == true)
        #expect(tokens["text.literal"]?.contains("let x = 1\n") == true)
        // Every token the sample produces has a color, so none clears an enclosing one.
        for name in tokens.keys where name != "none" {
            #expect(MarkdownHighlighter.attributes(for: name)[.foregroundColor] != nil, "\(name)")
        }
    }
}
