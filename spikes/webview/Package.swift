// swift-tools-version: 6.2
// Spikes S1/S2: separate package so the main package stays untouched.
import PackageDescription

let package = Package(
    name: "WebViewSpike",
    platforms: [.macOS(.v26)],
    targets: [.executableTarget(name: "WebViewSpike")]
)
