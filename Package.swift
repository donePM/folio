// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Folio",
    platforms: [.macOS(.v26)],
    products: [.executable(name: "Folio", targets: ["FolioApp"])],
    dependencies: [
        .package(url: "https://github.com/swiftlang/swift-cmark", from: "0.9.0"),
        .package(url: "https://github.com/jpsim/Yams", from: "6.3.0"),
        // Editor highlighting (FR-1.10, spike S1): Neon main for injections. Neon itself requires SwiftTreeSitter
        // `branch: "main"`, and SwiftPM rejects a different revision requirement here, so Package.resolved pins it
        // (cbe31cb) and scripts/bundle.sh and scripts/test.sh build with --force-resolved-versions.
        // tree-sitter-yaml 0.7.1+ does not link under SwiftPM (missing scanner.c).
        .package(url: "https://github.com/ChimeHQ/SwiftTreeSitter", branch: "main"),
        .package(url: "https://github.com/ChimeHQ/Neon", revision: "38cf4a6a05a6aa1e038b65a16f773c77d4145efc"),
        .package(url: "https://github.com/tree-sitter-grammars/tree-sitter-markdown", exact: "0.5.4"),
        .package(url: "https://github.com/tree-sitter-grammars/tree-sitter-yaml", exact: "0.7.0"),
    ],
    targets: [
        .target(name: "FolioCore", dependencies: [
            .product(name: "cmark-gfm", package: "swift-cmark"),
            .product(name: "cmark-gfm-extensions", package: "swift-cmark"),
            .product(name: "Yams", package: "Yams"),
        ]),
        // Editor highlighting; the grammars stay out of FolioCore so the Quick Look extension stays small.
        .target(name: "FolioEditor", dependencies: [
            .product(name: "SwiftTreeSitterLayer", package: "SwiftTreeSitter"),
            .product(name: "Neon", package: "Neon"),
            .product(name: "TreeSitterMarkdown", package: "tree-sitter-markdown"),
            .product(name: "TreeSitterYAML", package: "tree-sitter-yaml"),
        ]),
        .executableTarget(name: "FolioApp", dependencies: [
            "FolioCore", "FolioEditor", .product(name: "Neon", package: "Neon"),
        ]),
        // Quick Look extension (FR-1.7); scripts/bundle.sh wraps the binary in Contents/PlugIns/FolioQuickLook.appex.
        .executableTarget(
            name: "FolioQuickLook", dependencies: ["FolioCore"],
            swiftSettings: [.unsafeFlags(["-application-extension"])],
            linkerSettings: [
                .unsafeFlags(["-application-extension", "-Xlinker", "-e", "-Xlinker", "_NSExtensionMain"]),
                .linkedFramework("QuickLookUI"),
            ]),
        // One test target only: SwiftPM passes the swift-testing macro plugin to just one test target.
        .testTarget(name: "FolioTests", dependencies: ["FolioCore", "FolioEditor"]),
    ]
)
