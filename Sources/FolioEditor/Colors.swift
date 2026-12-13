import AppKit

extension NSColor {
    /// One sRGB value each for light, dark and their high-contrast variants; resolved at draw time.
    static func folio(light: Int, dark: Int, highContrastLight: Int, highContrastDark: Int) -> NSColor {
        NSColor(name: nil) { appearance in
            let rgb = switch appearance.bestMatch(from: [.aqua, .darkAqua, .accessibilityHighContrastAqua,
                                                         .accessibilityHighContrastDarkAqua]) {
            case .darkAqua: dark
            case .accessibilityHighContrastDarkAqua: highContrastDark
            case .accessibilityHighContrastAqua: highContrastLight
            default: light
            }
            return NSColor(srgbRed: CGFloat(rgb >> 16) / 255, green: CGFloat(rgb >> 8 & 0xFF) / 255,
                           blue: CGFloat(rgb & 0xFF) / 255, alpha: 1)
        }
    }

    /// Amber accent, darker than folio.css in light mode: the sidebar sits on the grey window background (AA, NFR-8).
    public static let folioAccent = folio(light: 0x92400E, dark: 0xF59E0B,
                                          highContrastLight: 0x78350F, highContrastDark: 0xFCD34D)

    // Editor syntax colors (FR-1.10): each at least 4.5:1 on textBackgroundColor (white, #1E1E1E), WCAG 1.4.3.
    static let folioGreen = folio(light: 0x166534, dark: 0x4ADE80, highContrastLight: 0x14532D, highContrastDark: 0x86EFAC)
    static let folioOrange = folio(light: 0x9A3412, dark: 0xFB923C, highContrastLight: 0x7C2D12, highContrastDark: 0xFDBA74)
    static let folioTeal = folio(light: 0x0F766E, dark: 0x2DD4BF, highContrastLight: 0x134E4A, highContrastDark: 0x5EEAD4)
    static let folioBlue = folio(light: 0x1D4ED8, dark: 0x60A5FA, highContrastLight: 0x1E3A8A, highContrastDark: 0x93C5FD)
    static let folioPurple = folio(light: 0x7E22CE, dark: 0xC084FC, highContrastLight: 0x581C87, highContrastDark: 0xD8B4FE)
    static let folioPink = folio(light: 0xBE185D, dark: 0xF472B6, highContrastLight: 0x831843, highContrastDark: 0xF9A8D4)
    static let folioGrey = folio(light: 0x595959, dark: 0xA3A3A3, highContrastLight: 0x404040, highContrastDark: 0xD4D4D4)
}
