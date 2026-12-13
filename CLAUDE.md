# CLAUDE.md

Folio: SwiftUI app for macOS 26, built with the Command Line Tools, without Xcode.

- Build: `SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk swift build --disable-sandbox --force-resolved-versions` (`--force-resolved-versions`: `Package.resolved` pins SwiftTreeSitter, see `Package.swift`)
- Tests: `scripts/test.sh --disable-sandbox` (Swift Testing; retries once when the macro plugin is missing)
- App: `make app` builds `build/Folio.app`, `make run` builds and starts it (`scripts/bundle.sh`).
- Always pass `--disable-sandbox`: the factory already runs every command in a sandbox, and a second one fails.
- No XCTest, no xcodebuild, no .xcodeproj. One test target (`FolioTests`); add new test files there.
- Logic goes into `FolioCore` so it can be tested; `FolioApp` holds only the SwiftUI shell.
- `App/` holds the bundle's `Info.plist` and `*.lproj/Localizable.strings`; `web/` holds the render template (from slice 3).
- PRD and mockups live in `docs/`.
