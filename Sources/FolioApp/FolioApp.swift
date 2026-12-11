import SwiftUI
import FolioCore

@main
struct FolioApp: App {
    var body: some Scene {
        WindowGroup { Text(FolioCore.name).padding() }
    }
}
