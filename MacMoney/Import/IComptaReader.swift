import Foundation
import SQLite3

/// Lecture brute d'un fichier iCompta (SQLite), toujours depuis une copie temporaire (ouverte en lecture-écriture pour tolérer un -wal sans -shm ;
/// l'original n'est jamais ouvert).
enum IComptaReader {
    struct GroupRow { var id: String; var name: String; var index: Int }
    struct AccountRow {
        var id: String; var name: String; var type: String?; var hidden: Bool; var parentID: String; var index: Int
        var comment: String?; var number: String?; var includedInTotal: Bool; var warningBalance: String?
        /// Ligne de classe ICPerson (titulaire) qui porte des opérations : importée comme compte.
        var isPerson = false
    }
    struct CategoryRow {
        var id: String; var parentID: String; var index: Int; var name: String; var expense: Bool; var income: Bool
        /// Couleur iCompta « r g b a » (0 à 1), si la colonne existe.
        var color: String? = nil
    }
    struct TransactionRow {
        var id: String; var accountID: String; var date: String; var valueDate: String?; var index: Int
        var name: String; var comment: String?; var amount: String?; var useSumOfSplits: Bool
        var type: String?; var number: String?; var status: String
    }
    struct SplitRow {
        var id: String; var transactionID: String; var index: Int; var amount: String?
        var comment: String?; var categoryID: String?; var linkedSplitID: String?
    }
    struct ScheduleRow {
        var id: String; var accountID: String; var date: String; var name: String; var comment: String?
        var type: String?; var number: String?; var frequency: Int; var frequencyUnit: Int
        var numberOfOccurrences: Int?; var nextOccurrence: Int
    }
    struct Snapshot {
        var groups: [GroupRow]; var accounts: [AccountRow]; var categories: [CategoryRow]
        var transactions: [TransactionRow]; var splits: [SplitRow]
        /// Échéances (tables absentes : listes vides).
        var schedules: [ScheduleRow] = []
        var scheduleSplits: [SplitRow] = []
    }

    enum ReadError: Error, LocalizedError {
        case cannotOpen(String), notICompta, query(String)
        var errorDescription: String? {
            switch self {
            case .cannotOpen(let m): "Impossible d'ouvrir le fichier : \(m)"
            case .notICompta: "Ce fichier n'est pas un fichier iCompta."
            case .query(let m): "Lecture impossible : \(m)"
            }
        }
    }

