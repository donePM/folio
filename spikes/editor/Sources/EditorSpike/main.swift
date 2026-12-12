// Spike S1 (PRD v1): NSTextView (TextKit 1) + Neon, keystroke-to-display latency on a 1 MB Markdown file.
// Usage: EditorSpike [--autotype]
import AppKit
import Neon
import os
import SwiftTreeSitter
import TreeSitterMarkdown
import TreeSitterMarkdownInline
import TreeSitterYAML

let signposter = OSSignposter(subsystem: "app.folio.spike", category: .pointsOfInterest)

/// About 1 MB of Markdown: frontmatter once, then a repeated mix of every construct FR-1.10 highlights.
func makeFixture(bytes: Int = 1_000_000) -> String {
    var text = "---\ntitle: Spike S1\ntags: [editor, neon]\ndraft: false\n---\n\n"
    var i = 0
    while text.utf8.count < bytes {
        i += 1
        text += """
        # Abschnitt \(i)

        Ein Absatz mit **fett**, *kursiv*, `code`, [Link](https://example.com/\(i)) und ~~durch~~.

        - Punkt eins
        - [x] erledigt
          1. verschachtelt

        | Spalte | Wert |
        | --- | ---: |
        | a | \(i) |

        > Zitat \(i)

        ```swift
        let x = \(i)
        ```

        ```latex
        \\int_0^1 x^\(i) \\, dx
        ```

        ```math
        e^{i\\pi} + 1 = 0
        ```

        ```mermaid
        graph TD; A-->B\(i);
        ```


        """
    }
    return text
}

/// SwiftPM puts the grammar bundles next to the executable; the layout differs from an .app bundle.
func queries(_ bundle: String) -> URL {
    let dir = Bundle.main.executableURL!.deletingLastPathComponent().appendingPathComponent("\(bundle).bundle")
    let nested = dir.appendingPathComponent("Contents/Resources/queries")
    return FileManager.default.fileExists(atPath: nested.path) ? nested : dir.appendingPathComponent("queries")
}

func footprintMB() -> Double {
    var info = task_vm_info_data_t()
    var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
    let kr = withUnsafeMutablePointer(to: &info) {
        $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) }
    }
    return kr == KERN_SUCCESS ? Double(info.phys_footprint) / 1_048_576 : -1
}

final class MeasuredTextView: NSTextView {
    var samples: [Double] = []

    // Interval: keyDown until the window has drawn the change, after Neon's styling pass
    // (Neon applies styles one runloop turn after the edit, so we end on the turn after that).
    override func keyDown(with event: NSEvent) {
        let start = ContinuousClock.now
        let state = signposter.beginInterval("keystroke")
        super.keyDown(with: event)
        DispatchQueue.main.async {
            DispatchQueue.main.async {
                self.window?.displayIfNeeded()
                signposter.endInterval("keystroke", state)
                let d = ContinuousClock.now - start
                self.samples.append(Double(d.components.attoseconds) / 1e15 + Double(d.components.seconds) * 1000)
            }
        }
    }
}

@MainActor func makeHighlighter(_ textView: NSTextView) throws -> TextViewHighlighter {
    let font = NSFont.monospacedSystemFont(ofSize: 13, weight: .regular)
    let bold = NSFont.monospacedSystemFont(ofSize: 13, weight: .bold)
    textView.typingAttributes = [.foregroundColor: NSColor.textColor, .font: font]

    let markdown = try LanguageConfiguration(tree_sitter_markdown(), name: "Markdown",
                                             queriesURL: queries("TreeSitterMarkdown_TreeSitterMarkdown"))
    let inline = try LanguageConfiguration(tree_sitter_markdown_inline(), name: "MarkdownInline",
                                           queriesURL: queries("TreeSitterMarkdown_TreeSitterMarkdownInline"))
    let yaml = try LanguageConfiguration(tree_sitter_yaml(), name: "YAML",
                                         queriesURL: queries("TreeSitterYAML_TreeSitterYAML"))

    let attributes: TokenAttributeProvider = { token in
        let color: NSColor = switch token.name {
        case let n where n.hasPrefix("text.title") || n.hasPrefix("markup.heading"): .systemBlue
        case let n where n.hasPrefix("text.literal") || n.hasPrefix("markup.raw"): .systemBrown
        case let n where n.hasPrefix("text.uri") || n.hasPrefix("markup.link"): .systemTeal
        case let n where n.hasPrefix("punctuation"): .secondaryLabelColor
        case let n where n.hasPrefix("string"): .systemRed
        case let n where n.hasPrefix("property") || n.hasPrefix("field"): .systemPurple
        default: .systemOrange
        }
        let strong = token.name.hasPrefix("text.strong") || token.name.hasPrefix("markup.strong")
        return [.foregroundColor: color, .font: strong ? bold : font]
    }

    let config = TextViewHighlighter.Configuration(
        languageConfiguration: markdown,
        attributeProvider: attributes,
        languageProvider: { name in
            switch name {
            case "markdown_inline": inline
            case "yaml": yaml
            default: nil // latex/math/mermaid/swift fences: no grammar in the spike, the fence itself is highlighted
            }
        },
        locationTransformer: { _ in nil }
    )
    return try TextViewHighlighter(textView: textView, configuration: config)
}

