import Foundation
import Testing
@testable import FolioCore

/// NFR-6: no input may hang, crash or let a script through.
@Suite struct FuzzTests {
    struct SplitMix64 {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
        mutating func below(_ n: Int) -> Int { Int(next() % UInt64(n)) }
    }

    static let pieces = [
        "# Titel\n", "- a\n- [ ] b\n", "> zitat\n", "| a | b |\n|---|---|\n| 1 | 2 |\n", "**fett** _k_ ~~x~~\n",
        "[link](javascript:alert(1))\n", "![b](x.png)\n", "[^1]\n\n[^1]: fn\n", "`code`\n", "\n",
        "---\n", "...\n", "title: x\n", "tags: [a, b]\n", "meta:\n  k: v\n", "a: &x [1]\nb: *x\n", "key: \"open\n",
        "```math\nx^2\n```\n", "```mermaid\ngraph TD; A-->B\n```\n", "```\nunclosed\n",
        "<script>alert(1)</script>\n", "<img src=x onerror=alert(1)>\n", "<div onclick=x>d</div>\n",
        "<svg><script>x</script></svg>\n", "<iframe src=x></iframe>\n", "<scr<script>ipt>\n",
    ]

    func check(_ data: Data) {
        let doc = Document.render(data: data)
        #expect(!doc.html.lowercased().contains("<script"))
    }

    @Test func generated() {
        var rng = SplitMix64(state: 0x5EED)
        for _ in 0..<500 {
            var data = Data()
            for _ in 0..<(1 + rng.below(12)) {
                if rng.below(8) == 0 {
                    data += Data((0..<rng.below(16)).map { _ in UInt8(truncatingIfNeeded: rng.next()) })
                } else {
                    data += Data(Self.pieces[rng.below(Self.pieces.count)].utf8)
                }
            }
            check(data)
        }
    }

    @Test func hostile() {
        let bomb = "---\na: &a [x, x, x, x, x, x, x, x, x]\nb: &b [*a, *a, *a, *a, *a, *a, *a, *a, *a]\n"
            + "c: &c [*b, *b, *b, *b, *b, *b, *b, *b, *b]\nd: &d [*c, *c, *c, *c, *c, *c, *c, *c, *c]\n"
            + "e: &e [*d, *d, *d, *d, *d, *d, *d, *d, *d]\nf: [*e, *e, *e, *e, *e, *e, *e, *e, *e]\n---\n"
        for text in [String(repeating: ">", count: 10_000), String(repeating: "[", count: 10_000),
                     "---\n" + String(repeating: "a: 1\n", count: 1000), bomb] {
            check(Data(text.utf8))
        }
        // Deep nesting would overflow the stack in Yams.compose.
        for yaml in ["a: " + String(repeating: "[", count: 100_000), "a: " + String(repeating: "{a: ", count: 20_000),
                     (0..<200).map { String(repeating: " ", count: $0) + "k:" }.joined(separator: "\n"),
                     String(repeating: "- ", count: 50_000) + "x"] {
            check(Data(("---\n" + yaml + "\n---\n").utf8))
            #expect(Frontmatter.parse(yaml) == .error(line: nil))
        }
        #expect(Frontmatter.parse(String(bomb.dropFirst(4).dropLast(4))) == .error(line: nil))
        check(Data([0xC0, 0x80, 0xED, 0xA0, 0x80, 0xF8]))
    }
}
