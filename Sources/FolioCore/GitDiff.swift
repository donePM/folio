/// Line marks of the editor against the `HEAD` version of a file (FR-1.27).
public enum GitMark: Sendable { case added, modified, deleted }

public enum GitDiff {
    /// Marks keyed by 1-based line of `current`; `.deleted` sits above its line (one past the end is allowed).
    /// `base == nil` means the file is untracked: every line is new.
    public static func marks(base: String?, current: String) -> [Int: GitMark] {
        let new = lines(current)
        guard let base else {
            return Dictionary(uniqueKeysWithValues: new.indices.map { ($0 + 1, GitMark.added) })
        }
        let old = lines(base)
        var removed = Set<Int>(), inserted = Set<Int>()
        for change in new.difference(from: old) {
            switch change {
            case .remove(let offset, _, _): removed.insert(offset)
            case .insert(let offset, _, _): inserted.insert(offset)
            }
        }
        var marks: [Int: GitMark] = [:]
        var i = 0, j = 0
        while i < old.count || j < new.count {
            guard removed.contains(i) || inserted.contains(j) else { i += 1; j += 1; continue }
            // One hunk: the maximal run of changes between two unchanged lines.
            var removals = 0, insertions: [Int] = []
            while removed.contains(i) || inserted.contains(j) {
                if removed.contains(i) { i += 1; removals += 1 } else { insertions.append(j); j += 1 }
            }
            if insertions.isEmpty { marks[j + 1] = .deleted }
            for line in insertions { marks[line + 1] = removals > 0 ? .modified : .added }
        }
        return marks
    }

    // Same line breaks as SourceLines: LF and CRLF ("\r\n" is one Character in Swift).
    private static func lines(_ text: String) -> [Substring] {
        text.split(omittingEmptySubsequences: false) { $0 == "\n" || $0 == "\r\n" }
    }
}
