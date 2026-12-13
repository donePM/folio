import AppKit
import FolioCore
import FolioEditor
import SwiftUI
import os

private let signposter = OSSignposter(subsystem: "com.donepm.folio", category: .pointsOfInterest)

/// One window per file (FR-1.4): viewer or editor left (FR-1.9), frontmatter sidebar right (FR-1.20).
final class DocumentWindowController: NSWindowController, NSToolbarDelegate, NSMenuItemValidation, NSSearchFieldDelegate, NSWindowDelegate {
    private static let sidebarKey = "sidebarVisible"
    private static let sidebarItem = NSToolbarItem.Identifier("sidebar")
    private static let searchItem = NSToolbarItem.Identifier("search")
    private static let matchesItem = NSToolbarItem.Identifier("matches")
    private static let shareItem = NSToolbarItem.Identifier("share")
    private static let modeItem = NSToolbarItem.Identifier("mode")

    private let viewer = ViewerPool.take()
    private let editor = EditorController()
    private(set) var mode = EditorSettings.startMode() // FR-1.8B
    private var toggling: Task<Void, Never>?
    private let modeControl = NSSegmentedControl(labels: [String(localized: "Viewer"), String(localized: "Editor")],
                                                 trackingMode: .selectOne, target: nil, action: nil)
    private let model = SidebarModel()
    private let inspector: NSSplitViewItem
    private let toggle = NSButton()
    private let search = NSSearchToolbarItem(itemIdentifier: searchItem)
    private let matches = NSTextField(labelWithString: "") // visible "3 of 12" next to the search field

    private var sidebarVisible: Bool {
        get { UserDefaults.standard.object(forKey: Self.sidebarKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: Self.sidebarKey) }
    }
    private var hasFrontmatter: Bool { model.frontmatter != nil && model.frontmatter != .entries([]) }