    /// Copie le fichier dans un dossier temporaire, le lit, puis supprime la copie.
    static func read(_ source: URL) throws -> Snapshot {
        let fm = FileManager.default
        let tmpDir = fm.temporaryDirectory.appendingPathComponent("icompta-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tmpDir) }
        let copy = tmpDir.appendingPathComponent("copie.cdb")
        try fm.copyItem(at: source, to: copy)
        for ext in ["-wal", "-shm"] where fm.fileExists(atPath: source.path + ext) {
            try fm.copyItem(atPath: source.path + ext, toPath: copy.path + ext)
        }

        var db: OpaquePointer?
        guard sqlite3_open_v2(copy.path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else {
            let msg = db.map { String(cString: sqlite3_errmsg($0)) } ?? "?"
            sqlite3_close(db)
            throw ReadError.cannotOpen(msg)
        }
        defer { sqlite3_close(db) }
        let tables = try rows(db, "SELECT name FROM sqlite_master WHERE type='table'") { text($0, 0) ?? "" }
        guard Set(tables).isSuperset(of: ["ICAccount", "ICCategory", "ICTransaction", "ICTransactionSplit"]) else {
            throw ReadError.notICompta
        }

        let groups = try rows(db, #"SELECT ID, name, "index" FROM ICAccount WHERE class='ICAccountsGroup' ORDER BY "index""#) {
            GroupRow(id: text($0, 0) ?? "", name: text($0, 1) ?? "", index: int($0, 2))
        }
        // Comptes, puis titulaires (ICPerson) qui portent des opérations : sinon celles-ci seraient perdues.
        let accounts = try rows(db, #"""
            SELECT ID, name, type, hidden, parent, "index", comment, number, includedInTotal, warningBalance, class='ICPerson'
            FROM ICAccount a
            WHERE class='ICAccount'
               OR (class='ICPerson' AND EXISTS (SELECT 1 FROM ICTransaction t WHERE t.account = a.ID))
            ORDER BY class='ICPerson', "index"
            """#) {
            AccountRow(id: text($0, 0) ?? "", name: text($0, 1) ?? "", type: text($0, 2), hidden: int($0, 3) != 0,
                       parentID: text($0, 4) ?? "", index: int($0, 5), comment: text($0, 6), number: text($0, 7),
                       includedInTotal: sqlite3_column_type($0, 8) == SQLITE_NULL ? true : int($0, 8) != 0,
                       warningBalance: text($0, 9), isPerson: int($0, 10) != 0)
        }
        let categoriesWithoutColor = try rows(db, #"SELECT ID, parent, "index", name, expense, income FROM ICCategory ORDER BY "index""#) {
            CategoryRow(id: text($0, 0) ?? "", parentID: text($0, 1) ?? "", index: int($0, 2), name: text($0, 3) ?? "",
                        expense: int($0, 4) != 0, income: int($0, 5) != 0)
        }
        // Couleurs lues à part : un fichier sans cette colonne reste lisible.
        let colors = Dictionary((try? rows(db, "SELECT ID, color FROM ICCategory") { (text($0, 0) ?? "", text($0, 1)) }) ?? [],
                                uniquingKeysWith: { a, _ in a })
        let categories = categoriesWithoutColor.map { row -> CategoryRow in var r = row; r.color = colors[r.id] ?? nil; return r }
        let transactions = try rows(db, #"SELECT ID, account, date, valueDate, "index", name, comment, amount, useSumOfSplits, type, number, status FROM ICTransaction"#) {
            TransactionRow(id: text($0, 0) ?? "", accountID: text($0, 1) ?? "", date: text($0, 2) ?? "", valueDate: text($0, 3),
                           index: int($0, 4), name: text($0, 5) ?? "", comment: text($0, 6), amount: text($0, 7),
                           useSumOfSplits: int($0, 8) != 0, type: text($0, 9), number: text($0, 10), status: text($0, 11) ?? "")
        }
        let splits = try rows(db, #"SELECT ID, "transaction", "index", amount, comment, category, linkedSplit FROM ICTransactionSplit"#) {
            SplitRow(id: text($0, 0) ?? "", transactionID: text($0, 1) ?? "", index: int($0, 2), amount: text($0, 3),
                     comment: text($0, 4), categoryID: text($0, 5), linkedSplitID: text($0, 6))
        }
        var schedules: [ScheduleRow] = []
        var scheduleSplits: [SplitRow] = []
        if Set(tables).isSuperset(of: ["ICScheduledTransaction", "ICScheduledTransactionSplit"]) {
            schedules = try rows(db, #"""
                SELECT ID, account, date, name, comment, type, number, frequency, frequencyUnit, numberOfOccurrences, nextOccurrence
                FROM ICScheduledTransaction ORDER BY "index"
                """#) {
                ScheduleRow(id: text($0, 0) ?? "", accountID: text($0, 1) ?? "", date: text($0, 2) ?? "", name: text($0, 3) ?? "",
                            comment: text($0, 4), type: text($0, 5), number: text($0, 6), frequency: int($0, 7),
                            frequencyUnit: int($0, 8),
                            numberOfOccurrences: sqlite3_column_type($0, 9) == SQLITE_NULL ? nil : int($0, 9),
                            nextOccurrence: int($0, 10))
            }.filter { !$0.id.isEmpty }
            scheduleSplits = try rows(db, #"SELECT ID, "transaction", "index", amount, comment, category, linkedSplit FROM ICScheduledTransactionSplit"#) {
                SplitRow(id: text($0, 0) ?? "", transactionID: text($0, 1) ?? "", index: int($0, 2), amount: text($0, 3),
                         comment: text($0, 4), categoryID: text($0, 5), linkedSplitID: text($0, 6))
            }.filter { !$0.id.isEmpty }
        }
        // Lignes sans identifiant : ignorées (jamais de crash sur un fichier inattendu).
        return Snapshot(groups: groups.filter { !$0.id.isEmpty }, accounts: accounts.filter { !$0.id.isEmpty },
                        categories: categories.filter { !$0.id.isEmpty },
                        transactions: transactions.filter { !$0.id.isEmpty }, splits: splits.filter { !$0.id.isEmpty },
                        schedules: schedules, scheduleSplits: scheduleSplits)
    }

    // MARK: - SQLite

    private static func rows<T>(_ db: OpaquePointer?, _ sql: String, _ map: (OpaquePointer) -> T) throws -> [T] {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else {
            throw ReadError.query(db.map { String(cString: sqlite3_errmsg($0)) } ?? "?")
        }
        defer { sqlite3_finalize(stmt) }
        var out: [T] = []
        while true {
            let rc = sqlite3_step(stmt)
            if rc == SQLITE_ROW { out.append(map(stmt)) } else if rc == SQLITE_DONE { break }
            else { throw ReadError.query(String(cString: sqlite3_errmsg(db))) }
        }
        return out
    }

    private static func text(_ stmt: OpaquePointer, _ i: Int32) -> String? {
        guard sqlite3_column_type(stmt, i) != SQLITE_NULL, let c = sqlite3_column_text(stmt, i) else { return nil }
        let s = String(cString: c)
        return s.isEmpty ? nil : s
    }

    private static func int(_ stmt: OpaquePointer, _ i: Int32) -> Int { Int(sqlite3_column_int64(stmt, i)) }
}
