import Foundation
import Testing
@testable import FolioCore

@Suite struct ViewerSettingsTests {
    @Test func zoomStaysInRange() {
        #expect(ViewerSettings.zoomIn(15) == 16)
        #expect(ViewerSettings.zoomOut(15) == 14)
        #expect(ViewerSettings.zoomIn(32) == 32)
        #expect(ViewerSettings.zoomOut(10) == 10)
        #expect(ViewerSettings.clamp(100) == 32)
        #expect(ViewerSettings.clamp(2) == 10)
        #expect(ViewerSettings.clamp(14.6) == 15)
        #expect(ViewerSettings.reset() == 15)
    }

    @Test func readsDefaults() throws {
        let suite = "folio-tests-\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        #expect(ViewerSettings.fontSize(defaults) == 15)
        #expect(ViewerSettings.theme(defaults) == .system)
        defaults.set(99.0, forKey: ViewerSettings.fontSizeKey)
        defaults.set("dark", forKey: ViewerSettings.themeKey)
        #expect(ViewerSettings.fontSize(defaults) == 32)
        #expect(ViewerSettings.theme(defaults) == .dark)
        defaults.set("bogus", forKey: ViewerSettings.themeKey)
        #expect(ViewerSettings.theme(defaults) == .system)
    }
}
