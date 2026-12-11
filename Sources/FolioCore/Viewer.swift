import Foundation
import WebKit

/// Shared by the app viewer and the Quick Look preview, so both show and guard the template alike.
public enum Viewer {
    public static let template = URL(string: "folio://app/index.html")!

    /// Arguments of `folioRender(html, options)` in web/render.js, without the app-only `fontSize`.
    public static func renderArguments(_ doc: RenderedDocument, fileURL: URL) -> (html: String, options: [String: Any]) {
        let html = doc.isInvalidEncoding
            ? "<p class=\"folio-placeholder\">\(HTMLExport.escape(String(localized: "This file is not valid UTF-8. Folio shows it once it is saved as UTF-8.")))</p>"
            : doc.html
        let options: [String: Any] = [
            // path(percentEncoded:) of a folder ends in "/", so relative images resolve inside it.
            "base": "folio://doc" + fileURL.deletingLastPathComponent().path(percentEncoded: true),
            "strings": ["imageMissing": String(localized: "Image not readable"),
                        "remoteImage": String(localized: "Remote image not loaded")],
        ]
        return (html, options)
    }

    /// NFR-7: only the first main-frame load of the bundled template; links go through the "open" message.
    public static func allowsNavigation(to url: URL?, isMainFrame: Bool, templateLoaded: Bool) -> Bool {
        !templateLoaded && isMainFrame && url == template
    }
}

/// WKUserContentController keeps its handlers strongly; capture the receiver weakly in `receive`.
public final class ScriptMessageHandler: NSObject, WKScriptMessageHandler {
    private let receive: @MainActor (Any) -> Void
    public init(_ receive: @escaping @MainActor (Any) -> Void) { self.receive = receive }
    public func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        receive(message.body)
    }
}
