import Foundation

/// Toggles a task list checkbox in the source (PRD v1): the viewer sends the item's `data-sourcepos`.
public enum TaskList {
    /// Range of the one character between `[` and `]` and its replacement, or nil if no task item starts there.
    /// `sourcepos` comes from the web page: only "line:column" (1-based, column in bytes) is read, nothing is clamped.
    /// shortcut: only a marker on the item's start line is found (the normal case); an item that starts blank gives nil.
    public static func toggle(in text: String, sourcepos: String) -> (range: NSRange, replacement: String)? {
        let parts = sourcepos.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false).first?.split(separator: ":", omittingEmptySubsequences: false) ?? []
        guard parts.count == 2, parts.allSatisfy({ $0.allSatisfy(\.isASCII) && $0.allSatisfy(\.isNumber) }),
              let line = Int(parts[0]), let column = Int(parts[1]), line >= 1, column >= 1 else { return nil }
        let lines = SourceLines(text)
        guard line <= lines.starts.count else { return nil }
        let s = text as NSString
        // Only ASCII (spaces, tabs, ">", list markers) precedes an item's marker, so the byte column is the UTF-16 offset.
        let lineStart = lines.offset(ofLine: line)
        let end = line < lines.starts.count ? lines.starts[line] : s.length
        guard column <= end - lineStart else { return nil } // also keeps a huge column from overflowing
        var i = lineStart + column - 1
        func at(_ k: Int) -> unichar? { k < end ? s.character(at: k) : nil }
        func isDigit(_ c: unichar?) -> Bool { c.map { (48...57).contains($0) } ?? false }
        if let c = at(i), "-+*".utf16.contains(c) {
            i += 1
        } else {
            let start = i
            while isDigit(at(i)), i - start < 9 { i += 1 }
            guard i > start, let c = at(i), ".)".utf16.contains(c) else { return nil }
            i += 1
        }
        guard let c = at(i), c == 0x20 || c == 0x09 else { return nil }
        while let c = at(i), c == 0x20 || c == 0x09 { i += 1 }
        guard at(i) == 0x5B, let mark = at(i + 1), at(i + 2) == 0x5D else { return nil } // [ ? ]
        switch mark {
        case 0x20: return (NSRange(location: i + 1, length: 1), "x")
        case 0x78, 0x58: return (NSRange(location: i + 1, length: 1), " ")
        default: return nil
        }
    }
}
