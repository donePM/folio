import AppKit
import FolioCore

/// A Markdown file, read only (v0). The class name is referenced by NSDocumentClass in Info.plist.
@objc(MarkdownDocument) final class MarkdownDocument: NSDocument {
    private(set) var rendered = Document.render(data: Data())
    private var poll: Timer?
    /// Failed polls in a row; one is a save in progress, two mean the file is gone or unreadable.
    private var failures = 0 {
        didSet { if isUnavailable != (oldValue >= 2) { controllers.forEach { $0.showAvailability() } } }
    }
    var isUnavailable: Bool { failures >= 2 }
    private var controllers: [DocumentWindowController] { windowControllers.compactMap { $0 as? DocumentWindowController } }

    // Rename or move (presentedItemDidMove): subtitle, image base and relative links follow the new folder.
    override var fileURL: URL? {
        didSet {
            guard fileURL != oldValue else { return } // revert sets the same URL again; read already updated
            Task { @MainActor in self.controllers.forEach { $0.update() } }
        }
    }

    override class var autosavesInPlace: Bool { false }
    override class var writableTypes: [String] { [] }
    override var isEntireFileLoaded: Bool { true }

    override func read(from data: Data, ofType typeName: String) throws {
        let doc = Document.render(data: data)
        // Reads happen on the main thread: canConcurrentlyReadDocuments(ofType:) stays false.
        MainActor.assumeIsolated {
            rendered = doc
            controllers.forEach { $0.update() }
        }
    }

    override func makeWindowControllers() {
        addWindowController(AppDelegate.takeEmptyWindow() ?? DocumentWindowController())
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
        guard let url = fileURL, let type = fileType else { return }
        // v0 has no local edits, so the file on disk always wins. v1 (editor) must ask which version applies.
        // On failure (file mid-save) the old date stays, so the next poll tries again.
        do {
            let date = try FileManager.default.attributesOfItem(atPath: url.path)[.modificationDate] as? Date
            if date != fileModificationDate {
                try revert(toContentsOf: url, ofType: type)
                fileModificationDate = date
            }
            failures = 0
        } catch {
            failures += 1
        }
    }
}
