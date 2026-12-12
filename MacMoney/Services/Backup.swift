import Foundation
import SQLite3

/// Copies de la base dans `<dossier>/Sauvegardes/aaaa-mm-jj_hhmmss-motif/`.
enum Backup {
    static let folderName = "Sauvegardes"

    enum BackupError: Error, LocalizedError {
        case sqlite(String)
        var errorDescription: String? {
            switch self { case .sqlite(let m): "Sauvegarde impossible : \(m)" }
        }
    }

    /// `dataFolder` : dossier dont le sous-dossier `Sauvegardes/` reçoit la copie (par défaut, celui de la base).
    /// La purge n'agit que dans ce sous-dossier, et seulement sur les sauvegardes du même fichier de base.
    @discardableResult
    static func run(storeURL: URL, reason: String, into dataFolder: URL? = nil, now: Date = Date(), keep: Int = 30) throws -> URL {
        let fm = FileManager.default
        let root = (dataFolder ?? storeURL.deletingLastPathComponent()).appendingPathComponent(folderName, isDirectory: true)
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd_HHmmss"
        let name = "\(f.string(from: now))-\(reason)"
        let target = root.appendingPathComponent(name, isDirectory: true)
        let temp = root.appendingPathComponent("\(name).tmp", isDirectory: true)
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        try? fm.removeItem(at: temp)
        try fm.createDirectory(at: temp, withIntermediateDirectories: true)
        do {
            try copyDatabase(from: storeURL, to: temp.appendingPathComponent(storeURL.lastPathComponent))
            try? fm.removeItem(at: target)
            try fm.moveItem(at: temp, to: target)
        } catch {
            try? fm.removeItem(at: temp)
            throw error
        }
        try? prune(root: root, storeFileName: storeURL.lastPathComponent, keep: keep)
        return target
    }

    /// Copie cohérente via l'API de sauvegarde en ligne de SQLite (tient compte du journal WAL).
    static func copyDatabase(from source: URL, to destination: URL) throws {
        var src: OpaquePointer?
        var dst: OpaquePointer?
        defer { sqlite3_close(src); sqlite3_close(dst) }
        guard sqlite3_open_v2(source.path, &src, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else {
            throw BackupError.sqlite("ouverture (\(src.map { String(cString: sqlite3_errmsg($0)) } ?? "?"))")
        }
        sqlite3_busy_timeout(src, 2000)
        guard sqlite3_open_v2(destination.path, &dst, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE, nil) == SQLITE_OK else {
            throw BackupError.sqlite("création (\(dst.map { String(cString: sqlite3_errmsg($0)) } ?? "?"))")
        }
        guard let handle = sqlite3_backup_init(dst, "main", src, "main") else {
            throw BackupError.sqlite("init (\(String(cString: sqlite3_errmsg(dst))))")
        }
        let rc = sqlite3_backup_step(handle, -1)
        let finish = sqlite3_backup_finish(handle)
        guard rc == SQLITE_DONE, finish == SQLITE_OK else {
            throw BackupError.sqlite("copie, code \(rc)/\(finish) (\(String(cString: sqlite3_errmsg(dst))))")
        }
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

    private static let namePattern = try! NSRegularExpression(pattern: #"^\d{4}-\d{2}-\d{2}_\d{6}-.+$"#)

    /// Garde `keep` sauvegardes « jour » et, séparément, les 10 dernières des autres motifs.
    /// Ignore tout ce qui n'a pas la forme d'une sauvegarde terminée, ainsi que les sauvegardes d'un autre fichier
    /// de base (celles de Comptes 95, ou la copie d'avant reprise, ne sont jamais purgées par Mac Money).
    private static func prune(root: URL, storeFileName: String, keep: Int, keepOthers: Int = 10) throws {
        let fm = FileManager.default
        // Dossiers .tmp abandonnés (copie interrompue) de plus d'un jour.
        for name in (try? fm.contentsOfDirectory(atPath: root.path)) ?? [] where name.hasSuffix(".tmp") {
            let url = root.appendingPathComponent(name)
            if let d = (try? fm.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date,
               Date().timeIntervalSince(d) > 86_400 { try? fm.removeItem(at: url) }
        }
        let names = try fm.contentsOfDirectory(atPath: root.path).filter {
            !$0.hasSuffix(".tmp")
                && namePattern.firstMatch(in: $0, range: NSRange($0.startIndex..., in: $0)) != nil
                && fm.fileExists(atPath: root.appendingPathComponent($0).appendingPathComponent(storeFileName).path)
        }.sorted()
        let daily = names.filter { $0.hasSuffix("-jour") }
        let others = names.filter { !$0.hasSuffix("-jour") }
        for name in daily.dropLast(max(keep, 1)) + others.dropLast(max(keepOthers, 1)) {
            try? fm.removeItem(at: root.appendingPathComponent(name))
        }
    }
}
