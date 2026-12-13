import Foundation

/// Editor settings in UserDefaults: start mode (FR-1.8B), line numbers (FR-1.10), font size (FR-1.12), Git markers (FR-1.27).
public enum EditorSettings {
    public static let startModeKey = "startMode"
    public static let lineNumbersKey = "editorLineNumbers"
    public static let gitMarkersKey = "editorGitMarkers"
    public static let fontSizeKey = "editorFontSize"
    public static let defaultFontSize = 13.0

    public enum Mode: String, CaseIterable, Sendable { case viewer, editor }

    // Same range as the viewer: reuse its clamp/zoomIn/zoomOut, only the default differs.
    public static func reset() -> Double { defaultFontSize }

    public static func fontSize(_ defaults: UserDefaults = .standard) -> Double {
        defaults.object(forKey: fontSizeKey) == nil ? defaultFontSize : ViewerSettings.clamp(defaults.double(forKey: fontSizeKey))
    }

    public static func showsLineNumbers(_ defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: lineNumbersKey) == nil ? true : defaults.bool(forKey: lineNumbersKey)
    }

    public static func showsGitMarkers(_ defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: gitMarkersKey) == nil ? true : defaults.bool(forKey: gitMarkersKey)
    }

    public static func startMode(_ defaults: UserDefaults = .standard) -> Mode {
        defaults.string(forKey: startModeKey).flatMap(Mode.init) ?? .viewer
    }
}