@MainActor
final class Delegate: NSObject, NSApplicationDelegate {
    var window: NSWindow!
    var textView: MeasuredTextView!
    var highlighter: TextViewHighlighter!

    func applicationDidFinishLaunching(_ notification: Notification) {
        textView = MeasuredTextView(usingTextLayoutManager: false) // force TextKit 1
        precondition(textView.textLayoutManager == nil, "TextKit 2 is active")
        textView.layoutManager?.allowsNonContiguousLayout = true
        textView.isRichText = false
        textView.allowsUndo = true
        textView.usesFindBar = true
        textView.isContinuousSpellCheckingEnabled = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isVerticallyResizable = true
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true

        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 900, height: 700))
        scroll.hasVerticalScroller = true
        scroll.documentView = textView
        scroll.hasVerticalRuler = true
        scroll.verticalRulerView = NSRulerView(scrollView: scroll, orientation: .verticalRuler)
        scroll.rulersVisible = true

        let fixture = makeFixture()
        let loadState = signposter.beginInterval("load")
        let t0 = ContinuousClock.now
        textView.string = fixture
        do { highlighter = try makeHighlighter(textView) } catch { fatalError("highlighter: \(error)") }
        signposter.endInterval("load", loadState)
        print("S1 fixture: \(fixture.utf8.count) bytes, load+highlighter \(ContinuousClock.now - t0)")

        window = NSWindow(contentRect: scroll.frame, styleMask: [.titled, .closable, .resizable, .miniaturizable],
                          backing: .buffered, defer: false)
        window.title = "EditorSpike (S1)"
        window.contentView = scroll
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(textView)
        highlighter.observeEnclosingScrollView()

        // Cursor in the middle of the document: worst case for reparsing.
        let mid = (fixture as NSString).lineRange(for: NSRange(location: fixture.utf16.count / 2, length: 0)).location
        textView.setSelectedRange(NSRange(location: mid, length: 0))
        textView.scrollRangeToVisible(textView.selectedRange())
        NSApp.activate()

        if CommandLine.arguments.contains("--autotype") { autotype(remaining: 200) }
    }

    /// Types 200 characters through keyDown, 50 ms apart, then prints mean/max and the memory footprint.
    func autotype(remaining: Int) {
        guard remaining > 0 else { return report() }
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(50)) { [self] in
            let ch = remaining % 10 == 0 ? " " : String(UnicodeScalar(UInt8(97 + remaining % 26)))
            let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                         windowNumber: window.windowNumber, context: nil, characters: ch,
                                         charactersIgnoringModifiers: ch, isARepeat: false, keyCode: 0)!
            textView.keyDown(with: event)
            autotype(remaining: remaining - 1)
        }
    }

    func report() {
        // Let the last measurement finish.
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(200)) { [self] in
            let s = textView.samples
            guard !s.isEmpty else { return print("S1 no samples") }
            let sorted = s.sorted()
            print(String(format: "S1 keystroke→display: n=%d mean=%.2f ms p95=%.2f ms max=%.2f ms (goal ≤ 16 ms)",
                         s.count, s.reduce(0, +) / Double(s.count), sorted[Int(Double(s.count - 1) * 0.95)], sorted.last!))
            print(String(format: "S1 memory footprint: %.0f MB", footprintMB()))
        }
    }
}

setvbuf(stdout, nil, _IOLBF, 0) // results show up immediately when stdout is a pipe or file
let app = NSApplication.shared
let delegate = Delegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
