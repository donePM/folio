import AppKit
import FolioCore
import SwiftUI

extension UserDefaults {
    // KVO key paths: the names match the UserDefaults keys, so every window sees a change at once.
    @objc dynamic var viewerFontSize: Double { double(forKey: ViewerSettings.fontSizeKey) }
    @objc dynamic var theme: String? { string(forKey: ViewerSettings.themeKey) }
}

/// Settings (Cmd+,): sidebar with Viewer (font size, FR-1.12) and Appearance (theme, FR-1.22).
struct SettingsView: View {
    enum Pane: Hashable { case viewer, appearance }

    @AppStorage(ViewerSettings.themeKey) private var theme = ViewerSettings.Theme.system
    @AppStorage(ViewerSettings.fontSizeKey) private var fontSize = ViewerSettings.defaultFontSize
    @State private var pane: Pane? = .viewer

    var body: some View {
        NavigationSplitView {
            List(selection: $pane) {
                Label("Viewer", systemImage: "doc.richtext").tag(Pane.viewer)
                Label("Appearance", systemImage: "paintpalette").tag(Pane.appearance)
            }
            .navigationSplitViewColumnWidth(170)
            .toolbar(removing: .sidebarToggle)
        } detail: {
            Form {
                switch pane ?? .viewer {
                case .viewer:
                    Stepper(value: $fontSize, in: ViewerSettings.fontSizes, step: 1) {
                        Text("Font size: \(Int(fontSize)) pt")
                    }
                case .appearance:
                    Picker("Theme", selection: $theme) {
                        Text("System").tag(ViewerSettings.Theme.system)
                        Text("Light").tag(ViewerSettings.Theme.light)
                        Text("Dark").tag(ViewerSettings.Theme.dark)
                    }
                }
            }
            .formStyle(.grouped)
        }
        .frame(width: 600, height: 320)
    }
}

@MainActor enum SettingsWindow {
    private static var window: NSWindow?

    static func show() {
        let window = window ?? {
            let w = NSWindow(contentViewController: NSHostingController(rootView: SettingsView()))
            w.title = String(localized: "Settings")
            w.styleMask = [.titled, .closable, .fullSizeContentView]
            w.titlebarAppearsTransparent = true
            w.isReleasedWhenClosed = false
            w.center()
            return w
        }()
        self.window = window
        window.makeKeyAndOrderFront(nil)
    }
}
