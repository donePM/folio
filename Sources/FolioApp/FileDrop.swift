import AppKit
import FolioCore
import WebKit

/// Files dropped on a window open in a window each; only Markdown is accepted. The empty launch window takes the first.
@MainActor enum FileDrop {
    /// nil: no file drag, the view handles it as usual (e.g. text into the editor).
    private static func files(_ info: NSDraggingInfo) -> [URL]? {
        let urls = info.draggingPasteboard.readObjects(forClasses: [NSURL.self],
                                                      options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        return urls.isEmpty ? nil : LinkTarget.markdownFiles(urls)
    }

    static func operation(_ info: NSDraggingInfo) -> NSDragOperation? {
        files(info).map { $0.isEmpty ? [] : .copy }
    }

    static func open(_ info: NSDraggingInfo) -> Bool? {
        guard let files = files(info) else { return nil }
        for url in files {
            NSDocumentController.shared.openDocument(withContentsOf: url, display: true) { _, _, error in
                if let error { Task { @MainActor in NSApp.presentError(error) } }
            }
        }
        return !files.isEmpty
    }
}

/// The viewer would otherwise hand a dropped file to WebKit (blocked navigation, nothing happens).
final class DropWebView: WKWebView {
    override func draggingEntered(_ info: NSDraggingInfo) -> NSDragOperation {
        FileDrop.operation(info) ?? super.draggingEntered(info)
    }
    override func draggingUpdated(_ info: NSDraggingInfo) -> NSDragOperation {
        FileDrop.operation(info) ?? super.draggingUpdated(info)
    }
    override func performDragOperation(_ info: NSDraggingInfo) -> Bool {
        FileDrop.open(info) ?? super.performDragOperation(info)
    }
    override func concludeDragOperation(_ info: NSDraggingInfo?) {
        if let info, FileDrop.operation(info) != nil { return }
        super.concludeDragOperation(info)
    }
}

/// The editor would otherwise insert the dropped file's path into the text.
final class DropTextView: NSTextView {
    override func draggingEntered(_ info: NSDraggingInfo) -> NSDragOperation {
        FileDrop.operation(info) ?? super.draggingEntered(info)
    }
    override func draggingUpdated(_ info: NSDraggingInfo) -> NSDragOperation {
        FileDrop.operation(info) ?? super.draggingUpdated(info)
    }
    override func performDragOperation(_ info: NSDraggingInfo) -> Bool {
        FileDrop.open(info) ?? super.performDragOperation(info)
    }
    override func concludeDragOperation(_ info: NSDraggingInfo?) {
        if let info, FileDrop.operation(info) != nil { return cleanUpAfterDragOperation() }
        super.concludeDragOperation(info)
    }
}
