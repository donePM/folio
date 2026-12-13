import Foundation
import Testing
@testable import FolioCore

@Suite struct TaskListTests {
    func toggled(_ text: String, _ pos: String) -> String? {
        guard let (range, replacement) = TaskList.toggle(in: text, sourcepos: pos) else { return nil }
        return (text as NSString).replacingCharacters(in: range, with: replacement)
    }

    @Test func togglesBothWays() {
        #expect(toggled("- [ ] a", "1:1-1:7") == "- [x] a")
        #expect(toggled("* [x] b", "1:1") == "* [ ] b")
        #expect(toggled("+ [X] b", "1:1") == "+ [ ] b")
        #expect(toggled("1. [ ] c", "1:1") == "1. [x] c")
        #expect(toggled("12)  [ ] c", "1:1") == "12)  [x] c")
    }

    @Test func findsTheRightLine() {
        #expect(toggled("> - [ ] d", "1:3") == "> - [x] d")
        #expect(toggled("- [ ] a\n  - [ ] e", "2:3") == "- [ ] a\n  - [x] e")
        #expect(toggled("- [ ] a\r\n- [ ] b", "2:1") == "- [ ] a\r\n- [x] b")
        #expect(toggled("Über äöü\n- [ ] f", "2:1") == "Über äöü\n- [x] f")
    }

    @Test func rejectsBadPositions() {
        for pos in ["0:1", "99:1", "1:500", "1:0", "abc", "", "1", "-1:1", "1:9223372036854775807", "１:1"] {
            #expect(TaskList.toggle(in: "- [ ] a", sourcepos: pos) == nil, "\(pos)")
        }
        #expect(TaskList.toggle(in: "text [ ]", sourcepos: "1:1") == nil)
        #expect(TaskList.toggle(in: "- [y] a", sourcepos: "1:1") == nil)
        #expect(TaskList.toggle(in: "- [ ", sourcepos: "1:1") == nil)
        #expect(TaskList.toggle(in: "-[ ] a", sourcepos: "1:1") == nil)
    }

    @Test func roundTripsWithCmark() throws {
        let md = "- [ ] a\n- [x] b"
        let html = Markdown.html(md)
        let match = try #require(html.matches(of: /<li data-sourcepos="([^"]+)"/).dropFirst().first)
        #expect(toggled(md, String(match.1)) == "- [ ] a\n- [ ] b")
    }
}
