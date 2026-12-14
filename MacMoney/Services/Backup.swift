import Foundation
import SQLite3

/// Copies de la base dans `<dossier>/Sauvegardes/aaaa-mm-jj_hhmmss-motif/`.
enum Backup {
    static let folderName = "Sauvegardes"

    enum BackupError: Error, LocalizedError {
        case sqlite(String)
        case notMacMoney
        var errorDescription: String? {
            switch self {
            case .sqlite(let m): "Sauvegarde impossible : \(m)"
            case .notMacMoney: "Ce fichier n'est pas une base Mac Money."
            }
        }
    }

    /// Une sauvegarde du dossier `Sauvegardes/`.
    struct Entry: Identifiable, Equatable {
        var folder: URL
        var date: Date
        /// Motif tel qu'écrit dans le nom (« jour », « manuelle », « avant-import-icompta »…).
        var reason: String
        var size: Int64
        var id: String { folder.lastPathComponent }

        /// Motif en clair pour l'écran Sauvegardes.
        var label: String {
            switch reason {
            case "jour": "Sauvegarde du jour"
            case "manuelle": "Sauvegarde manuelle"
            default:
                reason.hasPrefix("avant-") ? "Avant " + reason.dropFirst(6).replacingOccurrences(of: "-", with: " ")
                    : reason.replacingOccurrences(of: "-", with: " ")
            }
        }
    }

    static func folderURL(storeURL: URL) -> URL {
        storeURL.deletingLastPathComponent().appendingPathComponent(folderName, isDirectory: true)
    }

    /// Sauvegardes terminées de la base `storeURL`, de la plus récente à la plus ancienne.
    static func list(storeURL: URL) -> [Entry] {
        let fm = FileManager.default
        let root = storeURL.deletingLastPathComponent().appendingPathComponent(folderName, isDirectory: true)
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd_HHmmss"
        return ((try? fm.contentsOfDirectory(atPath: root.path)) ?? []).compactMap { name -> Entry? in
            guard !name.hasSuffix(".tmp"), namePattern.firstMatch(in: name, range: NSRange(name.startIndex..., in: name)) != nil,
                  let date = f.date(from: String(name.prefix(17))) else { return nil }
            let file = root.appendingPathComponent(name).appendingPathComponent(storeURL.lastPathComponent)
            guard let attrs = try? fm.attributesOfItem(atPath: file.path) else { return nil }
            return Entry(folder: root.appendingPathComponent(name), date: date, reason: String(name.dropFirst(18)),
                         size: (attrs[.size] as? NSNumber)?.int64Value ?? 0)
        }
        .sorted { $0.id > $1.id }
    }

    /// Copie cohérente de la base dans un fichier choisi (clé USB, autre disque…).
    static func export(storeURL: URL, to destination: URL) throws {
        let fm = FileManager.default
        let temp = destination.deletingLastPathComponent().appendingPathComponent(".\(destination.lastPathComponent).tmp")
        try? fm.removeItem(at: temp)
        do {
            try copyDatabase(from: storeURL, to: temp)
            try? fm.removeItem(at: destination)
            try fm.moveItem(at: temp, to: destination)
        } catch {
            try? fm.removeItem(at: temp)
            throw error
        }
    }

