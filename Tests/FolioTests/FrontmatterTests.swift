import Testing
@testable import FolioCore

@Suite struct FrontmatterTests {
    func parse(_ text: String) -> Frontmatter? { Frontmatter.split(text).yaml.map(Frontmatter.parse) }
    func entry(_ key: String, _ value: Frontmatter.Value) -> Frontmatter.Entry { .init(key: key, value: value) }

    @Test func noFrontmatter() {
        #expect(parse("# Titel\n\n---\na: 1\n---") == nil)
        #expect(Frontmatter.split("Text").lines == 0)
    }

    @Test func scalarsAndEmptyKeepOrder() {
        #expect(parse("---\ntitle: Folio\nstatus:\nb: ~\n---\n# x") ==
                .entries([entry("title", .text("Folio")), entry("status", .empty), entry("b", .empty)]))
    }

    @Test func list() {
        #expect(parse("---\ntags: [a, b]\n---\n") == .entries([entry("tags", .list(["a", "b"]))]))
    }

    @Test func nestedMapAndThirdLevel() {
        let fm = parse("---\nmeta:\n  author: Rok\n  tags:\n    - x\n  deep:\n    k: v\n---\n")
        #expect(fm == .entries([entry("meta", .map([
            entry("author", .text("Rok")), entry("tags", .list(["x"])), entry("deep", .yaml("k: v\n")),
        ]))]))
    }

    @Test func brokenYAMLReportsFileLine() {
        // Errors count file lines: `---` is line 1, so YAML line 1 is file line 2.
        #expect(parse("---\nkey: \"x\n---\n") == .error(line: 2))
        // An unclosed flow list is reported where the block ends, at the closing `---` (file line 5).
        #expect(parse("---\na: 1\nb: [\nc: 2\n---\n") == .error(line: 5))
    }

    @Test func rootNotAMap() {
        #expect(parse("---\n- a\n- b\n---\n") == .error(line: 2))
    }

    @Test func endsWithDots() {
        let split = Frontmatter.split("---\r\na: 1\r\n...\r\nText")
        #expect(split.yaml == "a: 1" && split.body == "Text" && split.lines == 3)
    }

    @Test func missingEndLine() {
        #expect(Frontmatter.split("---\na: 1\n# Titel").yaml == nil)
    }

    @Test func pills() {
        let fm = parse("---\ntitle: A <b>\ntags: [x, y]\nempty:\nmeta: {a: 1}\nmore: 2\n---\n")!
        let html = fm.pillsHTML()
        #expect(html.contains("<span class=\"folio-pill-key\">title<span class=\"folio-sr\">: </span></span><span class=\"folio-pill-value\" title=\"A &lt;b&gt;\">A &lt;b&gt;</span>"))
        #expect(html.contains(">x, y</span>"))
        #expect(html.contains(">–</span>"))
        #expect(!html.contains("meta"))
        #expect(html.contains("<span aria-hidden=\"true\">+2</span><span class=\"folio-sr\">2 more entries</span>"))
        #expect(parse("---\na: 1\n---\n")!.pillsHTML().contains("folio-pill-more") == false)
        #expect(Frontmatter.error(line: 1).pillsHTML() == "")
        #expect(Frontmatter.entries([]).pillsHTML() == "")
    }
}
