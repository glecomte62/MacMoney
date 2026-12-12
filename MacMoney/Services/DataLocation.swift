import Foundation
import SwiftData

enum DataLocation {
    static let storeFileName = "Comptes95.store"

    static func storeURL(in folder: URL) -> URL { folder.appendingPathComponent(storeFileName) }

    /// Crée le dossier si besoin, puis ouvre (ou crée) la base.
    static func openContainer(folder: URL) throws -> ModelContainer {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let config = ModelConfiguration(schema: Schema(SchemaModels.all), url: storeURL(in: folder))
        return try ModelContainer(for: Schema(SchemaModels.all), configurations: config)
    }
}
