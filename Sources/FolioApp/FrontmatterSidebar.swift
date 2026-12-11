import AppKit
import FolioCore
import SwiftUI

extension NSColor {
    /// Amber accent of folio.css (--accent), light and dark.
    static let folioAccent = NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? NSColor(srgbRed: 0xF5 / 255, green: 0x9E / 255, blue: 0x0B / 255, alpha: 1)
            : NSColor(srgbRed: 0xB4 / 255, green: 0x53 / 255, blue: 0x09 / 255, alpha: 1)
    }
}

@Observable final class SidebarModel {
    var frontmatter: Frontmatter?
}

/// Frontmatter as a key-value list (FR-1.20, FR-1.21), after docs/mockups/viewer.png.
struct FrontmatterSidebar: View {
    let model: SidebarModel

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
