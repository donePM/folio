import AppKit
import FolioCore
import SwiftUI

extension UserDefaults {
    // KVO key paths: the names match the UserDefaults keys, so every window sees a change at once.
    @objc dynamic var viewerFontSize: Double { double(forKey: ViewerSettings.fontSizeKey) }
    @objc dynamic var theme: String? { string(forKey: ViewerSettings.themeKey) }
}

/// Settings (Cmd+,): theme (FR-1.22) and font size (FR-1.12).
struct SettingsView: View {
    @AppStorage(ViewerSettings.themeKey) private var theme = ViewerSettings.Theme.system
    @AppStorage(ViewerSettings.fontSizeKey) private var fontSize = ViewerSettings.defaultFontSize

    var body: some View {
        Form {
            Picker("Theme", selection: $theme) {
                Text("System").tag(ViewerSettings.Theme.system)
                Text("Light").tag(ViewerSettings.Theme.light)
                Text("Dark").tag(ViewerSettings.Theme.dark)
            }
            Stepper(value: $fontSize, in: ViewerSettings.fontSizes, step: 1) {
                Text("Font size: \(Int(fontSize)) pt")
            }
        }
        .formStyle(.grouped)
        .frame(width: 380)
        .fixedSize()
    }
}

@MainActor enum SettingsWindow {
    private static var window: NSWindow?

    static func show() {
        let window = window ?? {
            let w = NSWindow(contentViewController: NSHostingController(rootView: SettingsView()))
            w.title = String(localized: "Settings")
            w.styleMask = [.titled, .closable]
            w.isReleasedWhenClosed = false
            w.center()
            return w
        }()
        self.window = window
        window.makeKeyAndOrderFront(nil)
    }
}
