import AppKit
import Neon
import SwiftTreeSitter
import SwiftTreeSitterLayer
import TreeSitterMarkdown
import TreeSitterMarkdownInline
import TreeSitterYAML

/// Syntax highlighting for the source editor (FR-1.10): tree-sitter Markdown with injections for inline Markdown
/// and YAML frontmatter, styled by Neon. The query files come from the grammar bundles, which
/// `scripts/bundle.sh` copies into `Contents/Resources/` (spike S1).
public enum MarkdownHighlighter {
    /// Block patterns the grammar's highlights.scm lacks: fence content (the grammar marks it @none), the
    /// `latex`/`math`/`mermaid` fence language as its own token, and the GFM table and task list.
    static let blockQuery = """
        (code_fence_content) @text.literal
        (fenced_code_block (info_string (language) @embedded (#any-of? @embedded "latex" "math" "mermaid")))
        (pipe_table_header) @text.title
        (pipe_table_delimiter_row) @punctuation.delimiter
        (pipe_table_row "|" @punctuation.delimiter)
        [(task_list_marker_checked) (task_list_marker_unchecked)] @punctuation.special
        """

    /// GFM strikethrough, missing from the inline grammar's highlights.scm.
    static let inlineQuery = "(strikethrough) @text.strike"

    // TextKit 1: Neon sets temporary attributes, which draw no .font, so headings and strong are not bold (S1).
    // Every visible token needs an entry: an empty one would also clear the color of an enclosing token.
    private static let colors: [(prefix: String, color: NSColor)] = [
        ("text.title", .folioAccent),
        ("text.emphasis", .folioPink),
        ("text.strong", .folioPink),
        ("text.strike", .folioGrey),
        ("embedded", .folioPurple),
        ("text.literal", .folioOrange),
        ("text.uri", .folioBlue),
        ("text.reference", .folioBlue),
        ("property", .folioTeal),
        ("string.escape", .folioGrey),
        ("string", .folioGreen),
        ("number", .folioGreen),
        ("boolean", .folioGreen),
        ("constant", .folioGreen),
        ("type", .folioPurple),
        ("label", .folioPurple),
        ("attribute", .folioPurple),
        ("punctuation", .folioGrey),
        ("comment", .folioGrey),
    ]

    static func attributes(for token: String) -> [NSAttributedString.Key: Any] {
        guard let color = colors.first(where: { token.hasPrefix($0.prefix) })?.color else { return [:] }
        return token == "text.strike" ? [.foregroundColor: color, .strikethroughStyle: NSUnderlineStyle.single.rawValue]
            : [.foregroundColor: color]
    }

    /// The Markdown configuration with our block patterns, and the provider for its injected languages.
    static func languages() throws -> (markdown: LanguageConfiguration, provider: LanguageLayer.LanguageProvider) {
        let markdown = try configuration(tree_sitter_markdown(), name: "Markdown",
                                         bundle: "TreeSitterMarkdown_TreeSitterMarkdown", extra: blockQuery)
        let inline = try configuration(tree_sitter_markdown_inline(), name: "MarkdownInline",
                                       bundle: "TreeSitterMarkdown_TreeSitterMarkdownInline", extra: inlineQuery)
        let yaml = try configuration(tree_sitter_yaml(), name: "YAML", bundle: "TreeSitterYAML_TreeSitterYAML")
        return (markdown, { name in
            switch name {
            case "markdown_inline": inline
            case "yaml": yaml
            default: nil // fence languages have no grammar here
            }
        })
    }

    @MainActor public static func attach(to textView: NSTextView) throws -> TextViewHighlighter {
        let (markdown, provider) = try languages()
        return try TextViewHighlighter(textView: textView, configuration: .init(
            languageConfiguration: markdown,
            attributeProvider: { attributes(for: $0.name) },
            languageProvider: provider,
            locationTransformer: { _ in nil }
        ))
    }

    /// Loads the grammar's queries; `extra` patterns come after its highlights.scm, so their tokens win.
    private static func configuration(_ language: OpaquePointer, name: String, bundle: String,
                                      extra: String = "") throws -> LanguageConfiguration {
        guard let url = queriesURL(bundle) else { throw CocoaError(.fileNoSuchFile, userInfo: [NSFilePathErrorKey: bundle]) }
        let base = try LanguageConfiguration(language, name: name, queriesURL: url)
        guard !extra.isEmpty else { return base }
        let highlights = try String(contentsOf: url.appending(path: "highlights.scm"), encoding: .utf8) + "\n" + extra
        var queries = base.queries
        queries[.highlights] = try Query(language: base.language, data: Data(highlights.utf8))
        return LanguageConfiguration(base.language, name: name, queries: queries)
    }

    /// The bundles sit in Contents/Resources of the app; under `swift test` inside FolioTests.xctest (Swift Build)
    /// or next to it (the native build system, as with the Xcode toolchain in CI).
    private static func queriesURL(_ bundle: String) -> URL? {
        let own = Bundle(for: Token.self)
        return [own.resourceURL, own.bundleURL.deletingLastPathComponent(), Bundle.main.resourceURL].lazy
            .compactMap { $0.flatMap { Bundle(url: $0.appending(path: "\(bundle).bundle")) } }
            .compactMap { $0.url(forResource: "queries", withExtension: nil) }
            .first
    }

    private final class Token {}
}
