import AppKit
import FolioCore
import SwiftUI

extension UserDefaults {
    // KVO key paths: the names match the UserDefaults keys, so every window sees a change at once.
    @objc dynamic var viewerFontSize: Double { double(forKey: ViewerSettings.fontSizeKey) }
    @objc dynamic var theme: String? { string(forKey: ViewerSettings.themeKey) }
    @objc dynamic var editorFontSize: Double { double(forKey: EditorSettings.fontSizeKey) }
    @objc dynamic var editorLineNumbers: Bool { EditorSettings.showsLineNumbers(self) }
    @objc dynamic var editorGitMarkers: Bool { EditorSettings.showsGitMarkers(self) }
}

/// Settings (Cmd+,): sidebar with Viewer (font size, FR-1.12), Editor (font size, line numbers, Git changes, start mode;
/// FR-1.8B, FR-1.10, FR-1.12, FR-1.27) and Appearance (theme, FR-1.22).
struct SettingsView: View {
    enum Pane: Hashable { case viewer, editor, appearance }

    @AppStorage(ViewerSettings.themeKey) private var theme = ViewerSettings.Theme.system
    @AppStorage(ViewerSettings.fontSizeKey) private var fontSize = ViewerSettings.defaultFontSize
    @AppStorage(EditorSettings.fontSizeKey) private var editorFontSize = EditorSettings.defaultFontSize
    @AppStorage(EditorSettings.lineNumbersKey) private var lineNumbers = true
    @AppStorage(EditorSettings.gitMarkersKey) private var gitMarkers = true
    @AppStorage(EditorSettings.startModeKey) private var startMode = EditorSettings.Mode.viewer
    @State private var pane: Pane? = .viewer

    var body: some View {
        NavigationSplitView {
            List(selection: $pane) {
                Label("Viewer", systemImage: "doc.richtext").tag(Pane.viewer)
                Label("Editor", systemImage: "chevron.left.forwardslash.chevron.right").tag(Pane.editor)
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
                case .editor:
                    Stepper(value: $editorFontSize, in: ViewerSettings.fontSizes, step: 1) {
                        Text("Font size: \(Int(editorFontSize)) pt")
                    }
                    Toggle("Show line numbers", isOn: $lineNumbers)
                    Toggle("Show Git changes", isOn: $gitMarkers)
                    Picker("Open new windows in", selection: $startMode) {
                        Text("Viewer").tag(EditorSettings.Mode.viewer)
                        Text("Editor").tag(EditorSettings.Mode.editor)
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
