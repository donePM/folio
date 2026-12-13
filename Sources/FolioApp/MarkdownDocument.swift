import AppKit
import FolioCore

/// A Markdown file. The class name is referenced by NSDocumentClass in Info.plist.
@objc(MarkdownDocument) final class MarkdownDocument: NSDocument {
    private var cached = Document.render(data: Data())
    /// Edits since the last render; the viewer only needs a new render then.
    private(set) var hasUnrenderedEdits = false
    /// Line ending and BOM of the file as read, written back unchanged.
    private var crlf = false
    private var bom = false
    /// True while the "changed by another application" sheet is open.
    private var asking = false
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
    override var isEntireFileLoaded: Bool { true }

    override func read(from data: Data, ofType typeName: String) throws {
        let doc = Document.render(data: data)
        let text = TextDecoding.decodeUTF8(data)
        // Reads happen on the main thread: canConcurrentlyReadDocuments(ofType:) stays false.
        MainActor.assumeIsolated {
            cached = doc
            source = text
            hasUnrenderedEdits = false
            crlf = text.map(TextDecoding.usesCRLF) ?? false
            bom = TextDecoding.hasBOM(data)
            controllers.forEach { $0.update() }
        }
    }

    override func data(ofType typeName: String) throws -> Data {
        guard let source else { throw CocoaError(.fileWriteInapplicableStringEncoding) }
        return TextDecoding.encodeUTF8(source, crlf: crlf, bom: bom)
    }

    override func writeSafely(to url: URL, ofType typeName: String, for saveOperation: NSDocument.SaveOperationType) throws {
        do {
            try super.writeSafely(to: url, ofType: typeName, for: saveOperation)
        } catch {
            // Temp file + rename fails on some FUSE/SMB/NFS mounts; write in place instead.
            // Not on a full disk, read-only volume or missing permission: the in-place write would truncate the intact file.
            guard saveOperation == .saveOperation, !SaveErrors.forbidsInPlaceWrite(error),
                  FileManager.default.fileExists(atPath: url.path) else { throw error }
            // Saving runs on main: canAsynchronouslyWrite is not overridden.
            try MainActor.assumeIsolated { try data(ofType: typeName) }.write(to: url)
            fileModificationDate = try FileManager.default.attributesOfItem(atPath: url.path)[.modificationDate] as? Date
        }
    }

    func edit(_ text: String) {
        source = text
        hasUnrenderedEdits = true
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
        // Without edits the file on disk wins; with them the user decides, so a change on disk never deletes typing.
        // On failure (file mid-save) the old date stays, so the next poll tries again.
        guard !asking else { return }
        do {
            let date = try FileManager.default.attributesOfItem(atPath: url.path)[.modificationDate] as? Date
            if date != fileModificationDate {
                if !isDocumentEdited {
                    try revert(toContentsOf: url, ofType: type)
                    fileModificationDate = date
                } else if let window = windowForSheet {
                    asking = true
                    let alert = NSAlert()
                    alert.messageText = String(localized: "The file was changed by another application.")
                    alert.addButton(withTitle: String(localized: "Keep My Version"))
                    alert.addButton(withTitle: String(localized: "Use Version on Disk"))
                    alert.beginSheetModal(for: window) { [weak self] response in
                        guard let self else { return }
                        asking = false
                        if response == .alertFirstButtonReturn {
                            fileModificationDate = date // no second question, and ⌘S passes NSDocument's own check
                        } else {
                            // revert sets the date; on failure the old date stays, so the next poll asks again.
                            try? revert(toContentsOf: url, ofType: type)
                        }
                    }
                }
            }
            failures = 0
        } catch {
            failures += 1
        }
    }
}
