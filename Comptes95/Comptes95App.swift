import SwiftUI

@main
struct Comptes95App: App {
    static var isRunningTests: Bool { ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil }

    var body: some Scene {
        WindowGroup("Comptes 95") {
            if Self.isRunningTests { Text("Tests") } else { Text("Comptes 95") }
        }
        .defaultSize(width: 1280, height: 820)
    }
}
