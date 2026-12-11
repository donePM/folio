import AppKit
import FolioCore
import UniformTypeIdentifiers

/// FR-1.23 HTML export, FR-1.24 PDF export and printing.
@MainActor enum Export {
    static func html(_ viewer: ViewerController, title: String, source: URL, window: NSWindow) async {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.html]
        panel.nameFieldStringValue = source.deletingPathExtension().lastPathComponent
        guard await panel.beginSheetModal(for: window) == .OK, let url = panel.url else { return }
        do {
            let root = ViewerController.appRoot
            func read(_ path: String) throws -> String { try String(contentsOf: root.appending(path: path), encoding: .utf8) }
            // Same order and media as the links in web/index.html.
            let css: [(media: String?, text: String)] = [
                (nil, try read("vendor/katex/katex.min.css")),
                ("print, (prefers-color-scheme: light)", try read("vendor/highlight/github.min.css")),
                ("not print and (prefers-color-scheme: dark)", try read("vendor/highlight/github-dark.min.css")),
                (nil, try read("folio.css")),
            ]
            let (body, lang) = try await viewer.exportBody()
            let html = HTMLExport.document(title: title, lang: lang, body: body, css: css,
                                           missingImage: String(localized: "Image not readable"),
                                           font: { try? Data(contentsOf: root.appending(path: "vendor/katex/fonts").appending(path: $0)) },
                                           image: { WebResources.file(for: $0, appRoot: root).flatMap { try? Data(contentsOf: $0) } })
            try html.write(to: url, atomically: true, encoding: .utf8)
        } catch {
            window.presentError(error)
        }
    }

    /// Prints with the print panel, or with `pdf` saves straight into that file without any panel.
    static func print(_ viewer: ViewerController, window: NSWindow, pdf: URL? = nil) async {
        defer { viewer.endExport() }
        do { try await viewer.prepareExport() } catch { window.presentError(error); return } // light Mermaid
        let info = NSPrintInfo.shared.copy() as! NSPrintInfo
        info.paperSize = NSSize(width: 595, height: 842) // A4 in points
        info.topMargin = 42; info.bottomMargin = 42; info.leftMargin = 42; info.rightMargin = 42
        info.horizontalPagination = .fit
        info.verticalPagination = .automatic
        if let pdf {
            info.jobDisposition = .save
            info.dictionary()[NSPrintInfo.AttributeKey.jobSavingURL] = pdf
        }
        let operation = viewer.printOperation(info)
        operation.showsPrintPanel = pdf == nil
        operation.showsProgressPanel = pdf == nil
        // The colors are light already: folio.css and the highlight styles switch on @media print.
        let success = await withCheckedContinuation { (done: CheckedContinuation<Bool, Never>) in
            let delegate = PrintDone { done.resume(returning: $0) }
            operation.runModal(for: window, delegate: delegate,
                               didRun: #selector(PrintDone.printOperationDidRun(_:success:contextInfo:)), contextInfo: nil)
            objc_setAssociatedObject(operation, &PrintDone.key, delegate, .OBJC_ASSOCIATION_RETAIN) // runModal does not retain it
        }
        if let pdf, !success { window.presentError(CocoaError(.fileWriteUnknown, userInfo: [NSURLErrorKey: pdf])) }
    }

    static func pdf(_ viewer: ViewerController, source: URL, window: NSWindow) async {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        panel.nameFieldStringValue = source.deletingPathExtension().lastPathComponent
        guard await panel.beginSheetModal(for: window) == .OK, let url = panel.url else { return }
        await print(viewer, window: window, pdf: url)
    }
}

private final class PrintDone: NSObject {
    nonisolated(unsafe) static var key = 0
    let done: (Bool) -> Void
    init(_ done: @escaping (Bool) -> Void) { self.done = done }
    @objc func printOperationDidRun(_ operation: NSPrintOperation, success: Bool, contextInfo: UnsafeMutableRawPointer?) { done(success) }
}
