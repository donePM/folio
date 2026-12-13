import AppKit
import FolioCore

@main enum Main {
    static func main() {
        MainActor.assumeIsolated {
            let app = NSApplication.shared
            let delegate = AppDelegate()
            app.delegate = delegate
            app.mainMenu = mainMenu()
            withExtendedLifetime(delegate) { app.run() } // NSApplication.delegate is weak
        }
    }
}

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuItemValidation {
    private var themeObservation: NSKeyValueObservation?

    func applicationWillFinishLaunching(_ notification: Notification) {
        Self.applyTheme()
        themeObservation = UserDefaults.standard.observe(\.theme) { _, _ in
            Task { @MainActor in AppDelegate.applyTheme() } // KVO may fire off the main thread
        }
        ViewerPool.prewarm() // before the first document opens, so its window gets a warm view (NFR-1)
    }

    /// FR-1.22: the WebViews follow NSApp.appearance through prefers-color-scheme; Mermaid re-renders on change.
    private static func applyTheme() {
        NSApp.appearance = switch ViewerSettings.theme() {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }

    @objc func showSettings(_ sender: Any?) { SettingsWindow.show() }

    // FR-1.12: written to UserDefaults; every ViewerController and EditorController observes its key.
    // The key window's mode picks the size: viewer and editor zoom separately.
    @objc func viewerZoomIn(_ sender: Any?) { setFontSize(ViewerSettings.zoomIn(activeFontSize.size)) }
    @objc func viewerZoomOut(_ sender: Any?) { setFontSize(ViewerSettings.zoomOut(activeFontSize.size)) }
    @objc func viewerActualSize(_ sender: Any?) { setFontSize(activeFontSize.reset) }
    private func setFontSize(_ size: Double) { UserDefaults.standard.set(size, forKey: activeFontSize.key) }

    private var activeFontSize: (key: String, size: Double, reset: Double) {
        (NSApp.keyWindow?.windowController as? DocumentWindowController)?.mode == .editor
            ? (EditorSettings.fontSizeKey, EditorSettings.fontSize(), EditorSettings.reset())
            : (ViewerSettings.fontSizeKey, ViewerSettings.fontSize(), ViewerSettings.reset())
    }

    /// Disables a zoom item that would not change the size (at 10 pt, 32 pt or the default).
    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        let (_, size, reset) = activeFontSize
        switch item.action {
        case #selector(viewerZoomIn(_:)): return ViewerSettings.zoomIn(size) != size
        case #selector(viewerZoomOut(_:)): return ViewerSettings.zoomOut(size) != size
        case #selector(viewerActualSize(_:)): return reset != size
        default: return true
        }
    }

    /// Launch or Dock click without a file: an empty viewer window, Cmd+O fills it (no untitled document, v0 is read only).
    private static var emptyWindow: DocumentWindowController?

    func applicationOpenUntitledFile(_ sender: NSApplication) -> Bool {
        if Self.emptyWindow == nil {
            let controller = DocumentWindowController()
            controller.window?.title = "Folio"
            Self.emptyWindow = controller
            NotificationCenter.default.addObserver(self, selector: #selector(emptyWindowWillClose(_:)),
                                                   name: NSWindow.willCloseNotification, object: controller.window)
        }
        Self.emptyWindow?.showWindow(nil) // also brings a minimized window back
        return true
    }

    /// Cmd+W on the empty window releases it and its WebView.
    @objc private func emptyWindowWillClose(_ note: Notification) {
        NotificationCenter.default.removeObserver(self, name: NSWindow.willCloseNotification, object: note.object)
        if Self.emptyWindow?.window === note.object as? NSWindow { Self.emptyWindow = nil }
    }

    /// The empty window, if still open (also minimized); the next opened document takes it over.
    static func takeEmptyWindow() -> DocumentWindowController? {
        defer { emptyWindow = nil }
        return emptyWindow
    }
}

