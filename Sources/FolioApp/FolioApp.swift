import AppKit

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

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationWillFinishLaunching(_ notification: Notification) {
        ViewerPool.prewarm() // before the first document opens, so its window gets a warm view (NFR-1)
    }

    func applicationShouldOpenUntitledFile(_ sender: NSApplication) -> Bool { false }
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
    let main = NSMenu()
    main.items = [
        menu("Folio", [
            item(String(localized: "About Folio"), #selector(NSApplication.orderFrontStandardAboutPanel(_:))),
            .separator(),
            item(String(localized: "Quit Folio"), #selector(NSApplication.terminate(_:)), "q"),
        ]),
        menu(String(localized: "File"), [
            item(String(localized: "Open…"), #selector(NSDocumentController.openDocument(_:)), "o"),
            item(String(localized: "Close"), #selector(NSWindow.performClose(_:)), "w"),
        ]),
        menu(String(localized: "Edit"), [
            item(String(localized: "Copy"), #selector(NSText.copy(_:)), "c"),
            item(String(localized: "Select All"), #selector(NSText.selectAll(_:)), "a"),
        ]),
        menu(String(localized: "View"), [
            item(String(localized: "Show/Hide Sidebar"), #selector(DocumentWindowController.toggleFrontmatter(_:)), "s", [.command, .control]),
        ]),
        window,
    ]
    return main
}
