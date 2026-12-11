// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Folio",
    platforms: [.macOS(.v26)],
    products: [.executable(name: "Folio", targets: ["FolioApp"])],
    targets: [
        .target(name: "FolioCore"),
        .executableTarget(name: "FolioApp", dependencies: ["FolioCore"]),
        // One test target only: SwiftPM passes the swift-testing macro plugin to just one test target.
        // SwiftPM sometimes drops the TestingMacros plugin from the compile command (`plugin for module 'TestingMacros' not found`); the explicit path keeps `swift build --build-tests` working.
        .testTarget(
            name: "FolioTests",
            dependencies: ["FolioCore"],
            swiftSettings: [.unsafeFlags(["-plugin-path", "/Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing"])]
        ),
    ]
)