@MainActor private func mainMenu() -> NSMenu {
    func menu(_ title: String, _ items: [NSMenuItem]) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.submenu = NSMenu(title: title)
        item.submenu!.items = items
        return item
    }
    func item(_ title: String, _ action: Selector, _ key: String = "", _ mods: NSEvent.ModifierFlags = .command) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.keyEquivalentModifierMask = mods
        return item
    }
    let window = menu(String(localized: "Window"), [
        item(String(localized: "Minimize"), #selector(NSWindow.performMiniaturize(_:)), "m"),
        item(String(localized: "Zoom"), #selector(NSWindow.performZoom(_:))),
    ])
    NSApp.windowsMenu = window.submenu
    // Cmd+= is Cmd+Plus on a US keyboard without Shift.
    let plusAlias = item(String(localized: "Zoom In"), #selector(AppDelegate.viewerZoomIn(_:)), "=")
    plusAlias.isHidden = true
    plusAlias.allowsKeyEquivalentWhenHidden = true
    let main = NSMenu()
    main.items = [
        menu("Folio", [
            item(String(localized: "About Folio"), #selector(NSApplication.orderFrontStandardAboutPanel(_:))),
            .separator(),
            item(String(localized: "Settings…"), #selector(AppDelegate.showSettings(_:)), ","),
            .separator(),
            item(String(localized: "Quit Folio"), #selector(NSApplication.terminate(_:)), "q"),
        ]),
        menu(String(localized: "File"), [
            item(String(localized: "Open…"), #selector(NSDocumentController.openDocument(_:)), "o"),
            item(String(localized: "Close"), #selector(NSWindow.performClose(_:)), "w"),
            item(String(localized: "Save"), #selector(NSDocument.save(_:)), "s"),
            .separator(),
        ] + DocumentWindowController.exportItems()),
        // TextEdit's Edit menu (FR-1.10); macOS appends Start Dictation and Emoji & Symbols itself.
        menu(String(localized: "Edit"), [
            item(String(localized: "Undo"), Selector(("undo:")), "z"),
            item(String(localized: "Redo"), Selector(("redo:")), "z", [.command, .shift]),
            .separator(),
            item(String(localized: "Cut"), #selector(NSText.cut(_:)), "x"),
            item(String(localized: "Copy"), #selector(NSText.copy(_:)), "c"),
            item(String(localized: "Paste"), #selector(NSText.paste(_:)), "v"),
            item(String(localized: "Select All"), #selector(NSText.selectAll(_:)), "a"),
            .separator(),
            menu(String(localized: "Find"), [
                item(String(localized: "Find…"), #selector(DocumentWindowController.showFind(_:)), "f"),
                item(String(localized: "Find and Replace…"), #selector(DocumentWindowController.showReplace(_:)), "f", [.command, .option]),
                item(String(localized: "Find Next"), #selector(DocumentWindowController.findNextMatch(_:)), "g"),
                item(String(localized: "Find Previous"), #selector(DocumentWindowController.findPreviousMatch(_:)), "g", [.command, .shift]),
            ]),
            menu(String(localized: "Spelling and Grammar"), [
                item(String(localized: "Show Spelling and Grammar"), #selector(NSText.showGuessPanel(_:)), ":"),
                item(String(localized: "Check Spelling While Typing"), #selector(NSTextView.toggleContinuousSpellChecking(_:))),
            ]),
        ]),
        menu(String(localized: "View"), [
            item(String(localized: "Editor"), #selector(DocumentWindowController.toggleEditor(_:)), "e"),
            .separator(),
            item(String(localized: "Show/Hide Sidebar"), #selector(DocumentWindowController.toggleFrontmatter(_:)), "s", [.command, .control]),
            .separator(),
            item(String(localized: "Zoom In"), #selector(AppDelegate.viewerZoomIn(_:)), "+"),
            plusAlias,
            item(String(localized: "Zoom Out"), #selector(AppDelegate.viewerZoomOut(_:)), "-"),
            item(String(localized: "Actual Size"), #selector(AppDelegate.viewerActualSize(_:)), "0"),
        ]),
        window,
    ]
    return main
}
