import Foundation

/// Reads the committed (HEAD) text of a file through the git CLI, for a diff baseline. Never blocks the main thread.
public enum GitBaseline {
    public enum Baseline: Sendable, Equatable { case off, untracked, text(String) }

    /// Cached once per process. `/usr/bin/git` is only launched when the Command Line Tools exist: otherwise it opens the install dialog.
    public static let cachedGitPath: String? = {
        let xcode = Process()
        xcode.executableURL = URL(fileURLWithPath: "/usr/bin/xcode-select")
        xcode.arguments = ["-p"]
        let pipe = Pipe()
        xcode.standardOutput = pipe
        xcode.standardError = FileHandle.nullDevice
        xcode.standardInput = FileHandle.nullDevice
        if (try? xcode.run()) != nil {
            let out = pipe.fileHandleForReading.readDataToEndOfFile()
            xcode.waitUntilExit()
            let dir = String(decoding: out, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            if xcode.terminationStatus == 0, !dir.isEmpty, FileManager.default.fileExists(atPath: dir) {
                return "/usr/bin/git"
            }
        }
        let brew = "/opt/homebrew/bin/git"
        return FileManager.default.isExecutableFile(atPath: brew) ? brew : nil
    }()

    public static func gitPath() -> String? { cachedGitPath }

    /// Runs git without a shell; nil on launch failure or timeout.
    public static func run(_ args: [String], in dir: URL, timeout: TimeInterval = 3) async -> (status: Int32, out: Data)? {
        guard let git = gitPath() else { return nil }
        return await withCheckedContinuation { cont in
            DispatchQueue.global(qos: .userInitiated).async {
                // fsmonitor would run a command from the repo config; Folio only reads.
                cont.resume(returning: runBlocking(git, ["-c", "core.fsmonitor=false"] + args, dir, timeout))
            }
        }
    }

    static func runBlocking(_ git: String, _ args: [String], _ dir: URL, _ timeout: TimeInterval) -> (status: Int32, out: Data)? {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: git)
        p.arguments = args
        p.currentDirectoryURL = dir
        var env = ProcessInfo.processInfo.environment
        env["GIT_OPTIONAL_LOCKS"] = "0"
        env["GIT_TERMINAL_PROMPT"] = "0"
        p.environment = env
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        p.standardInput = FileHandle.nullDevice
        let deadline = Date(timeIntervalSinceNow: timeout)
        do { try p.run() } catch { return nil }
        let timer = DispatchWorkItem { if p.isRunning { p.terminate() } }
        DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: timer)
        let out = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        timer.cancel()
        // A signal (our timeout or any other) means the output is incomplete. The deadline check also counts a run that
        // outlived the timeout because a busy machine fired the timer late (CI under parallel tests).
        return p.terminationReason == .uncaughtSignal || Date() >= deadline ? nil : (p.terminationStatus, out)
    }

    public static func load(for file: URL) async -> (baseline: Baseline, watch: [URL]) {
        guard gitPath() != nil else { return (.off, []) }
        let parent = file.deletingLastPathComponent()
        guard let r = await run(["rev-parse", "--show-toplevel", "--absolute-git-dir"], in: parent), r.status == 0 else { return (.off, []) }
        let lines = String(decoding: r.out, as: UTF8.self).split(separator: "\n", omittingEmptySubsequences: true).map(String.init)
        guard lines.count == 2 else { return (.off, []) }
        let top = URL(fileURLWithPath: lines[0], isDirectory: true).resolvingSymlinksInPath()
        let gitDir = URL(fileURLWithPath: lines[1], isDirectory: true)
        let watch = [gitDir.appendingPathComponent("HEAD"), gitDir.appendingPathComponent("index")]

        let prefix = top.path.hasSuffix("/") ? top.path : top.path + "/"
        let full = file.resolvingSymlinksInPath().path
        guard full.hasPrefix(prefix), full.count > prefix.count else { return (.off, watch) }
        let rel = String(full.dropFirst(prefix.count))

        // File names are paths, not pathspecs: "./" defuses ":" magic (check-ignore rejects literal mode), --literal-pathspecs disables globs.
        guard let ignored = await run(["check-ignore", "-q", "--", "./" + rel], in: top) else { return (.off, watch) }
        if ignored.status == 0 { return (.off, watch) }
        guard let tracked = await run(["--literal-pathspecs", "ls-files", "--error-unmatch", "--", rel], in: top) else { return (.off, watch) }
        if tracked.status != 0 { return (.untracked, watch) }
        // `HEAD:<rel>` is one argument that starts with "HEAD:", so a leading "-" in the name cannot act as an option.
        guard let shown = await run(["show", "--no-textconv", "HEAD:" + rel], in: top) else { return (.off, watch) }
        if shown.status != 0 { return (.untracked, watch) }
        if shown.out.starts(with: Data("version https://git-lfs.github.com/spec/v1".utf8)) { return (.off, watch) }
        guard let text = String(data: shown.out, encoding: .utf8) else { return (.off, watch) }
        return (.text(text), watch)
    }
}
