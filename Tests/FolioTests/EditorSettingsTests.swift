import Foundation
import Testing
@testable import FolioCore

@Suite struct EditorSettingsTests {
    @Test func readsDefaults() throws {
        let suite = "folio-tests-\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        #expect(EditorSettings.fontSize(defaults) == 13)
        #expect(EditorSettings.reset() == 13)
        #expect(EditorSettings.showsLineNumbers(defaults))
        #expect(EditorSettings.showsGitMarkers(defaults))
        #expect(EditorSettings.startMode(defaults) == .viewer)
        defaults.set(99.0, forKey: EditorSettings.fontSizeKey)
        defaults.set(false, forKey: EditorSettings.lineNumbersKey)
        defaults.set(false, forKey: EditorSettings.gitMarkersKey)
        defaults.set("editor", forKey: EditorSettings.startModeKey)
        #expect(EditorSettings.fontSize(defaults) == 32)
        #expect(!EditorSettings.showsLineNumbers(defaults))
        #expect(!EditorSettings.showsGitMarkers(defaults))
        #expect(EditorSettings.startMode(defaults) == .editor)
        defaults.set(2.0, forKey: EditorSettings.fontSizeKey)
        defaults.set("bogus", forKey: EditorSettings.startModeKey)
        #expect(EditorSettings.fontSize(defaults) == 10)
        #expect(EditorSettings.startMode(defaults) == .viewer)
    }
}
