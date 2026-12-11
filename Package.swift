// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Folio",
    platforms: [.macOS(.v26)],
    products: [.executable(name: "Folio", targets: ["FolioApp"])],
    dependencies: [
        .package(url: "https://github.com/swiftlang/swift-cmark", from: "0.9.0"),
        .package(url: "https://github.com/jpsim/Yams", from: "6.3.0"),
    ],
    targets: [
        .target(name: "FolioCore", dependencies: [
            .product(name: "cmark-gfm", package: "swift-cmark"),
            .product(name: "cmark-gfm-extensions", package: "swift-cmark"),
            .product(name: "Yams", package: "Yams"),
        ]),
        .executableTarget(name: "FolioApp", dependencies: ["FolioCore"]),
        // Quick Look extension (FR-1.7); scripts/bundle.sh wraps the binary in Contents/PlugIns/FolioQuickLook.appex.
        .executableTarget(
            name: "FolioQuickLook", dependencies: ["FolioCore"],
            swiftSettings: [.unsafeFlags(["-application-extension"])],
            linkerSettings: [
                .unsafeFlags(["-application-extension", "-Xlinker", "-e", "-Xlinker", "_NSExtensionMain"]),
                .linkedFramework("QuickLookUI"),
            ]),
        // One test target only: SwiftPM passes the swift-testing macro plugin to just one test target.
        .testTarget(name: "FolioTests", dependencies: ["FolioCore"]),
    ]
)
