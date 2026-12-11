/// Cleans the HTML of cmark-gfm (FR-1.19). One pass: every `<` in the output either starts a tag
/// rebuilt from its parsed parts, or a comment/declaration that ends where a browser ends it.
/// Anything else becomes `&lt;`, so removed parts cannot join into a new tag.
enum HTMLSanitizer {
    /// Removed together with their content up to the closing tag.
    static let droppedElements: Set<String> = [
        "script", "style", "iframe", "frame", "frameset", "object", "embed", "base", "meta", "link",
        "form", "noscript", "template",
        // Raw-text elements: their content is text to the browser but markup to this tokenizer (mXSS).
        "textarea", "title", "xmp", "noembed", "noframes", "plaintext",
        // SVG animation can set `href` to `javascript:`.
        "animate", "set",
    ]
    /// Elements without content: only the tag is removed.
    static let voidElements: Set<String> = ["base", "meta", "link", "embed", "frame"]
    /// In HTML, `<script/>` still opens raw text, so `/>` does not end these.
    static let rawTextElements: Set<String> = [
        "script", "style", "iframe", "noscript", "textarea", "title", "xmp", "noembed", "noframes", "plaintext",
    ]
    static let urlAttributes: Set<String> = ["href", "src", "action", "formaction", "xlink:href", "poster"]

    struct Attribute { var name: String; var raw: ArraySlice<UInt8>; var value: ArraySlice<UInt8>? }
    struct Tag {
        var name: String
        var rawName: ArraySlice<UInt8>
        var isEnd: Bool
        var selfClosing: Bool
        var attributes: [Attribute]
        var end: Int
    }

    static func clean(_ html: String) -> String {
        let s = Array(html.utf8)
        var out: [UInt8] = []
        out.reserveCapacity(s.count)
        var i = 0
        while i < s.count {
            guard s[i] == UInt8(ascii: "<") else { out.append(s[i]); i += 1; continue }
            if let end = declarationEnd(s, i) { out += s[i..<end]; i = end; continue }
            var stop = i + 1
            guard let tag = parseTag(s, i, stop: &stop) else {
                // Escaping everything the failed parse scanned keeps the pass linear (no rescan from every
                // later `<`); as text it stays safe.
                let rest = s[i..<max(stop, i + 1)]
                for b in rest { if b == UInt8(ascii: "<") { out += Array("&lt;".utf8) } else { out.append(b) } }
                i += rest.count
                continue
            }
            i = tag.end
            if droppedElements.contains(tag.name) {
                let tagOnly = tag.isEnd || voidElements.contains(tag.name)
                    || (tag.selfClosing && !rawTextElements.contains(tag.name))
                if !tagOnly { i = closingEnd(s, from: i, name: tag.name) }
                continue
            }
            out.append(UInt8(ascii: "<"))
            if tag.isEnd { out.append(UInt8(ascii: "/")) }
            out += tag.rawName
            if !tag.isEnd {
                for a in tag.attributes where keep(a) { out.append(UInt8(ascii: " ")); out += a.raw }
                if tag.selfClosing { out += Array(" /".utf8) }
            }
            out.append(UInt8(ascii: ">"))
        }
        return String(decoding: out, as: UTF8.self)
    }

    /// End of a comment (`<!--`), declaration (`<!`) or processing instruction (`<?`), as a browser reads it.
    static func declarationEnd(_ s: [UInt8], _ i: Int) -> Int? {
        guard i + 1 < s.count, s[i + 1] == UInt8(ascii: "!") || s[i + 1] == UInt8(ascii: "?") else { return nil }
        // In <svg>/<math> CDATA ends only at `]]>`, not at `>`: returning nil escapes the `<` as `&lt;`.
        if i + 9 <= s.count, lower(s[i..<(i + 9)]) == "<![cdata[" { return nil }
        if has(s, i, "<!--") {
            let j = i + 4
            if has(s, j, ">") { return j + 1 }
            if has(s, j, "->") { return j + 2 }
            for k in j..<s.count {
                if has(s, k, "-->") { return k + 3 }
                if has(s, k, "--!>") { return k + 4 }
            }
            return s.count
        }
        return (s[i...].firstIndex(of: UInt8(ascii: ">")) ?? s.count - 1) + 1
    }

