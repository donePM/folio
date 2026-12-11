import AppKit
import FolioCore

/// A Markdown file, read only (v0). The class name is referenced by NSDocumentClass in Info.plist.
@objc(MarkdownDocument) final class MarkdownDocument: NSDocument {
    private(set) var rendered = Document.render(data: Data())
    private var poll: Timer?

    override class var autosavesInPlace: Bool { false }
    override class var writableTypes: [String] { [] }
    override var isEntireFileLoaded: Bool { true }

    override func read(from data: Data, ofType typeName: String) throws {
        let doc = Document.render(data: data)
        // Reads happen on the main thread: canConcurrentlyReadDocuments(ofType:) stays false.
        MainActor.assumeIsolated {
            rendered = doc
            for case let controller as DocumentWindowController in windowControllers { controller.update() }
        }
    }

    override func makeWindowControllers() {
        addWindowController(DocumentWindowController())
        // FR-1.5: NSFilePresenter misses changes on SMB, NFS and FUSE; polling finds them within 2 s.
        poll = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.reloadIfChanged() }
        }
    }

    override func close() {
        poll?.invalidate()
        super.close()
    }

    nonisolated override func presentedItemDidChange() {
        Task { @MainActor in self.reloadIfChanged() }
    }

    // shortcut: stats the file on the main thread; a hanging mount stalls the UI, move off main if that shows up.
    private func reloadIfChanged() {
        guard let url = fileURL, let type = fileType,
              let date = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date,
              date != fileModificationDate else { return }
        // v0 has no local edits, so the file on disk always wins. v1 (editor) must ask which version applies.
        // On failure (file mid-save) the old date stays, so the next poll tries again.
        do {
            try revert(toContentsOf: url, ofType: type)
            fileModificationDate = date
        } catch {}
    }
}
