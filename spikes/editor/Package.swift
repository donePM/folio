// swift-tools-version: 6.2
// Spike S1 (PRD v1): separate package so the main package stays untouched.
import PackageDescription

let package = Package(
    name: "EditorSpike",
    platforms: [.macOS(.v26)],
    dependencies: [
        // Neon 0.6.0 (last tag) has no injections; Neon main has them and requires SwiftTreeSitter branch main.
        // Package.resolved pins the exact revision (cbe31cb).
        .package(url: "https://github.com/ChimeHQ/SwiftTreeSitter", branch: "main"),
        .package(url: "https://github.com/ChimeHQ/Neon", revision: "38cf4a6a05a6aa1e038b65a16f773c77d4145efc"),
        .package(url: "https://github.com/tree-sitter-grammars/tree-sitter-markdown", exact: "0.5.4"),
        .package(url: "https://github.com/tree-sitter-grammars/tree-sitter-yaml", exact: "0.7.0"),
        // 0.7.1+ adds scanner.c via a relative FileManager check that fails under SwiftPM: undefined scanner symbols.
    ],
    targets: [
        .executableTarget(
            name: "EditorSpike",
            dependencies: [
                .product(name: "SwiftTreeSitterLayer", package: "SwiftTreeSitter"),
                .product(name: "Neon", package: "Neon"),
                .product(name: "TreeSitterMarkdown", package: "tree-sitter-markdown"),
                .product(name: "TreeSitterYAML", package: "tree-sitter-yaml"),
            ]
        )
    ]
)
