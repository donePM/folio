import Testing
@testable import FolioCore

@Suite struct SourceLinesTests {
    @Test func emptyText() {
        let lines = SourceLines("")
        #expect(lines.starts == [0])
        #expect(lines.line(at: 0) == 1)
        #expect(lines.offset(ofLine: 1) == 0)
    }

    @Test func lastLineWithoutNewline() {
        let lines = SourceLines("a\nbc\nd")
        #expect(lines.starts == [0, 2, 5])
        #expect(lines.line(at: 0) == 1)
        #expect(lines.line(at: 1) == 1) // the LF belongs to its line
        #expect(lines.line(at: 2) == 2)
        #expect(lines.line(at: 5) == 3)
        #expect(lines.line(at: 99) == 3)
    }

    @Test func trailingNewlineStartsAnEmptyLine() {
        #expect(SourceLines("a\n").starts == [0, 2])
    }

    @Test func crlf() {
        let lines = SourceLines("a\r\nb\r\n")
        #expect(lines.starts == [0, 3, 6])
        #expect(lines.line(at: 2) == 1)
        #expect(lines.line(at: 3) == 2)
    }

    @Test func utf16Offsets() {
        #expect(SourceLines("😀\nx").starts == [0, 3]) // the emoji is two UTF-16 units
    }

    @Test func clamps() {
        let lines = SourceLines("a\nb")
        #expect(lines.offset(ofLine: 0) == 0)
        #expect(lines.offset(ofLine: 2) == 2)
        #expect(lines.offset(ofLine: 9) == 2)
        #expect(lines.line(at: -1) == 1)
    }
}
