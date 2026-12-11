import Foundation
import Testing
@testable import FolioCore

/// Spec regression (FR-1.13): every example of the CommonMark and GFM spec renders as written,
/// except the known differences below.
@Suite struct SpecTests {
    struct Example { var number: Int; var markdown: String; var html: String }

    static func examples(_ file: String) throws -> [Example] {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("../Fixtures/\(file)")
        let fence = String(repeating: "`", count: 32)
        var result: [Example] = [], md: [String] = [], out: [String] = []
        var state = 0 // 0 outside, 1 markdown, 2 html
        for line in try String(contentsOf: url, encoding: .utf8).components(separatedBy: "\n") {
            if state == 0, line.hasPrefix(fence + " example") { state = 1; md = []; out = [] }
            else if state == 1, line == "." { state = 2 }
            else if state == 2, line == fence {
                state = 0
                let text = { (l: [String]) in l.map { $0 + "\n" }.joined().replacingOccurrences(of: "→", with: "\t") }
                result.append(Example(number: result.count + 1, markdown: text(md), html: text(out)))
            }
            else if state == 1 { md.append(line) }
            else if state == 2 { out.append(line) }
        }
        return result
    }

    /// Examples that cmark-gfm with all extensions renders differently than the spec text says.
    static let knownCommonMark: Set<Int> = [
        279, 280, // task lists: cmark-gfm writes `<input type="checkbox" disabled="" />`, the spec `<input disabled="" type="checkbox">`
        610, 614, 616, 619, 620, // the autolink extension also links text the spec example leaves alone
        652, // tagfilter is off on purpose: HTMLSanitizer removes dangerous tags instead of escaping them
    ]
    static let knownGFM: Set<Int> = [
        20, // a crash test whose expected output is the placeholder `<IGNORE>`
        22, // tagfilter is off on purpose (see 652 above)
    ]

    static func failures(_ file: String) throws -> [Int] {
        try examples(file).filter { Markdown.rawHTML($0.markdown, sourcepos: false) != $0.html }.map(\.number)
    }

    @Test func commonMark() throws {
        let failed = try Self.failures("commonmark-spec.txt")
        #expect(Set(failed) == Self.knownCommonMark, "\(failed)")
    }

    @Test func gfmExtensions() throws {
        let failed = try Self.failures("gfm-extensions.txt")
        #expect(Set(failed) == Self.knownGFM, "\(failed)")
    }
}
