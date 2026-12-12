import Foundation

enum AppSettings {
    private static let folderKey = "dataFolderPath"

    static var defaultFolder: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs/Documents/COMPTES/Comptes95", isDirectory: true)
    }

    static var dataFolder: URL {
        get { UserDefaults.standard.string(forKey: folderKey).map { URL(fileURLWithPath: $0, isDirectory: true) } ?? defaultFolder }
        set { UserDefaults.standard.set(newValue.path, forKey: folderKey) }
    }
}
