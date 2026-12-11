import Foundation

/// FR-1.23: one self-contained HTML file, offline in any browser: styles inline, KaTeX fonts as data URLs, no script.
public enum HTMLExport {
    /// `css` in the order of index.html; `media` wraps a sheet like the media attribute of its link.
    /// `font` returns the bytes of a KaTeX font by its name below fonts/, e.g. "KaTeX_Main-Regular.woff2".
    public static func document(title: String, body: String, css: [(media: String?, text: String)],
                                font: (String) -> Data?) -> String {
        let styles = css.map { sheet in
            let text = inlineFonts(sheet.text, font: font)
            return "<style>\n" + (sheet.media.map { "@media \($0) {\n\(text)\n}" } ?? text) + "\n</style>"
        }
        return """
            <!doctype html>
            <html>
            <head>
            <meta charset="utf-8">
            <title>\(escape(title))</title>
            \(styles.joined(separator: "\n"))
            </head>
            <body>
            <main id="doc">\(body)</main>
            </body>
            </html>

            """
    }

    /// Drops the woff/ttf fallbacks and embeds each woff2 (all three browsers read woff2).
    static func inlineFonts(_ css: String, font: (String) -> Data?) -> String {
        css.replacing(/,\s*url\(["']?fonts\/[^)"']+\.(?:woff|ttf)["']?\)\s*format\(["'](?:woff|truetype)["']\)/, with: "")
            .replacing(/url\(["']?fonts\/([^)"']+\.woff2)["']?\)/) { match in
                guard let data = font(String(match.1)) else { return String(match.0) }
                return "url(data:font/woff2;base64,\(data.base64EncodedString()))"
            }
    }

    static func escape(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }
}
