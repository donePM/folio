import AppKit
import FolioCore
import SwiftUI

extension NSColor {
    /// Amber accent, darker than folio.css in light mode: the sidebar sits on the grey window background (AA, NFR-8).
    static let folioAccent = NSColor(name: nil) { appearance in
        let rgb: Int = switch appearance.bestMatch(from: [.aqua, .darkAqua, .accessibilityHighContrastAqua,
                                                          .accessibilityHighContrastDarkAqua]) {
        case .darkAqua: 0xF59E0B
        case .accessibilityHighContrastDarkAqua: 0xFCD34D
        case .accessibilityHighContrastAqua: 0x78350F
        default: 0x92400E
        }
        return NSColor(srgbRed: CGFloat(rgb >> 16) / 255, green: CGFloat(rgb >> 8 & 0xFF) / 255,
                       blue: CGFloat(rgb & 0xFF) / 255, alpha: 1)
    }
}

@Observable final class SidebarModel {
    var frontmatter: Frontmatter?
}

/// Frontmatter as a key-value list (FR-1.20, FR-1.21), after docs/mockups/viewer.png.
struct FrontmatterSidebar: View {
    let model: SidebarModel
    @State private var position = ScrollPosition()
    @State private var geometry: ScrollGeometry?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                switch model.frontmatter {
                case let .entries(entries)?:
                    header(entries.count == 1 ? Text("1 entry") : Text("\(entries.count) entries"))
                    ForEach(entries.indices, id: \.self) { EntryView(entry: entries[$0]) }
                case let .error(line)?:
                    header(nil)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Error in frontmatter")
                        if let line { Text("Line \(line)").foregroundStyle(.secondary) }
                    }
                    .accessibilityElement(children: .combine)
                case nil:
                    EmptyView()
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .textSelection(.enabled)
        .scrollPosition($position)
        .onScrollGeometryChange(for: ScrollGeometry.self) { $0 } action: { geometry = $1 }
        // WCAG 2.1.1: the list is reachable by Tab and scrolls with the arrow, page, home and end keys.
        .focusable()
        .onKeyPress(keys: [.upArrow, .downArrow, .pageUp, .pageDown, .home, .end]) { press in
            scroll(press.key)
            return .handled
        }
    }

    private func scroll(_ key: KeyEquivalent) {
        guard let g = geometry else { return }
        let page = max(g.containerSize.height - 40, 40)
        let step: CGFloat = switch key {
        case .upArrow: -40
        case .downArrow: 40
        case .pageUp: -page
        case .pageDown: page
        case .home: -.infinity
        default: .infinity
        }
        let maxY = max(g.contentSize.height - g.containerSize.height, 0)
        position.scrollTo(y: min(max(g.contentOffset.y + step, 0), maxY))
    }

    private func header(_ count: Text?) -> some View {
        HStack {
            Text("Frontmatter").textCase(.uppercase).fontWeight(.semibold).accessibilityAddTraits(.isHeader)
            Spacer()
            count
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }
}

private struct EntryView: View {
    let entry: Frontmatter.Entry

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(verbatim: entry.key).fontWeight(.semibold).foregroundStyle(Color(nsColor: .folioAccent))
            ValueView(value: entry.value)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(entry.key): \(spoken(entry.value))"))
    }
}

private struct ValueView: View {
    let value: Frontmatter.Value

    var body: some View {
        switch value {
        case let .text(text):
            Text(verbatim: text)
        case .empty:
            Text("empty").italic().foregroundStyle(.secondary)
        case let .list(items):
            Text(verbatim: items.joined(separator: ", "))
        case let .map(entries):
            VStack(alignment: .leading, spacing: 2) {
                ForEach(entries.indices, id: \.self) { i in
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(verbatim: "\(entries[i].key):").foregroundStyle(.secondary)
                        ValueView(value: entries[i].value)
                    }
                }
            }
            .padding(.leading, 10)
            .overlay(alignment: .leading) { Rectangle().fill(.separator).frame(width: 1) }
        case let .yaml(yaml):
            Text(verbatim: yaml).font(.system(.caption, design: .monospaced))
        }
    }
}

/// The value as VoiceOver reads it ("Key: value").
private func spoken(_ value: Frontmatter.Value) -> String {
    switch value {
    case let .text(text), let .yaml(text): text
    case .empty: String(localized: "empty")
    case let .list(items): items.joined(separator: ", ")
    case let .map(entries): entries.map { "\($0.key): \(spoken($0.value))" }.joined(separator: ", ")
    }
}
