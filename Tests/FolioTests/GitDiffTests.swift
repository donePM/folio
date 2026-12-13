import Testing
@testable import FolioCore

@Suite struct GitDiffTests {
    @Test func identicalGivesNoMarks() {
        #expect(GitDiff.marks(base: "a\nb\n", current: "a\nb\n").isEmpty)
    }

    @Test func appendedLinesAreAdded() {
        #expect(GitDiff.marks(base: "a\nb", current: "a\nb\nc\nd") == [3: .added, 4: .added])
    }

    @Test func changedLinesAreModified() {
        #expect(GitDiff.marks(base: "a\nb\nc", current: "a\nB\nc") == [2: .modified])
        // A replaced block that grew is modified as a whole.
        #expect(GitDiff.marks(base: "a\nb\nc", current: "a\nX\nY\nc") == [2: .modified, 3: .modified])
    }

    @Test func deletedLinesMarkTheFollowingLine() {
        #expect(GitDiff.marks(base: "a\nb\nc\nd", current: "a\nd") == [2: .deleted])
        #expect(GitDiff.marks(base: "a\nb\nc", current: "a\nb") == [3: .deleted])
        #expect(GitDiff.marks(base: "a\nb", current: "b") == [1: .deleted])
    }

    @Test func untrackedFileIsAllAdded() {
        #expect(GitDiff.marks(base: nil, current: "a\nb\nc") == [1: .added, 2: .added, 3: .added])
    }

    @Test func crlfMatchesLf() {
        #expect(GitDiff.marks(base: "a\nb\nc", current: "a\r\nb\r\nc").isEmpty)
        #expect(GitDiff.marks(base: "a\r\nb\r\nc", current: "a\r\nB\r\nc") == [2: .modified])
    }
}
