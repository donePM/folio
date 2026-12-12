/// UTF-16 offsets of the line starts of a source text (LF and CRLF); used by the editor's line numbers.
public struct SourceLines: Sendable {
    public let starts: [Int]

    public init(_ text: String) {
        var starts = [0]
        var offset = 0
        for unit in text.utf16 {
            offset += 1
            if unit == 0x0A { starts.append(offset) } // CRLF ends with LF too
        }
        self.starts = starts
    }

    /// 1-based line of a UTF-16 offset; offsets past the end give the last line.
    public func line(at utf16Offset: Int) -> Int {
        var low = 0, high = starts.count - 1
        while low < high {
            let mid = (low + high + 1) / 2
            if starts[mid] <= utf16Offset { low = mid } else { high = mid - 1 }
        }
        return low + 1
    }

    /// UTF-16 offset of the start of a 1-based line, clamped to the first and last line.
    public func offset(ofLine line: Int) -> Int { starts[min(max(line, 1), starts.count) - 1] }
}
