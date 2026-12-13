import Foundation

/// What a click on a link in the viewer does (FR-1.18).
public enum LinkTarget: Equatable, Sendable {
    case external(URL)
    case document(URL)
    case file(URL)
    case anchor(String)
    case ignored

    static let markdownExtensions: Set<String> = ["md", "markdown", "mdc"]

    /// The Markdown files among dropped URLs, in drop order; everything else is ignored.
    public static func markdownFiles(_ urls: [URL]) -> [URL] {
        urls.filter { $0.isFileURL && markdownExtensions.contains($0.pathExtension.lowercased()) }
    }

    /// `href` as written in the document; relative paths resolve against the folder of `documentURL`.
    public static func classify(_ href: String, documentURL: URL) -> LinkTarget {
        if href.hasPrefix("#") { return .anchor(String(href.dropFirst())) }
        guard let url = URL(string: href, relativeTo: documentURL.deletingLastPathComponent())?.absoluteURL else {
            return .ignored
        }
        switch url.scheme?.lowercased() {
        case "http", "https", "mailto":
            return .external(url)
        case "file":
            // "//host/x.md" is a network path, not a file next to the document.
            guard url.host(percentEncoded: false).map({ $0.isEmpty || $0 == "localhost" }) ?? true else { return .ignored }
            let file = URL(filePath: url.path(percentEncoded: false)) // drops ?query and #fragment
            return markdownExtensions.contains(file.pathExtension.lowercased()) ? .document(file) : .file(file)
        default:
            return .ignored
        }
    }
}
