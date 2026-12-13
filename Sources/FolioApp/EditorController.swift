import AppKit
import FolioCore
import FolioEditor
import Neon

/// The source editor (FR-1.10): NSTextView with TextKit 1 for undo, find bar, spelling, IME and dictation.
final class EditorController: NSViewController, NSTextViewDelegate {
    let textView: NSTextView = DropTextView(usingTextLayoutManager: false)
    /// Reports every user edit with the new text.
    var onChange: ((String) -> Void)?
    // Own undo stack, also the document's: its undo groups drive the document's change count.
    let undo = UndoManager()
    private var observations: [NSKeyValueObservation] = []
    private var highlighter: TextViewHighlighter?
    // Git marks (FR-1.27): HEAD text of the file, the git files that change on commit/checkout, and their last mtimes.
    private var fileURL: URL?
    private var baseline: GitBaseline.Baseline = .off
    private var watch: [URL] = []
    private var stamps: [Date?] = []
    private var loadTask: Task<Void, Never>?
    private var diffTask: Task<Void, Never>?
    private var diffing: Task<[Int: GitMark], Never>? // the one diff that runs; detached, so a cancel cannot stop it
    private var ruler: LineNumberRuler? { (view as? NSScrollView)?.verticalRulerView as? LineNumberRuler }

