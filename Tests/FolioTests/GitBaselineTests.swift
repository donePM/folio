import Foundation
import Testing
@testable import FolioCore

@Suite(.enabled(if: GitBaseline.gitPath() != nil)) struct GitBaselineTests {
    private func git(_ args: [String], in dir: URL) throws {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: GitBaseline.gitPath()!)
        p.arguments = args
        p.currentDirectoryURL = dir
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        try p.run()
        p.waitUntilExit()
        #expect(p.terminationStatus == 0)
    }

    private func tempDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("folio-git-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private func repo() throws -> URL {
        let dir = try tempDir()
        try git(["init", "-q"], in: dir)
        try git(["config", "user.name", "T"], in: dir)
        try git(["config", "user.email", "t@example.com"], in: dir)
        try git(["config", "commit.gpgsign", "false"], in: dir)
        return dir
    }

    private func commit(_ name: String, _ content: String, in dir: URL) throws -> URL {
        let file = dir.appendingPathComponent(name)
        try Data(content.utf8).write(to: file)
        try git(["--literal-pathspecs", "add", "--", name], in: dir)
        try git(["--literal-pathspecs", "commit", "-q", "-m", "c", "--", name], in: dir)
        return file
    }

    @Test func committedFileGivesCommittedText() async throws {
        let dir = try repo()
        let file = try commit("a.md", "old\n", in: dir)
        try Data("new\n".utf8).write(to: file)
        let r = await GitBaseline.load(for: file)
        #expect(r.baseline == .text("old\n"))
    }

    @Test func untrackedFile() async throws {
        let dir = try repo()
        _ = try commit("a.md", "x", in: dir)
        let file = dir.appendingPathComponent("b.md")
        try Data("y".utf8).write(to: file)
        #expect(await GitBaseline.load(for: file).baseline == .untracked)
    }

    @Test func ignoredFileIsOff() async throws {
        let dir = try repo()
        _ = try commit(".gitignore", "ignored.md\n", in: dir)
        let file = dir.appendingPathComponent("ignored.md")
        try Data("y".utf8).write(to: file)
        #expect(await GitBaseline.load(for: file).baseline == .off)
    }

    @Test func lfsPointerIsOff() async throws {
        let dir = try repo()
        let file = try commit("big.md", "version https://git-lfs.github.com/spec/v1\noid sha256:abc\nsize 12\n", in: dir)
        #expect(await GitBaseline.load(for: file).baseline == .off)
    }

    @Test func nonRepoIsOff() async throws {
        let dir = try tempDir()
        let file = dir.appendingPathComponent("a.md")
        try Data("y".utf8).write(to: file)
        let r = await GitBaseline.load(for: file)
        #expect(r.baseline == .off && r.watch.isEmpty)
    }

    @Test func oddFileName() async throws {
        let dir = try repo()
        let file = try commit("-a b.md", "odd\n", in: dir)
        #expect(await GitBaseline.load(for: file).baseline == .text("odd\n"))
    }

    @Test func pathspecMagicNamesAreLiteral() async throws {
        let dir = try repo()
        let colon = try commit(":notes.md", "colon\n", in: dir)
        let star = try commit("*.md", "star\n", in: dir)
        _ = try commit(".gitignore", "notes.md\n", in: dir)
        #expect(await GitBaseline.load(for: colon).baseline == .text("colon\n"))
        #expect(await GitBaseline.load(for: star).baseline == .text("star\n"))
    }

    @Test func worktreeFile() async throws {
        let dir = try repo()
        _ = try commit("a.md", "wt\n", in: dir)
        let wt = try tempDir().appendingPathComponent("wt")
        try git(["worktree", "add", "-q", wt.path], in: dir)
        let r = await GitBaseline.load(for: wt.appendingPathComponent("a.md"))
        #expect(r.baseline == .text("wt\n"))
        #expect(r.watch.map { $0.deletingLastPathComponent().lastPathComponent } == ["wt", "wt"])
        #expect(r.watch.allSatisfy { FileManager.default.fileExists(atPath: $0.path) })
    }

    @Test func watchListsHeadAndIndex() async throws {
        let dir = try repo()
        let file = try commit("a.md", "x", in: dir)
        let watch = await GitBaseline.load(for: file).watch
        #expect(watch.map(\.lastPathComponent) == ["HEAD", "index"])
        #expect(watch.allSatisfy { FileManager.default.fileExists(atPath: $0.path) })
    }

    @Test func timeoutGivesNil() async throws {
        let dir = FileManager.default.temporaryDirectory
        #expect(GitBaseline.runBlocking("/bin/sleep", ["5"], dir, 0.2) == nil)
    }
}
