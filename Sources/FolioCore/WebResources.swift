import Foundation
import UniformTypeIdentifiers
import WebKit

/// Maps folio:// URLs to files: `folio://app/<path>` below the web root, `folio://doc/<absolute path>` for images only.
public enum WebResources {
    static let imageExtensions: Set<String> = ["png", "jpg", "jpeg", "gif", "webp", "svg", "heic", "bmp", "tiff"]

    public static func file(for url: URL, appRoot: URL) -> URL? {
        guard url.scheme == "folio" else { return nil }
        switch url.host {
        case "app":
            let root = appRoot.standardizedFileURL
            let file = root.appending(path: url.path).standardizedFileURL
            return file.path.hasPrefix(root.path + "/") ? file : nil
        case "doc":
            // The document may show any local image (FR-1.17), but nothing else: no Markdown, keys or HTML.
            let file = URL(filePath: url.path).standardizedFileURL
            return imageExtensions.contains(file.pathExtension.lowercased()) ? file : nil
        default:
            return nil
        }
    }
}

/// Serves folio:// to a WKWebView (app, Quick Look).
public final class FolioSchemeHandler: NSObject, WKURLSchemeHandler {
    let appRoot: URL

    public init(appRoot: URL) { self.appRoot = appRoot }

    public func webView(_ webView: WKWebView, start task: any WKURLSchemeTask) {
        guard let url = task.request.url, let file = WebResources.file(for: url, appRoot: appRoot) else {
            return task.didFailWithError(URLError(.fileDoesNotExist))
        }
        // shortcut: reads on the main thread; a stalled network mount blocks the UI, move off main if that shows up.
        do {
            let data = try Data(contentsOf: file)
            let mime = UTType(filenameExtension: file.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
            task.didReceive(URLResponse(url: url, mimeType: mime, expectedContentLength: data.count, textEncodingName: nil))
            task.didReceive(data)
            task.didFinish()
        } catch {
            task.didFailWithError(error)
        }
    }

    public func webView(_ webView: WKWebView, stop task: any WKURLSchemeTask) {}
}
