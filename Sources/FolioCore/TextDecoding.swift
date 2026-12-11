import Foundation

public enum TextDecoding {
    /// Strict UTF-8 (NFR-6): a leading BOM is dropped, invalid bytes give nil, no replacement, no fallback charset.
    public static func decodeUTF8(_ data: Data) -> String? {
        let bytes = data.starts(with: [0xEF, 0xBB, 0xBF]) ? data.dropFirst(3) : data[...]
        return String(validating: bytes, as: UTF8.self)
    }
}
