import Foundation

/// Viewer settings in UserDefaults: font size (FR-1.12) and theme (FR-1.22).
public enum ViewerSettings {
    public static let fontSizeKey = "viewerFontSize"
    public static let themeKey = "theme"
    public static let defaultFontSize = 15.0
    public static let fontSizes = 10.0...32.0

    public enum Theme: String, CaseIterable, Sendable { case system, light, dark }

    public static func clamp(_ size: Double) -> Double { min(max(size.rounded(), fontSizes.lowerBound), fontSizes.upperBound) }
    public static func zoomIn(_ size: Double) -> Double { clamp(size + 1) }
    public static func zoomOut(_ size: Double) -> Double { clamp(size - 1) }
    public static func reset() -> Double { defaultFontSize }

    public static func fontSize(_ defaults: UserDefaults = .standard) -> Double {
        defaults.object(forKey: fontSizeKey) == nil ? defaultFontSize : clamp(defaults.double(forKey: fontSizeKey))
    }

    public static func theme(_ defaults: UserDefaults = .standard) -> Theme {
        defaults.string(forKey: themeKey).flatMap(Theme.init) ?? .system
    }
}
