import Foundation

/// Copies de la base dans `<dossier>/Sauvegardes/aaaa-mm-jj_hhmmss-motif/`.
enum Backup {
    static let folderName = "Sauvegardes"

    @discardableResult
    static func run(storeURL: URL, reason: String, now: Date = Date(), keep: Int = 30) throws -> URL {
        let fm = FileManager.default
        let root = storeURL.deletingLastPathComponent().appendingPathComponent(folderName, isDirectory: true)
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd_HHmmss"
        let target = root.appendingPathComponent("\(f.string(from: now))-\(reason)", isDirectory: true)
        try fm.createDirectory(at: target, withIntermediateDirectories: true)
        for ext in ["", "-wal", "-shm"] {
            let src = URL(fileURLWithPath: storeURL.path + ext)
            guard fm.fileExists(atPath: src.path) else { continue }
            let dst = target.appendingPathComponent(src.lastPathComponent)
            try? fm.removeItem(at: dst)
            try fm.copyItem(at: src, to: dst)
        }
        try prune(root: root, keep: keep)
        return target
    }

    /// Une sauvegarde « jour » si aucune n'a été faite aujourd'hui. Renvoie nil sinon (ou si la base n'existe pas).
    @discardableResult
    static func dailyIfNeeded(storeURL: URL, now: Date = Date(), keep: Int = 30) throws -> URL? {
        let fm = FileManager.default
        guard fm.fileExists(atPath: storeURL.path) else { return nil }
        let root = storeURL.deletingLastPathComponent().appendingPathComponent(folderName, isDirectory: true)
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        let today = f.string(from: now)
        let existing = (try? fm.contentsOfDirectory(atPath: root.path)) ?? []
        if existing.contains(where: { $0.hasPrefix(today) && $0.hasSuffix("-jour") }) { return nil }
        return try run(storeURL: storeURL, reason: "jour", now: now, keep: keep)
    }

    private static func prune(root: URL, keep: Int) throws {
        let fm = FileManager.default
        let names = try fm.contentsOfDirectory(atPath: root.path).filter { !$0.hasPrefix(".") }.sorted()
        for name in names.dropLast(keep) { try fm.removeItem(at: root.appendingPathComponent(name)) }
    }
}
