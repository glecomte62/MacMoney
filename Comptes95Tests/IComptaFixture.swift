import Foundation
import SQLite3

/// Fabrique un petit fichier iCompta fictif (mêmes tables et colonnes utiles que le vrai).
enum IComptaFixture {
    /// `extraSQL` : instructions ajoutées après les données de base (variantes et cas limites).
    static func make(extraSQL: String = "") throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("fictif-\(UUID().uuidString).cdb")
        var db: OpaquePointer?
        guard sqlite3_open(url.path, &db) == SQLITE_OK else { throw NSError(domain: "fixture", code: 1) }
        defer { sqlite3_close(db) }
        let sql = """
        CREATE TABLE ICAccount ("sqlID" INTEGER PRIMARY KEY, "ID" TEXT UNIQUE NOT NULL, "class" TEXT NOT NULL,
          "name" TEXT NOT NULL, "hidden" INTEGER NOT NULL, "parent" TEXT NOT NULL, "index" INTEGER NOT NULL,
          "comment" TEXT, "currency" TEXT NOT NULL, "warningBalance" TEXT NOT NULL, "number" TEXT,
          "includedInTotal" INTEGER, "type" TEXT);
        CREATE TABLE ICCategory ("sqlID" INTEGER PRIMARY KEY, "ID" TEXT UNIQUE NOT NULL, "parent" TEXT NOT NULL,
          "index" INTEGER NOT NULL, "name" TEXT NOT NULL, "color" TEXT NOT NULL, "expense" INTEGER NOT NULL, "income" INTEGER NOT NULL);
        CREATE TABLE ICTransaction ("sqlID" INTEGER PRIMARY KEY, "ID" TEXT UNIQUE NOT NULL, "account" TEXT NOT NULL,
          "date" TEXT NOT NULL, "valueDate" TEXT, "index" INTEGER NOT NULL, "name" TEXT NOT NULL, "comment" TEXT,
          "useSumOfSplits" INTEGER NOT NULL, "amount" TEXT, "payee" TEXT, "type" TEXT, "number" TEXT, "status" TEXT NOT NULL);
        CREATE TABLE ICTransactionSplit ("sqlID" INTEGER PRIMARY KEY, "ID" TEXT UNIQUE NOT NULL, "transaction" TEXT NOT NULL,
          "index" INTEGER NOT NULL, "amount" TEXT, "comment" TEXT, "category" TEXT, "linkedSplit" TEXT,
          "ignoredInBudgets" INTEGER NOT NULL DEFAULT 0, "ignoredInReports" INTEGER NOT NULL DEFAULT 0,
          "ignoredInAverageBalance" INTEGER NOT NULL DEFAULT 0, "refund" INTEGER NOT NULL DEFAULT 0, "usesAccountOwners" INTEGER NOT NULL DEFAULT 0);

        INSERT INTO ICAccount VALUES (1,'G1','ICAccountsGroup','Banque fictive',0,'LIB',0,NULL,'EUR','0',NULL,1,NULL);
        INSERT INTO ICAccount VALUES (2,'P1','ICPerson','Titulaire',0,'LIB',0,NULL,'EUR','0',NULL,1,NULL);
        INSERT INTO ICAccount VALUES (3,'A1','ICAccount','Courant fictif',0,'G1',0,'note','EUR','100',
          'BE00 0000 0000 0000',1,'ICAccountType.CheckingAccount');
        INSERT INTO ICAccount VALUES (4,'A2','ICAccount','Épargne fictive',0,'G1',1,NULL,'EUR','0',NULL,1,'ICAccountType.SavingsAccount');
        INSERT INTO ICAccount VALUES (5,'A3','ICAccount','Ancien compte',1,'G1',2,NULL,'EUR','0',NULL,0,'ICAccountType.LoanAccount');

        INSERT INTO ICCategory VALUES (1,'C1','ROOT',0,'Maison','0 0 0 1',1,0);
        INSERT INTO ICCategory VALUES (2,'C2','C1',0,'Énergie','0 0 0 1',1,0);
        INSERT INTO ICCategory VALUES (3,'C3','ROOT',1,'Revenus','0 0 0 1',0,1);
        INSERT INTO ICCategory VALUES (4,'C4','ROOT',2,'Alimentation','0 0 0 1',1,0);

        -- dépense simple pointée
        INSERT INTO ICTransaction VALUES (1,'T1','A1','2026-12-02',NULL,1,'Supermarché',NULL,1,NULL,NULL,'Bancontact',NULL,'ICTransactionStatus.ClearedStatus');
        INSERT INTO ICTransactionSplit (sqlID,ID,"transaction","index",amount,category) VALUES (1,'S1','T1',0,'-84.2','C4');
        -- salaire rapproché
        INSERT INTO ICTransaction VALUES (2,'T2','A1','2026-12-01',NULL,0,'Employeur',NULL,1,NULL,NULL,'Virement',NULL,'ICTransactionStatus.LockedStatus');
        INSERT INTO ICTransactionSplit (sqlID,ID,"transaction","index",amount,category) VALUES (2,'S2','T2',0,'2450','C3');
        -- opération ventilée non pointée
        INSERT INTO ICTransaction VALUES (3,'T3','A1','2026-12-05','2026-12-06',0,'Grand magasin','memo',1,NULL,NULL,NULL,'123','ICTransactionStatus.CreatedStatus');
        INSERT INTO ICTransactionSplit (sqlID,ID,"transaction","index",amount,category,comment) VALUES (3,'S3a','T3',0,'-60','C4','courses');
        INSERT INTO ICTransactionSplit (sqlID,ID,"transaction","index",amount,category) VALUES (4,'S3b','T3',1,'-36','C2');
        -- virement courant → épargne
        INSERT INTO ICTransaction VALUES (4,'T4','A1','2026-12-03',NULL,0,'Virement épargne',NULL,1,NULL,NULL,'Virement',NULL,'ICTransactionStatus.ClearedStatus');
        INSERT INTO ICTransactionSplit (sqlID,ID,"transaction","index",amount,linkedSplit) VALUES (5,'S4a','T4',0,'-500','S4b');
        INSERT INTO ICTransaction VALUES (5,'T5','A2','2026-12-03',NULL,0,'Virement épargne',NULL,1,NULL,NULL,'Virement',NULL,'ICTransactionStatus.ClearedStatus');
        INSERT INTO ICTransactionSplit (sqlID,ID,"transaction","index",amount,linkedSplit) VALUES (6,'S4b','T5',0,'500','S4a');
        -- prévue (future)
        INSERT INTO ICTransaction VALUES (6,'T6','A1','2027-01-10',NULL,0,'Assurance',NULL,1,NULL,NULL,'Domiciliation',NULL,'ICTransactionStatus.PlannedStatus');
        INSERT INTO ICTransactionSplit (sqlID,ID,"transaction","index",amount,category) VALUES (7,'S6','T6',0,'-120.5','C1');
        -- annulée : ignorée
        INSERT INTO ICTransaction VALUES (7,'T7','A1','2026-12-04',NULL,0,'Annulée',NULL,1,NULL,NULL,NULL,NULL,'ICTransactionStatus.CanceledStatus');
        INSERT INTO ICTransactionSplit (sqlID,ID,"transaction","index",amount) VALUES (8,'S7','T7',0,'-999');
        -- montant porté par l'opération, sans ventilation
        INSERT INTO ICTransaction VALUES (8,'T8','A2','2026-11-30',NULL,0,'Intérêts',NULL,0,'12.34',NULL,NULL,NULL,'ICTransactionStatus.ImportedStatus');
        """ + "\n" + extraSQL
        var err: UnsafeMutablePointer<CChar>?
        guard sqlite3_exec(db, sql, nil, nil, &err) == SQLITE_OK else {
            let msg = err.map { String(cString: $0) } ?? "?"
            sqlite3_free(err)
            throw NSError(domain: "fixture", code: 2, userInfo: [NSLocalizedDescriptionKey: msg])
        }
        return url
    }
}
