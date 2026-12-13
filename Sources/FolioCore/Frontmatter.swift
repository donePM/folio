import Yams

/// YAML frontmatter (FR-1.6), as the model for the frontmatter view (FR-1.20, FR-1.21).
public enum Frontmatter: Equatable, Sendable {
    case entries([Entry])
    /// Unparseable YAML or a root that is not a map; `line` counts from the start of the file.
    case error(line: Int?)

    public struct Entry: Equatable, Sendable {
        public let key: String
        public let value: Value
    }

    public indirect enum Value: Equatable, Sendable {
        case text(String)
        case empty
        case list([String])
        case map([Entry])
        /// Anything nested deeper than the first map level, serialized back to YAML.
        case yaml(String)
    }

    /// Splits off a frontmatter block: first line exactly `---`, ends at the next line `---` or `...`.
    /// `lines` is the number of lines the block takes, closing line included (0 without frontmatter).
    public static func split(_ text: String) -> (yaml: String?, body: String, lines: Int) {
        // Only LF, CRLF and CR end a line (CommonMark, YAML 1.2); not U+2028, U+0085, VT or FF.
        let lines = text.split(omittingEmptySubsequences: false,
                               whereSeparator: { $0 == "\n" || $0 == "\r\n" || $0 == "\r" })
        guard lines.count > 1, lines[0] == "---",
              let end = (1..<lines.count).first(where: { lines[$0] == "---" || lines[$0] == "..." })
        else { return (nil, text, 0) }
        let yaml = lines[1..<end].joined(separator: "\n")
        // The body stays the untouched rest of the original text.
        let body = end + 1 < lines.count ? String(text[lines[end + 1].startIndex...]) : ""
        return (yaml, body, end + 1)
    }

    /// Parses the YAML of `split`; the error line is shifted by one for the opening `---`.
    public static func parse(_ yaml: String) -> Frontmatter {
        guard yaml.utf8.count <= maxBytes, !tooDeep(yaml) else { return .error(line: nil) }
        do {
            guard let root = try Yams.compose(yaml: yaml) else { return .entries([]) }
            guard case let .mapping(map) = root else { return .error(line: root.mark.map { $0.line + 1 }) }
            var budget = maxNodes
            guard fits(root, &budget) else { return .error(line: nil) }
            return .entries(map.map { Entry(key: text($0.key), value: value($0.value, nested: false)) })
        } catch let YamlError.scanner(_, _, mark, _), let YamlError.parser(_, _, mark, _),
                let YamlError.composer(_, _, mark, _) {
            return .error(line: mark.line + 1)
        } catch {
            return .error(line: nil)
        }
    }

    /// Quick Look header: the first `limit` entries as key/value pills, then "+N" for the rest. Escaped HTML.
    public func pillsHTML(limit: Int = 3) -> String {
        guard case let .entries(entries) = self, !entries.isEmpty else { return "" }
        // The hidden ": " keeps key and value apart for VoiceOver and copied text.
        let pills = entries.prefix(limit).map { e in
            let value = HTMLExport.escape(Self.summary(e.value))
            return "<span class=\"folio-pill\"><span class=\"folio-pill-key\">\(HTMLExport.escape(e.key))<span class=\"folio-sr\">: </span></span>"
                + "<span class=\"folio-pill-value\" title=\"\(value)\">\(value)</span></span>"
        }
        let rest = entries.count - limit
        let more = rest > 0
            ? "<span class=\"folio-pill-more\"><span aria-hidden=\"true\">+\(rest)</span><span class=\"folio-sr\">"
                + HTMLExport.escape(String(localized: "\(rest) more entries")) + "</span></span>"
            : ""
        return "<div class=\"folio-frontmatter\">\(pills.joined())\(more)</div>"
    }

    /// One line per value; the pill truncates it with an ellipsis.
    static func summary(_ value: Value) -> String {
        switch value {
        case let .text(s): return s.split(whereSeparator: \.isNewline).joined(separator: " ")
        case .empty: return "–"
        case let .list(items): return items.joined(separator: ", ")
        case let .map(entries): return entries.map(\.key).joined(separator: ", ")
        case let .yaml(s): return s.split(whereSeparator: \.isNewline).joined(separator: " ")
        }
    }

    /// Aliases are expanded on serialize, so an anchor bomb would grow exponentially; cap the tree size.
    static let maxNodes = 10_000
    static let maxBytes = 100_000
    static let maxDepth = 64

    /// Yams composes recursively, so deep nesting would overflow the stack; reject it before parsing.
    /// Upper bound per line: open flow brackets plus the block prefix (indent, `- `, `? `, `: `), since
    /// every block level needs at least one more column. Brackets inside quotes count too (false alarms only).
    static func tooDeep(_ yaml: String) -> Bool {
        var flow = 0
        for line in yaml.split(separator: "\n", omittingEmptySubsequences: false) {
            let prefix = line.prefix(while: { " \t-?:".contains($0) }).count
            if prefix > maxDepth { return true }
            for c in line.utf8 {
                if c == UInt8(ascii: "[") || c == UInt8(ascii: "{") { flow += 1 }
                if c == UInt8(ascii: "]") || c == UInt8(ascii: "}") { flow = max(0, flow - 1) }
                if flow + prefix > maxDepth { return true }
            }
        }
        return false
    }

    static func fits(_ node: Node, _ budget: inout Int) -> Bool {
        budget -= 1
        if budget < 0 { return false }
        switch node {
        case let .mapping(m): return m.allSatisfy { fits($0.key, &budget) && fits($0.value, &budget) }
        case let .sequence(s): return s.allSatisfy { fits($0, &budget) }
        case .scalar, .alias: return true
        }
    }

    static func value(_ node: Node, nested: Bool) -> Value {
        switch node {
        case let .scalar(s): return node.null == nil ? .text(s.string) : .empty
        case let .sequence(seq) where seq.allSatisfy({ $0.scalar != nil }):
            return .list(seq.map { text($0) })
        case let .mapping(map) where !nested:
            return .map(map.map { Entry(key: text($0.key), value: value($0.value, nested: true)) })
        default:
            return .yaml((try? Yams.serialize(node: node)) ?? "")
        }
    }

    static func text(_ node: Node) -> String {
        node.scalar?.string ?? ((try? Yams.serialize(node: node)) ?? "")
    }
}