    /// Vrai si le fichier est une base SQLite qui contient les comptes de Mac Money. Ouverte en écriture (sans création) :
    /// une copie en mode WAL ne s'ouvre pas en lecture seule sans ses fichiers annexes. À n'appeler que sur une copie.
    static func isMacMoneyStore(_ url: URL) -> Bool {
        var db: OpaquePointer?
        defer { sqlite3_close(db) }
        guard sqlite3_open_v2(url.path, &db, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK else { return false }
        var stmt: OpaquePointer?
        defer { sqlite3_finalize(stmt) }
        let sql = "SELECT count(*) FROM sqlite_master WHERE type = 'table' AND name IN ('ZACCOUNT', 'ZTRANSACTION')"
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, sqlite3_step(stmt) == SQLITE_ROW else { return false }
        return sqlite3_column_int(stmt, 0) == 2
    }

    // MARK: - Restauration

    /// Dossier où attend la base à restaurer : elle remplace la base au prochain lancement, avant son ouverture
    /// (on ne remplace jamais une base ouverte).
    static func pendingFolder(storeURL: URL) -> URL {
        storeURL.deletingLastPathComponent().appendingPathComponent("Restauration en attente", isDirectory: true)
    }

    static func hasPendingRestore(storeURL: URL) -> Bool {
        FileManager.default.fileExists(atPath: pendingFolder(storeURL: storeURL).appendingPathComponent(storeURL.lastPathComponent).path)
    }

    /// Prépare la restauration de `source` (fichier .store) : copie vérifiée dans le dossier d'attente.
    /// Le fichier choisi n'est jamais ouvert : il est copié tel quel (avec son journal `-wal` s'il en a un) dans le
    /// dossier d'attente, puis la copie est consolidée (journal intégré) et vérifiée. Une sauvegarde est une base en
    /// mode WAL sans ses fichiers annexes : SQLite refuse de l'ouvrir en lecture seule, d'où la copie préalable.
    static func scheduleRestore(from source: URL, storeURL: URL) throws {
        let fm = FileManager.default
        let folder = pendingFolder(storeURL: storeURL)
        try? fm.removeItem(at: folder)
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        let temp = folder.appendingPathComponent("copie.tmp")
        do {
            try fm.copyItem(at: source, to: temp)
            let wal = URL(fileURLWithPath: source.path + "-wal")
            if fm.fileExists(atPath: wal.path) { try fm.copyItem(at: wal, to: URL(fileURLWithPath: temp.path + "-wal")) }
            try consolidate(temp)
            guard isMacMoneyStore(temp) else { throw BackupError.notMacMoney }
            for suffix in ["-wal", "-shm"] { try? fm.removeItem(at: URL(fileURLWithPath: temp.path + suffix)) }
            try fm.moveItem(at: temp, to: folder.appendingPathComponent(storeURL.lastPathComponent))
        } catch {
            try? fm.removeItem(at: folder)
            throw error
        }
    }

    /// Intègre le journal WAL éventuel dans le fichier principal (copie privée, ouverte en écriture).
    private static func consolidate(_ url: URL) throws {
        var db: OpaquePointer?
        defer { sqlite3_close(db) }
        guard sqlite3_open_v2(url.path, &db, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK else { throw BackupError.notMacMoney }
        guard sqlite3_exec(db, "PRAGMA wal_checkpoint(TRUNCATE);", nil, nil, nil) == SQLITE_OK else { throw BackupError.notMacMoney }
    }

    static func cancelPendingRestore(storeURL: URL) {
        try? FileManager.default.removeItem(at: pendingFolder(storeURL: storeURL))
    }

    /// À appeler avant d'ouvrir la base : si une restauration attend, sauvegarde la base actuelle
    /// (« avant-restauration ») puis la remplace. Renvoie la sauvegarde faite, nil si rien n'attendait.
    @discardableResult
    static func applyPendingRestore(storeURL: URL, now: Date = Date()) throws -> URL? {
        let fm = FileManager.default
        let folder = pendingFolder(storeURL: storeURL)
        let staged = folder.appendingPathComponent(storeURL.lastPathComponent)
        guard fm.fileExists(atPath: staged.path) else { return nil }
        var saved: URL?
        if fm.fileExists(atPath: storeURL.path) {
            saved = try run(storeURL: storeURL, reason: "avant-restauration", now: now)
        }
        for suffix in ["", "-wal", "-shm"] {
            let url = URL(fileURLWithPath: storeURL.path + suffix)
            if fm.fileExists(atPath: url.path) { try fm.removeItem(at: url) }
        }
        try fm.moveItem(at: staged, to: storeURL)
        try? fm.removeItem(at: folder)
        return saved
    }

    /// Supprime une sauvegarde (seulement un dossier du sous-dossier `Sauvegardes/`).
    static func delete(_ entry: Entry, storeURL: URL) throws {
        let root = storeURL.deletingLastPathComponent().appendingPathComponent(folderName, isDirectory: true)
        guard entry.folder.deletingLastPathComponent().standardizedFileURL == root.standardizedFileURL else { return }
        try FileManager.default.removeItem(at: entry.folder)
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
        // Les sauvegardes manuelles ne sont jamais purgées (supprimables depuis l'écran Sauvegardes).
        let daily = names.filter { $0.hasSuffix("-jour") }
        let others = names.filter { !$0.hasSuffix("-jour") && !$0.hasSuffix("-manuelle") }
        for name in daily.dropLast(max(keep, 1)) + others.dropLast(max(keepOthers, 1)) {
            try? fm.removeItem(at: root.appendingPathComponent(name))
        }
    }
}
