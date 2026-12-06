import SwiftData
import SwiftUI

@main
struct Comptes95App: App {
    static var isRunningTests: Bool { ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil }

    var body: some Scene {
        WindowGroup("Comptes 95") {
            if Self.isRunningTests { Text("Tests") } else { RootView() }
        }
        .defaultSize(width: 1280, height: 820)
    }
}

struct RootView: View {
    @State private var container: ModelContainer?
    @State private var error: String?
    @State private var folder = AppSettings.dataFolder

    var body: some View {
        Group {
            if let container {
                MainView(storeURL: DataLocation.storeURL(in: folder)).modelContainer(container)
            } else if let error {
                VStack(spacing: 12) {
                    Text("Impossible d'ouvrir les données").font(Win95.fontBold)
                    Text(error).font(Win95.font)
                    HStack {
                        Button("Choisir un dossier…", action: chooseFolder).buttonStyle(Win95ButtonStyle())
                        Button("Réessayer", action: open).buttonStyle(Win95ButtonStyle())
                    }
                }
                .padding(30).background(Win95.face).win95Bevel()
                .frame(maxWidth: .infinity, maxHeight: .infinity).background(Color(red: 0, green: 0.5, blue: 0.5))
            } else {
                Color(red: 0, green: 0.5, blue: 0.5)
            }
        }
        .frame(minWidth: 1000, minHeight: 640)
        .onAppear { if container == nil { open() } }
    }

    private func open() {
        do {
            // Sauvegarde du jour avant toute ouverture de la base (erreurs ignorées).
            _ = try? Backup.dailyIfNeeded(storeURL: DataLocation.storeURL(in: folder))
            container = try DataLocation.openContainer(folder: folder)
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Choisir"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        AppSettings.dataFolder = url
        folder = url
        open()
    }
}
