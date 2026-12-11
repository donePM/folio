import Darwin
import cmark_gfm
import cmark_gfm_extensions

/// Markdown → HTML with cmark-gfm (CommonMark + GFM), raw HTML sanitized (FR-1.13, FR-1.19).
public enum Markdown {
    public static func html(_ text: String, sourcepos: Bool = true) -> String {
        HTMLSanitizer.clean(rawHTML(text, sourcepos: sourcepos))
    }

    // `tagfilter` stays off: dangerous tags are removed by HTMLSanitizer, not shown as text.
    static let extensions = ["table", "strikethrough", "tasklist", "autolink"]

    /// cmark-gfm output without sanitizing (used by the spec tests).
    static func rawHTML(_ text: String, sourcepos: Bool) -> String {
        cmark_gfm_core_extensions_ensure_registered()
        var options = CMARK_OPT_UNSAFE | CMARK_OPT_FOOTNOTES
        if sourcepos { options |= CMARK_OPT_SOURCEPOS }
        guard let parser = cmark_parser_new(options) else { return "" }
        defer { cmark_parser_free(parser) }
        for name in extensions {
            if let ext = cmark_find_syntax_extension(name) { cmark_parser_attach_syntax_extension(parser, ext) }
        }
        text.withCString { cmark_parser_feed(parser, $0, text.utf8.count) }
        guard let doc = cmark_parser_finish(parser) else { return "" }
        defer { cmark_node_free(doc) }
        guard let out = cmark_render_html(doc, options, cmark_parser_get_syntax_extensions(parser)) else { return "" }
        defer { free(out) }
        return String(cString: out)
    }
}
