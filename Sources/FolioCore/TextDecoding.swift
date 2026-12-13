import Foundation

public enum TextDecoding {
    /// Strict UTF-8 (NFR-6): a leading BOM is dropped, invalid bytes give nil, no replacement, no fallback charset.
    public static func decodeUTF8(_ data: Data) -> String? {
        let bytes = hasBOM(data) ? data.dropFirst(3) : data[...]
        return String(validating: bytes, as: UTF8.self)
    }

    public static func hasBOM(_ data: Data) -> Bool { data.starts(with: [0xEF, 0xBB, 0xBF]) }

    /// True if the first line break is CRLF. Works on scalars because Swift joins "\r\n" into one Character.
    public static func usesCRLF(_ text: String) -> Bool {
        var previousCR = false
        for scalar in text.unicodeScalars {
            if scalar == "\n" { return previousCR }
            previousCR = scalar == "\r"
        }
        return false
    }

    /// Inverse of decodeUTF8 for a file that was read with its line ending and BOM: the editor text is not normalized.
    public static func encodeUTF8(_ text: String, crlf: Bool, bom: Bool) -> Data {
        var out = bom ? Data([0xEF, 0xBB, 0xBF]) : Data()
        guard crlf else { out.append(contentsOf: text.utf8); return out }
        var previousCR = false
        for scalar in text.unicodeScalars {
            if scalar == "\n", !previousCR { out.append(0x0D) }
            out.append(contentsOf: String(scalar).utf8)
            previousCR = scalar == "\r"
        }
        return out
    }
}