    init() {
        let sidebar = NSHostingController(rootView: FrontmatterSidebar(model: model))
        inspector = NSSplitViewItem(inspectorWithViewController: sidebar)
        inspector.minimumThickness = 220
        inspector.maximumThickness = 420
        sidebar.view.frame.size.width = 280
        // Viewer and editor both stay loaded, only one is visible: the switch needs no reload (FR-1.9, NFR-1).
        let content = NSViewController()
        content.view = NSView(frame: NSRect(x: 0, y: 0, width: 800, height: 750))
        for child in [viewer, editor] as [NSViewController] {
            content.addChild(child)
            child.view.frame = content.view.bounds
            child.view.autoresizingMask = [.width, .height]
            content.view.addSubview(child.view)
        }
        let split = NSSplitViewController()
        split.addSplitViewItem(NSSplitViewItem(viewController: content))
        split.addSplitViewItem(inspector)

        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1100, height: 750),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable],
                              backing: .buffered, defer: false)
        window.contentViewController = split
        window.setContentSize(NSSize(width: 1100, height: 750))
        window.tabbingMode = .disallowed
        window.titleVisibility = .visible
        window.toolbarStyle = .unified
        window.center()
        super.init(window: window)

        toggle.image = NSImage(systemSymbolName: "sidebar.right", accessibilityDescription: String(localized: "Sidebar"))
        toggle.setButtonType(.pushOnPushOff)
        toggle.bezelStyle = .toolbar
        toggle.target = self
        toggle.action = #selector(toggleFrontmatter(_:))
        toggle.toolTip = String(localized: "Show/Hide Sidebar")
        search.searchField.delegate = self
        search.searchField.target = self
        search.searchField.action = #selector(searchChanged(_:))
        search.searchField.placeholderString = String(localized: "Search")
        search.label = String(localized: "Search")
        matches.textColor = .secondaryLabelColor
        matches.setAccessibilityElement(false) // VoiceOver gets the announcement instead
        modeControl.target = self
        modeControl.action = #selector(toggleEditor(_:))
        modeControl.toolTip = "⌘E"
        modeControl.setAccessibilityLabel(String(localized: "Mode"))
        editor.onChange = { [weak self] in
            guard let self else { return }
            (document as? MarkdownDocument)?.edit($0)
            if mode == .viewer { renderEdits() } // a toggled task, or its undo in the viewer
        }
        viewer.onToggleTask = { [weak self] in
            if self?.editor.toggleTask(sourcepos: $0) != true { NSSound.beep() }
        }
        let toolbar = NSToolbar(identifier: "viewer")
        toolbar.delegate = self
        toolbar.displayMode = .iconOnly
        toolbar.centeredItemIdentifiers = [Self.modeItem] // as in docs/mockups/editor.png
        window.toolbar = toolbar
        window.delegate = self
        window.registerForDraggedTypes([.fileURL]) // toolbar and sidebar; NSWindow passes the drag to its delegate
        applyMode()
        window.initialFirstResponder = mode == .editor ? editor.textView : viewer.view
    }

    required init?(coder: NSCoder) { fatalError("no nib") }

    override var document: AnyObject? {
        didSet {
            // The editor's undo groups drive NSDocument's change count (dot in the close button, "Edited" in the title).
            (document as? NSDocument)?.undoManager = editor.undo
            update()
        }
    }

    /// Shows the current state of the document; called on open and after every reload.
    func update() {
        guard let doc = document as? MarkdownDocument, let url = doc.fileURL else { return }
        showAvailability()
        viewer.show(doc.rendered, fileURL: url)
        showMatches(nil) // the render removes the highlights
        editor.show(doc.source, fileURL: url)
        model.frontmatter = doc.rendered.frontmatter
        applySidebar(animated: false)
    }

    /// Subtitle = folder; if the file vanished, says so and announces it (WCAG 4.1.3), the old content stays visible.
    func showAvailability() {
        guard let doc = document as? MarkdownDocument, let url = doc.fileURL, let window else { return }
        let folder = (url.deletingLastPathComponent().path as NSString).abbreviatingWithTildeInPath
        guard doc.isUnavailable else { window.subtitle = folder; return }
        let notice = String(localized: "File not available, showing the last version")
        window.subtitle = "\(folder) – \(notice)"
        NSAccessibility.post(element: window, notification: .announcementRequested,
                             userInfo: [.announcement: notice, .priority: NSAccessibilityPriorityLevel.high.rawValue])
    }

    @objc func toggleFrontmatter(_ sender: Any?) {
        guard hasFrontmatter else { return }
        sidebarVisible.toggle()
        applySidebar(animated: true)
    }

    private func applySidebar(animated: Bool) {
        let show = hasFrontmatter && sidebarVisible
        (animated ? inspector.animator() : inspector).isCollapsed = !show
        toggle.isEnabled = hasFrontmatter
        toggle.state = show ? .on : .off
        toggle.contentTintColor = show ? .folioAccent : nil
    }

    // MARK: Viewer and editor (FR-1.9)

    @objc func toggleEditor(_ sender: Any?) {
        let next: EditorSettings.Mode = if let control = sender as? NSSegmentedControl {
            control.selectedSegment == 1 ? .editor : .viewer
        } else {
            mode == .viewer ? .editor : .viewer
        }
        guard next != mode else { return }
        mode = next
        // NFR-1: from the key press until the other view stands at the same source line.
        let state = signposter.beginInterval("toggle", id: signposter.makeSignpostID())
        // After the previous switch, so a fast double toggle reads the line that one has set.
        let previous = toggling
        if mode == .viewer {
            renderEdits()
            toggling = Task { [editor, viewer] in
                await previous?.value
                await viewer.scroll(toLine: editor.topLine)
                signposter.endInterval("toggle", state)
            }
        } else {
            toggling = Task { [editor, viewer] in
                await previous?.value
                editor.scroll(toLine: await viewer.topLine())
                signposter.endInterval("toggle", state)
            }
        }
        applyMode()
        window?.makeFirstResponder(mode == .editor ? editor.textView : viewer.view)
    }

    /// Renders the viewer only if the editor changed the text, so a viewer search survives a plain switch.
    private func renderEdits() {
        if (document as? MarkdownDocument)?.hasUnrenderedEdits == true { update() }
    }

    /// Cmd+Z reaches NSWindow.undo:, which asks here: the editor's stack, also in the viewer (a toggled task is an edit).
    func windowWillReturnUndoManager(_ window: NSWindow) -> UndoManager? { editor.undo }

    private func applyMode() {
        let editing = mode == .editor
        viewer.view.isHidden = editing
        editor.view.isHidden = !editing
        modeControl.selectedSegment = editing ? 1 : 0
        // The viewer search lives in the toolbar; the editor has its own find bar.
        search.isHidden = editing
        matches.isHidden = editing
    }

    // MARK: Drop files to open

    @objc func draggingEntered(_ info: NSDraggingInfo) -> NSDragOperation { FileDrop.operation(info) ?? [] }
    @objc func draggingUpdated(_ info: NSDraggingInfo) -> NSDragOperation { FileDrop.operation(info) ?? [] }
    @objc func performDragOperation(_ info: NSDraggingInfo) -> Bool { FileDrop.open(info) ?? false }

    // MARK: Export (FR-1.23, FR-1.24)

    static func exportItems() -> [NSMenuItem] {
        let html = NSMenuItem(title: String(localized: "Export as HTML…"), action: #selector(exportHTML(_:)), keyEquivalent: "e")
        html.keyEquivalentModifierMask = [.command, .shift]
        return [html,
                NSMenuItem(title: String(localized: "Export as PDF…"), action: #selector(exportPDF(_:)), keyEquivalent: ""),
                NSMenuItem(title: String(localized: "Print…"), action: #selector(printDocument(_:)), keyEquivalent: "p")]
    }

    @objc func exportHTML(_ sender: Any?) {
        guard let doc = document as? MarkdownDocument, let url = doc.fileURL, let window else { return }
        renderEdits()
        Task { await viewer.renderDone(); await Export.html(viewer, title: doc.displayName, source: url, window: window) }
    }

    @objc func exportPDF(_ sender: Any?) {
        guard let url = (document as? MarkdownDocument)?.fileURL, let window else { return }
        renderEdits()
        Task { await viewer.renderDone(); await Export.pdf(viewer, source: url, window: window) }
    }

    @objc func printDocument(_ sender: Any?) {
        guard let window else { return }
        renderEdits()
        Task { await viewer.renderDone(); await Export.print(viewer, window: window) }
    }

    // MARK: Search (FR-1.11)

    @objc func showFind(_ sender: Any?) {
        mode == .editor ? editorFind(.showFindInterface) : search.beginSearchInteraction()
    }
    @objc func findNextMatch(_ sender: Any?) { mode == .editor ? editorFind(.nextMatch) : step(backwards: false) }
    @objc func findPreviousMatch(_ sender: Any?) { mode == .editor ? editorFind(.previousMatch) : step(backwards: true) }
    @objc func showReplace(_ sender: Any?) { editorFind(.showReplaceInterface) }

    /// The editor's find bar (NSTextFinder) reads the action from the sender's tag.
    private func editorFind(_ action: NSTextFinder.Action) {
        let sender = NSMenuItem()
        sender.tag = action.rawValue
        editor.textView.performTextFinderAction(sender)
    }

    /// Incremental while typing: visible count and a quiet announcement, no beep.
    @objc private func searchChanged(_ field: NSSearchField) {
        guard !field.stringValue.isEmpty else { return resetFind() }
        viewer.find(field.stringValue) { [weak self] in self?.announce(count: $0, index: $1, explicit: false) }
    }

    private func resetFind() {
        showMatches(nil)
        viewer.clearFind()
    }

    private func showMatches(_ text: String?) {
        matches.stringValue = text ?? ""
        search.searchField.toolTip = text
    }

    private func step(backwards: Bool) {
        let query = search.searchField.stringValue
        guard !query.isEmpty else { return showFind(nil) }
        viewer.findNext(backwards: backwards) { [weak self] count, index in
            guard let self else { return }
            // No highlights yet (e.g. after a reload cleared them): search again.
            guard count == 0 else { return announce(count: count, index: index, explicit: true) }
            viewer.find(query) { [weak self] in self?.announce(count: $0, index: $1, explicit: true) }
        }
    }

    /// "3 of 12" visible and as VoiceOver announcement; like Safari, only Return/Cmd+G beeps on no match.
    private func announce(count: Int, index: Int, explicit: Bool) {
        let text = count == 0 ? String(localized: "No matches") : String(localized: "\(index + 1) of \(count)")
        showMatches(text)
        if count == 0 && explicit { NSSound.beep() }
        guard let window else { return }
        let priority: NSAccessibilityPriorityLevel = explicit ? .high : .medium // medium does not cut off the typing echo
        NSAccessibility.post(element: window, notification: .announcementRequested,
                             userInfo: [.announcement: text, .priority: priority.rawValue])
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.insertNewline(_:)):
            step(backwards: NSApp.currentEvent?.modifierFlags.contains(.shift) == true)
        case #selector(NSResponder.cancelOperation(_:)):
            search.searchField.stringValue = ""
            resetFind()
            search.endSearchInteraction()
            window?.makeFirstResponder(viewer.view) // keyboard scrolling works right away
        default:
            return false
        }
        return true
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        switch item.action {
        case #selector(exportHTML(_:)), #selector(exportPDF(_:)), #selector(printDocument(_:)):
            return document is MarkdownDocument // the empty launch window has nothing to export
        case #selector(toggleEditor(_:)):
            item.state = mode == .editor ? .on : .off
            return true
        case #selector(showReplace(_:)):
            return mode == .editor && editor.textView.isEditable
        case #selector(toggleFrontmatter(_:)): break
        default: return true
        }
        item.state = hasFrontmatter && sidebarVisible ? .on : .off
        return hasFrontmatter
    }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [Self.modeItem, .flexibleSpace, Self.matchesItem, Self.searchItem, Self.shareItem, Self.sidebarItem]
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarDefaultItemIdentifiers(toolbar)
    }

    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier id: NSToolbarItem.Identifier,
                 willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        if id == Self.searchItem { return search }
        if id == Self.shareItem {
            let item = NSMenuToolbarItem(itemIdentifier: id)
            item.image = NSImage(systemSymbolName: "square.and.arrow.up", accessibilityDescription: String(localized: "Export"))
            item.label = String(localized: "Export")
            item.toolTip = String(localized: "Export")
            item.showsIndicator = false
            item.menu = NSMenu()
            // Target nil: the items go up the responder chain to this window's controller.
            item.menu.items = Self.exportItems().map { $0.keyEquivalent = ""; return $0 }
            return item
        }
        let item = NSToolbarItem(itemIdentifier: id)
        switch id {
        case Self.sidebarItem:
            item.view = toggle
            item.label = String(localized: "Sidebar")
        case Self.modeItem:
            item.view = modeControl
            item.label = String(localized: "Mode")
            item.toolTip = "⌘E"
        case Self.matchesItem:
            item.view = matches
            item.label = String(localized: "Matches")
        default:
            return nil
        }
        return item
    }
}
