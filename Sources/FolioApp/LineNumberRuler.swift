import AppKit
import FolioCore

/// Line numbers beside the editor (FR-1.10) with Git change marks (FR-1.27); draws only the visible lines.
final class LineNumberRuler: NSRulerView {
    private var lines = SourceLines("")
    private var linesStale = true
    /// Git marks by 1-based line; `.deleted` sits above its line, one past the last line means below it.
    var marks: [Int: GitMark] = [:] { didSet { needsDisplay = true } }

    // Fixed colors that also differ in brightness: light green against dark blue, in both appearances.
    private static let added = NSColor(name: nil) { $0.isDark ? NSColor(srgbRed: 0.19, green: 0.82, blue: 0.35, alpha: 1)
                                                               : NSColor(srgbRed: 0.20, green: 0.78, blue: 0.35, alpha: 1) }
    private static let modified = NSColor(name: nil) { $0.isDark ? NSColor(srgbRed: 0.16, green: 0.42, blue: 1, alpha: 1)
                                                                  : NSColor(srgbRed: 0.04, green: 0.38, blue: 1, alpha: 1) }

    init(textView: NSTextView) {
        super.init(scrollView: nil, orientation: .verticalRuler)
        clientView = textView
        ruleThickness = 36
        NotificationCenter.default.addObserver(self, selector: #selector(invalidateLines), name: NSText.didChangeNotification,
                                               object: textView)
    }

    required init(coder: NSCoder) { fatalError("no nib") }

    override var isFlipped: Bool { true }

    // shortcut: rescans the whole text on each edit, make it incremental if spike S1 shows it over budget.
    @objc func invalidateLines() {
        linesStale = true
        needsDisplay = true
    }

    override func viewDidMoveToSuperview() {
        super.viewDidMoveToSuperview()
        guard let clip = scrollView?.contentView else { return }
        clip.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(scrolled), name: NSView.boundsDidChangeNotification,
                                               object: clip)
    }

    @objc private func scrolled() { needsDisplay = true }

    override func drawHashMarksAndLabels(in rect: NSRect) {
        guard let textView = clientView as? NSTextView, let layout = textView.layoutManager,
              let container = textView.textContainer else { return }
        let text = textView.string as NSString
        if linesStale { lines = SourceLines(textView.string); linesStale = false }
        let font = NSFont.monospacedDigitSystemFont(ofSize: max((textView.font?.pointSize ?? 13) - 2, 9), weight: .regular)
        let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.secondaryLabelColor]

        // Width follows the number of digits of the last line.
        let digits = String(lines.starts.count).count
        let width = ceil(("8" as NSString).size(withAttributes: attributes).width * CGFloat(max(digits, 2))) + 16
        if ruleThickness != width { ruleThickness = width }

        // The layout manager works in container coordinates, shifted by the inset.
        let visible = textView.visibleRect.offsetBy(dx: -textView.textContainerOrigin.x, dy: -textView.textContainerOrigin.y)
        let glyphs = layout.glyphRange(forBoundingRect: visible, in: container)
        let chars = layout.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
        let origin = convert(NSPoint.zero, from: textView).y + textView.textContainerOrigin.y
        var line = lines.line(at: chars.location)
        while line <= lines.starts.count {
            let start = lines.offset(ofLine: line)
            if start > NSMaxRange(chars) { break }
            let fragment = start < text.length
                ? layout.lineFragmentRect(forGlyphAt: layout.glyphIndexForCharacter(at: start), effectiveRange: nil)
                : layout.extraLineFragmentRect // the empty line after a final newline
            let label = String(line) as NSString
            let size = label.size(withAttributes: attributes)
            label.draw(at: NSPoint(x: ruleThickness - size.width - 8, y: origin + fragment.minY + (fragment.height - size.height) / 2),
                       withAttributes: attributes)
            let top = origin + fragment.minY
            switch marks[line] {
            case .added?: Self.added.setFill(); NSRect(x: ruleThickness - 3, y: top, width: 3, height: fragment.height).fill()
            case .modified?: Self.modified.setFill(); NSRect(x: ruleThickness - 3, y: top, width: 3, height: fragment.height).fill()
            case .deleted?: drawDeleted(at: top)
            case nil: break
            }
            if line == lines.starts.count, marks[line + 1] == .deleted { drawDeleted(at: top + fragment.height) }
            line += 1
        }
    }

    /// Red triangle on the line boundary, pointing into the text.
    private func drawDeleted(at y: CGFloat) {
        let path = NSBezierPath()
        path.move(to: NSPoint(x: ruleThickness - 5, y: y - 4))
        path.line(to: NSPoint(x: ruleThickness, y: y))
        path.line(to: NSPoint(x: ruleThickness - 5, y: y + 4))
        path.close()
        NSColor.systemRed.setFill()
        path.fill()
    }
}

private extension NSAppearance {
    var isDark: Bool { bestMatch(from: [.aqua, .darkAqua]) == .darkAqua }
}
