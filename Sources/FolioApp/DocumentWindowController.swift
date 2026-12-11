import AppKit
import FolioCore
import SwiftUI

/// One window per file (FR-1.4): viewer left, frontmatter sidebar right (FR-1.20).
final class DocumentWindowController: NSWindowController, NSToolbarDelegate, NSMenuItemValidation, NSSearchFieldDelegate {
    private static let sidebarKey = "sidebarVisible"
    private static let sidebarItem = NSToolbarItem.Identifier("sidebar")
    private static let searchItem = NSToolbarItem.Identifier("search")

    private let viewer = ViewerPool.take()
    private let model = SidebarModel()
    private let inspector: NSSplitViewItem
    private let toggle = NSButton()
    private let search = NSSearchToolbarItem(itemIdentifier: searchItem)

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
        let split = NSSplitViewController()
        split.addSplitViewItem(NSSplitViewItem(viewController: viewer))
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
        let toolbar = NSToolbar(identifier: "viewer")
        toolbar.delegate = self
        toolbar.displayMode = .iconOnly
        window.toolbar = toolbar
    }

    required init?(coder: NSCoder) { fatalError("no nib") }

    override var document: AnyObject? {
        didSet { update() }
    }

    /// Shows the current state of the document; called on open and after every reload.
    func update() {
        guard let doc = document as? MarkdownDocument, let url = doc.fileURL else { return }
        showAvailability()
        viewer.show(doc.rendered, fileURL: url)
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

    // MARK: Search (FR-1.11)

    @objc func showFind(_ sender: Any?) { search.beginSearchInteraction() }
    @objc func findNextMatch(_ sender: Any?) { step(backwards: false) }
    @objc func findPreviousMatch(_ sender: Any?) { step(backwards: true) }

    @objc private func searchChanged(_ field: NSSearchField) {
        guard !field.stringValue.isEmpty else { return viewer.clearFind() }
        viewer.find(field.stringValue) { [weak self] in self?.announce(count: $0, index: $1) }
    }

    private func step(backwards: Bool) {
        let query = search.searchField.stringValue
        guard !query.isEmpty else { return showFind(nil) }
        viewer.findNext(backwards: backwards) { [weak self] count, index in
            guard let self else { return }
            // No highlights yet (e.g. after a reload cleared them): search again.
            guard count == 0 else { return announce(count: count, index: index) }
            viewer.find(query) { [weak self] in self?.announce(count: $0, index: $1) }
        }
    }

    /// "3 of 12" as tooltip and VoiceOver announcement; no match beeps like Safari.
    private func announce(count: Int, index: Int) {
        let text = count == 0 ? String(localized: "No matches") : String(localized: "\(index + 1) of \(count)")
        search.searchField.toolTip = text
        if count == 0 { NSSound.beep() }
        guard let window else { return }
        NSAccessibility.post(element: window, notification: .announcementRequested,
                             userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.high.rawValue])
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.insertNewline(_:)):
            step(backwards: NSApp.currentEvent?.modifierFlags.contains(.shift) == true)
        case #selector(NSResponder.cancelOperation(_:)):
            search.searchField.stringValue = ""
            search.searchField.toolTip = nil
            viewer.clearFind()
            search.endSearchInteraction()
        default:
            return false
        }
        return true
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        guard item.action == #selector(toggleFrontmatter(_:)) else { return true }
        item.state = hasFrontmatter && sidebarVisible ? .on : .off
        return hasFrontmatter
    }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.flexibleSpace, Self.searchItem, Self.sidebarItem]
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarDefaultItemIdentifiers(toolbar)
    }

    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier id: NSToolbarItem.Identifier,
                 willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        if id == Self.searchItem { return search }
        guard id == Self.sidebarItem else { return nil }
        let item = NSToolbarItem(itemIdentifier: id)
        item.view = toggle
        item.label = String(localized: "Sidebar")
        return item
    }
}
