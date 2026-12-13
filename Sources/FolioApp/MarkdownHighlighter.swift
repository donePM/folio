import AppKit
import Neon
import SwiftTreeSitter
import TreeSitterMarkdown
import TreeSitterMarkdownInline
import TreeSitterYAML

/// Syntax highlighting for the source editor (FR-1.10): tree-sitter Markdown with injections for inline Markdown
/// and YAML frontmatter, styled by Neon. The query files come from the grammar bundles, which
/// `scripts/bundle.sh` copies into `Contents/Resources/` (spike S1).
enum MarkdownHighlighter {
    private static let markdownBundle = "TreeSitterMarkdown_TreeSitterMarkdown"

    /// Fence content counts as code (the grammar marks it @none); `latex`, `math` and `mermaid` fences get their own token.
    private static let fenceQuery = """
        (code_fence_content) @text.literal
        (fenced_code_block (info_string (language) @embedded (#any-of? @embedded "latex" "math" "mermaid")))
        """

    // TextKit 1: Neon sets temporary attributes, which draw color only and ignore .font, so headings are not bold (S1).
    // System colors follow Light/Dark at draw time.
    private static let colors: [(prefix: String, color: NSColor)] = [
        ("text.title", .folioAccent),
        ("embedded", .systemPurple),
        ("text.literal", .systemOrange),
        ("text.uri", .systemBlue),
        ("text.reference", .systemBlue),
        ("property", .systemTeal),
        ("string.escape", .secondaryLabelColor),
        ("string", .systemGreen),
        ("number", .systemGreen),
        ("boolean", .systemGreen),
        ("constant", .systemGreen),
        ("punctuation", .secondaryLabelColor),
        ("comment", .secondaryLabelColor),
    ]

    @MainActor static func attach(to textView: NSTextView) throws -> TextViewHighlighter {
        let markdown = try LanguageConfiguration(tree_sitter_markdown(), name: "Markdown", bundleName: markdownBundle)
        let inline = try LanguageConfiguration(tree_sitter_markdown_inline(), name: "MarkdownInline",
                                               bundleName: "TreeSitterMarkdown_TreeSitterMarkdownInline")
        let yaml = try LanguageConfiguration(tree_sitter_yaml(), name: "YAML", bundleName: "TreeSitterYAML_TreeSitterYAML")

        guard let url = Bundle.main.url(forResource: markdownBundle, withExtension: "bundle")
            .flatMap(Bundle.init(url:))?.url(forResource: "highlights", withExtension: "scm", subdirectory: "queries")
        else { throw CocoaError(.fileNoSuchFile) }
        // Our patterns come last, so their tokens are applied over the grammar's.
        let highlights = try String(contentsOf: url, encoding: .utf8) + "\n" + fenceQuery
        var queries = markdown.queries
        queries[.highlights] = try Query(language: markdown.language, data: Data(highlights.utf8))

        let configuration = TextViewHighlighter.Configuration(
            languageConfiguration: LanguageConfiguration(markdown.language, name: markdown.name, queries: queries),
            attributeProvider: { token in
                colors.first { token.name.hasPrefix($0.prefix) }.map { [.foregroundColor: $0.color] } ?? [:]
            },
            languageProvider: { name in
                switch name {
                case "markdown_inline": inline
                case "yaml": yaml
                default: nil // fence languages have no grammar here
                }
            },
            locationTransformer: { _ in nil }
        )
        return try TextViewHighlighter(textView: textView, configuration: configuration)
    }
}
