import Foundation
import UniformTypeIdentifiers

/// FR-1.23: one self-contained HTML file, offline in any browser: styles inline, KaTeX fonts and images as data URLs, no script.
public enum HTMLExport {
    /// `css` in the order of index.html; `media` wraps a sheet like the media attribute of its link.
    /// `font` returns the bytes of a KaTeX font by its name below fonts/, e.g. "KaTeX_Main-Regular.woff2".
    /// `image` returns the bytes of a `folio:` image URL of the viewer; nil turns the image into a placeholder.
    public static func document(title: String, lang: String, body: String, css: [(media: String?, text: String)],
                                missingImage: String = "Image not readable",
                                font: (String) -> Data?, image: (URL) -> Data?) -> String {
        let styles = css.map { sheet in
            let text = inlineFonts(sheet.text, font: font)
            return "<style>\n" + (sheet.media.map { "@media \($0) {\n\(text)\n}" } ?? text) + "\n</style>"
        }
        // Diagrams are always rendered light (folioPrepareExport), so their card stays light in a dark browser; error blocks keep the theme colors.
        return """
            <!doctype html>
            <html lang="\(escape(lang))">
            <head>
            <meta charset="utf-8">
            <title>\(escape(title))</title>
            \(styles.joined(separator: "\n"))
            <style>
            .mermaid:not(.folio-error) { background: #fff; }
            </style>
            </head>
            <body>
            <main id="doc">\(inlineImages(body, missing: missingImage, image: image))</main>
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

    /// `body` is serialized by WebKit: attributes in double quotes, `&` and `"` escaped, `<` and `>` not.
    static func inlineImages(_ body: String, missing: String, image: (URL) -> Data?) -> String {
        // Quoted values match whole, so a `>` inside an attribute cannot end the tag early.
        body.replacing(/<img\b(?:[^>"']|"[^"]*"|'[^']*')*>/) { match in
            let tag = String(match.0)
            var attrs: [String: String] = [:]
            for m in tag.matches(of: /\s([^\s="'>\/]+)="([^"]*)"/) where attrs[String(m.1).lowercased()] == nil {
                attrs[String(m.1).lowercased()] = String(m.2)
            }
            guard let raw = attrs["src"], raw.hasPrefix("folio:") else { return tag }
            let src = raw.replacingOccurrences(of: "&amp;", with: "&")
            if let url = URL(string: src), let data = image(url) {
                let mime = UTType(filenameExtension: url.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
                return tag.replacingOccurrences(of: "src=\"\(raw)\"", with: "src=\"data:\(mime);base64,\(data.base64EncodedString())\"")
            }
            // Like imageMissing() in render.js; the whole tag goes, and the text is masked again.
            let alt = attrs["alt"].flatMap { $0.isEmpty ? nil : $0 }.map {
                escape($0.replacingOccurrences(of: "&quot;", with: "\"").replacingOccurrences(of: "&amp;", with: "&"))
            }
            let name = escape(URL(string: src)?.lastPathComponent ?? "")
            return "<span class=\"folio-placeholder\">\(escape(missing)): \(alt.map { "\($0) (\(name))" } ?? name)</span>"
        }
    }

    static func escape(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
    }
}