    /// Parses a start or end tag at `start` like the HTML tokenizer does; nil when it is not a well-formed tag.
    /// On failure `stop` is where the scan ended (the end of the input for an unclosed quote or no `>`).
    static func parseTag(_ s: [UInt8], _ start: Int, stop: inout Int) -> Tag? {
        var i = start + 1
        let isEnd = i < s.count && s[i] == UInt8(ascii: "/")
        if isEnd { i += 1 }
        guard i < s.count, isAlpha(s[i]) else { return nil }
        let nameStart = i
        while i < s.count, !isSpace(s[i]), s[i] != UInt8(ascii: "/"), s[i] != UInt8(ascii: ">") {
            if s[i] == UInt8(ascii: "<") { stop = i; return nil }
            i += 1
        }
        let rawName = s[nameStart..<i]
        var attributes: [Attribute] = []
        var selfClosing = false
        while true {
            while i < s.count, isSpace(s[i]) || s[i] == UInt8(ascii: "/") {
                selfClosing = s[i] == UInt8(ascii: "/")
                i += 1
            }
            guard i < s.count else { stop = s.count; return nil }
            if s[i] == UInt8(ascii: ">") { break }
            selfClosing = false
            let a = i
            while i < s.count, !isSpace(s[i]), !"/>=".utf8.contains(s[i]) {
                if "\"'<".utf8.contains(s[i]) { stop = i; return nil }
                i += 1
            }
            guard i > a else { stop = i; return nil }
            let name = lower(s[a..<i])
            var j = i
            while j < s.count, isSpace(s[j]) { j += 1 }
            var value: ArraySlice<UInt8>?
            if j < s.count, s[j] == UInt8(ascii: "=") {
                j += 1
                while j < s.count, isSpace(s[j]) { j += 1 }
                guard j < s.count else { stop = s.count; return nil }
                if s[j] == UInt8(ascii: "\"") || s[j] == UInt8(ascii: "'") {
                    guard let close = s[(j + 1)...].firstIndex(of: s[j]) else { stop = s.count; return nil }
                    value = s[(j + 1)..<close]
                    i = close + 1
                } else {
                    let v = j
                    while j < s.count, !isSpace(s[j]), s[j] != UInt8(ascii: ">") { j += 1 }
                    value = s[v..<j]
                    i = j
                }
            }
            attributes.append(Attribute(name: name, raw: s[a..<i], value: value))
        }
        return Tag(name: lower(rawName), rawName: rawName, isEnd: isEnd, selfClosing: selfClosing,
                   attributes: attributes, end: i + 1)
    }

    /// Index after the closing tag `</name…>`; the end of the input when there is none.
    static func closingEnd(_ s: [UInt8], from: Int, name: String) -> Int {
        let needle = Array("</\(name)".utf8)
        var k = from
        while k + needle.count <= s.count {
            let after = k + needle.count
            if lower(s[k..<after]) == "</\(name)",
               after == s.count || isSpace(s[after]) || s[after] == UInt8(ascii: "/") || s[after] == UInt8(ascii: ">") {
                var stop = k + 1
                if let tag = parseTag(s, k, stop: &stop) { return tag.end }
                // Skipping what the failed parse scanned only drops more of the removed element; keeps it linear.
                k = max(stop, k + 1)
                continue
            }
            k += 1
        }
        return s.count
    }

    static func keep(_ a: Attribute) -> Bool {
        if a.name.hasPrefix("on") || a.name == "srcdoc" { return false }
        guard urlAttributes.contains(a.name), let value = a.value else { return true }
        let url = normalizedURL(value)
        // Bytes, not Characters: `:` + a combining mark is one grapheme, so hasPrefix would miss the scheme.
        if a.name == "src", url.starts(with: "data:image/".utf8) { return true }
        return !["javascript:", "vbscript:", "data:"].contains { url.starts(with: $0.utf8) }
    }

    /// Decodes the entities a scheme can hide behind, drops control characters and spaces, lowercases ASCII.
    static func normalizedURL(_ value: ArraySlice<UInt8>) -> [UInt8] {
        let c = Array(String(decoding: value, as: UTF8.self).unicodeScalars)
        var out = String.UnicodeScalarView()
        var i = 0
        while i < c.count {
            if c[i] == "&", let (scalar, length) = entity(c, i) {
                out.append(scalar)
                i += length
            } else {
                out.append(c[i])
                i += 1
            }
        }
        return String(String.UnicodeScalarView(out.filter { $0.value > 0x20 && $0.value != 0x7F })).utf8.map {
            $0 >= UInt8(ascii: "A") && $0 <= UInt8(ascii: "Z") ? $0 | 0x20 : $0
        }
    }

    /// Numeric entities (`;` optional) and the named ones that matter in a scheme.
    static func entity(_ c: [Unicode.Scalar], _ i: Int) -> (Unicode.Scalar, Int)? {
        for (name, scalar) in [("&colon;", ":"), ("&tab;", "\t"), ("&newline;", "\n")] as [(String, Unicode.Scalar)] {
            let n = name.unicodeScalars.count
            if i + n <= c.count, String(String.UnicodeScalarView(c[i..<(i + n)])).lowercased() == name {
                return (scalar, n)
            }
        }
        guard i + 1 < c.count, c[i + 1] == "#" else { return nil }
        var j = i + 2
        let hex = j < c.count && (c[j] == "x" || c[j] == "X")
        if hex { j += 1 }
        var value: UInt32 = 0
        let digitsStart = j
        while j < c.count, let d = Int(String(c[j]), radix: hex ? 16 : 10) {
            value = min(value &* (hex ? 16 : 10) &+ UInt32(d), 0x110000)
            j += 1
        }
        guard j > digitsStart else { return nil }
        if j < c.count, c[j] == ";" { j += 1 }
        return (Unicode.Scalar(value) ?? "\u{FFFD}", j - i)
    }

    static func has(_ s: [UInt8], _ i: Int, _ text: String) -> Bool {
        let t = Array(text.utf8)
        return i + t.count <= s.count && Array(s[i..<(i + t.count)]) == t
    }
    static func isAlpha(_ b: UInt8) -> Bool { (b | 0x20) >= UInt8(ascii: "a") && (b | 0x20) <= UInt8(ascii: "z") }
    static func isSpace(_ b: UInt8) -> Bool { b == 0x20 || b == 0x09 || b == 0x0A || b == 0x0C || b == 0x0D }
    static func lower(_ b: ArraySlice<UInt8>) -> String { String(decoding: b, as: UTF8.self).lowercased() }
}
