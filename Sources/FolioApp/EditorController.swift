import AppKit
import FolioCore
import FolioEditor
import Neon

/// The source editor (FR-1.10): NSTextView with TextKit 1 for undo, find bar, spelling, IME and dictation.
final class EditorController: NSViewController, NSTextViewDelegate {
    let textView = NSTextView(usingTextLayoutManager: false)
    /// Reports every user edit with the new text.
    var onChange: ((String) -> Void)?
    // Own undo stack: the document's one would mark it edited, but saving only comes with FR-1.5B.
    let undo = UndoManager()
    private var observations: [NSKeyValueObservation] = []
    private var highlighter: TextViewHighlighter?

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
        ]
    }

    private func applySettings() {
        textView.font = .monospacedSystemFont(ofSize: EditorSettings.fontSize(), weight: .regular)
        (view as? NSScrollView)?.rulersVisible = EditorSettings.showsLineNumbers()
        (view as? NSScrollView)?.verticalRulerView?.needsDisplay = true
    }

    /// Shows the source; nil (invalid UTF-8) shows the viewer's explanation, read only (WCAG 3.3.1).
    /// Keeps undo and cursor when the text did not change (a reload of the same content).
    func show(_ text: String?) {
        textView.isEditable = text != nil
        let shown = text ?? String(localized: "This file is not valid UTF-8. Folio shows it once it is saved as UTF-8.")
        guard textView.string != shown else { return }
        textView.string = shown
        textView.textColor = text == nil ? .secondaryLabelColor : .textColor
        undo.removeAllActions() // the old steps refer to the replaced text
        ((view as? NSScrollView)?.verticalRulerView as? LineNumberRuler)?.invalidateLines() // no didChange for code edits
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

    func textDidChange(_ notification: Notification) { onChange?(textView.string) }
}