    override func loadView() {
        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 800, height: 750))
        scroll.hasVerticalScroller = true
        scroll.borderType = .noBorder
        textView.frame = scroll.contentView.bounds
        textView.autoresizingMask = [.width]
        textView.isVerticallyResizable = true
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
        textView.textContainer?.widthTracksTextView = true
        textView.textContainerInset = NSSize(width: 8, height: 12)
        textView.isRichText = false
        textView.importsGraphics = false
        textView.allowsUndo = true
        textView.usesFindBar = true
        textView.isIncrementalSearchingEnabled = true
        textView.isContinuousSpellCheckingEnabled = true
        // Markdown source: no smart quotes, dashes or text replacements.
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isEditable = false // until a document with valid UTF-8 arrives
        textView.delegate = self
        textView.setAccessibilityLabel(String(localized: "Source"))
        scroll.documentView = textView
        scroll.verticalRulerView = LineNumberRuler(textView: textView)
        scroll.hasVerticalRuler = true
        view = scroll
        // Attached once: it follows every later text change through the text storage, also those of show(_:).
        do { highlighter = try MarkdownHighlighter.attach(to: textView) } catch { NSLog("Folio: no syntax highlighting: \(error)") }
        applySettings()
        // FR-1.10, FR-1.12: a change in the settings or a zoom in any window applies to all windows at once.
        observations = [
            UserDefaults.standard.observe(\.editorFontSize) { [weak self] _, _ in
                Task { @MainActor in self?.applySettings() }
            },
            UserDefaults.standard.observe(\.editorLineNumbers) { [weak self] _, _ in
                Task { @MainActor in self?.applySettings() }
            },
            UserDefaults.standard.observe(\.editorGitMarkers) { [weak self] _, _ in
                Task { @MainActor in self?.loadBaseline() }
            },
        ]
        // shortcut: polling instead of FSEvents, switch over if many open windows show load.
        Task { [weak self] in
            while true {
                try? await Task.sleep(for: .seconds(1))
                guard let self else { return }
                await self.checkRepository()
            }
        }
    }

    private func applySettings() {
        textView.font = .monospacedSystemFont(ofSize: EditorSettings.fontSize(), weight: .regular)
        (view as? NSScrollView)?.rulersVisible = EditorSettings.showsLineNumbers()
        (view as? NSScrollView)?.verticalRulerView?.needsDisplay = true
    }

    /// Shows the source; nil (invalid UTF-8) shows the viewer's explanation, read only (WCAG 3.3.1).
    /// Keeps undo and cursor when the text did not change (a reload of the same content).
    func show(_ text: String?, fileURL: URL?) {
        textView.isEditable = text != nil
        if fileURL != self.fileURL { self.fileURL = fileURL; baseline = .off; loadBaseline() } // never diff against the old file
        let shown = text ?? String(localized: "This file is not valid UTF-8. Folio shows it once it is saved as UTF-8.")
        defer { updateMarks() }
        guard textView.string != shown else { return }
        textView.string = shown
        textView.textColor = text == nil ? .secondaryLabelColor : .textColor
        undo.removeAllActions() // the old steps refer to the replaced text
        ruler?.invalidateLines() // no didChange for code edits
    }

    // MARK: Git marks (FR-1.27); git and the diff run in the background, opening and typing never wait.

    /// Fetches the HEAD text of the file once; off when the setting is off or there is no file.
    private func loadBaseline() {
        loadTask?.cancel()
        guard let url = fileURL, EditorSettings.showsGitMarkers() else {
            baseline = .off
            watch = []
            updateMarks()
            return
        }
        loadTask = Task { [weak self] in
            let (baseline, watch) = await GitBaseline.load(for: url)
            let stamps = await Self.stamps(of: watch)
            guard let self, !Task.isCancelled, self.fileURL == url else { return }
            (self.baseline, self.watch, self.stamps) = (baseline, watch, stamps)
            self.updateMarks()
        }
    }

    /// Diffs the current text, unsaved edits included, 150 ms after the last edit; a newer call drops an older result.
    /// At most one diff runs: a new one waits for the running one, so long diffs of big files never pile up.
    private func updateMarks() {
        diffTask?.cancel()
        let base: String?
        switch baseline {
        case .text(let text) where textView.isEditable: base = text
        case .untracked where textView.isEditable: base = nil
        default:
            ruler?.marks = [:]
            return
        }
        let text = textView.string
        diffTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(150))
            _ = await self?.diffing?.value
            guard let self, !Task.isCancelled else { return }
            let diffing = Task.detached(priority: .userInitiated) { GitDiff.marks(base: base, current: text) }
            self.diffing = diffing
            let marks = await diffing.value
            guard !Task.isCancelled else { return }
            self.ruler?.marks = marks
        }
    }

    /// A commit, checkout or branch switch changes `.git/HEAD` or `.git/index`: then the baseline is fetched again.
    private func checkRepository() async {
        guard !watch.isEmpty else { return }
        let watch = watch
        let now = await Self.stamps(of: watch)
        guard watch == self.watch, now != stamps else { return }
        stamps = now
        loadBaseline()
    }

    // Read off the main thread: the repository may sit on a slow network drive.
    private nonisolated static func stamps(of files: [URL]) async -> [Date?] {
        await Task.detached {
            files.map { try? FileManager.default.attributesOfItem(atPath: $0.path)[.modificationDate] as? Date }
        }.value
    }

    // MARK: Scroll position across the switch (FR-1.9)
    // Both use the container top at the visible top, so a line scrolled to is read back as the same line.

    /// 1-based source line at the top of the visible area.
    var topLine: Int {
        guard let layout = textView.layoutManager, let container = textView.textContainer else { return 1 }
        let glyph = layout.glyphIndex(for: NSPoint(x: 0, y: textView.visibleRect.minY), in: container)
        return SourceLines(textView.string).line(at: layout.characterIndexForGlyph(at: glyph))
    }

    /// Puts the 1-based line at the top, below the text inset; a caret out of view moves there (WCAG 2.4.3).
    func scroll(toLine line: Int) {
        guard let layout = textView.layoutManager, let container = textView.textContainer, layout.numberOfGlyphs > 0 else { return }
        let offset = SourceLines(textView.string).offset(ofLine: line)
        let glyph = min(layout.glyphIndexForCharacter(at: offset), layout.numberOfGlyphs - 1)
        textView.scroll(NSPoint(x: 0, y: layout.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil).minY))
        let shown = layout.characterRange(forGlyphRange: layout.glyphRange(forBoundingRect: textView.visibleRect, in: container),
                                          actualGlyphRange: nil)
        if !NSLocationInRange(textView.selectedRange().location, shown) { textView.setSelectedRange(NSRange(location: offset, length: 0)) }
    }

    func undoManager(for view: NSTextView) -> UndoManager? { undo }

    /// Toggles the task checkbox of the list item at `sourcepos` like a typed edit: undo step, onChange, git marks.
    func toggleTask(sourcepos: String) -> Bool {
        guard textView.isEditable, let (range, replacement) = TaskList.toggle(in: textView.string, sourcepos: sourcepos) else { return false }
        textView.breakUndoCoalescing() // its own undo step, not merged with the typing before
        guard textView.shouldChangeText(in: range, replacementString: replacement) else { return false }
        textView.replaceCharacters(in: range, with: replacement)
        textView.didChangeText()
        undo.setActionName(replacement == "x" ? String(localized: "Check Task") : String(localized: "Uncheck Task"))
        return true
    }

    func textDidChange(_ notification: Notification) {
        onChange?(textView.string)
        updateMarks()
    }
}
