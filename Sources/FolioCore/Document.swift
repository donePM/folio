import Foundation

public struct RenderedDocument: Sendable {
    public let html: String
    public let frontmatter: Frontmatter?
    public let isInvalidEncoding: Bool
}

public enum Document {
    /// Render pipeline steps 1–3: decode, split off the frontmatter, Markdown → sanitized HTML.
    public static func render(data: Data) -> RenderedDocument {
        guard let text = TextDecoding.decodeUTF8(data) else {
            return RenderedDocument(html: "", frontmatter: nil, isInvalidEncoding: true)
        }
        let (yaml, body, lines) = Frontmatter.split(text)
        // Blank lines in place of the frontmatter keep data-sourcepos on file lines; CommonMark ignores them.
        let html = Markdown.html(String(repeating: "\n", count: lines) + body)
        return RenderedDocument(html: html, frontmatter: yaml.map(Frontmatter.parse), isInvalidEncoding: false)
    }
}
