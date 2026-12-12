import AppKit
import FolioCore

/// A Markdown file, read only (v0). The class name is referenced by NSDocumentClass in Info.plist.
@objc(MarkdownDocument) final class MarkdownDocument: NSDocument {
    private var cached = Document.render(data: Data())
    /// Edits since the last render; the viewer only needs a new render then.
    private(set) var hasUnrenderedEdits = false
    /// Edits not on disk; while true, a change of the file on disk does not replace them.
    private var hasLocalEdits = false
    /// Rendered on demand after an edit, so typing does not pay for a render per keystroke (NFR-2).
    var rendered: RenderedDocument {
        if hasUnrenderedEdits, let source { cached = Document.render(data: Data(source.utf8)) }
        hasUnrenderedEdits = false
        return cached
    }
    /// The source text for the editor; nil if the file is not valid UTF-8 (the editor then stays read only).
    private(set) var source: String? = ""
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
        let text = TextDecoding.decodeUTF8(data)
        // Reads happen on the main thread: canConcurrentlyReadDocuments(ofType:) stays false.
        MainActor.assumeIsolated {
            cached = doc
            source = text
            hasUnrenderedEdits = false
            hasLocalEdits = false
            controllers.forEach { $0.update() }
        }
    }

    // shortcut: edits live only in memory, saving comes with FR-1.3B/1.5B
    func edit(_ text: String) {
        source = text
        hasUnrenderedEdits = true
        hasLocalEdits = true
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
        // Without local edits the file on disk wins. With them the edits stay, so a change on disk never deletes typing.
        // shortcut: the disk version is ignored while there are local edits, ask which version applies with FR-1.5B.
        // On failure (file mid-save) the old date stays, so the next poll tries again.
        do {
            let date = try FileManager.default.attributesOfItem(atPath: url.path)[.modificationDate] as? Date
            if date != fileModificationDate {
                if !hasLocalEdits { try revert(toContentsOf: url, ofType: type) }
                fileModificationDate = date
            }
            failures = 0
        } catch {
            failures += 1
        }
    }
}
