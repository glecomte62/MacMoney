import SwiftData
import XCTest
@testable import MacMoney

@MainActor
final class IComptaImporterTests: XCTestCase {
    var container: ModelContainer!
    var ctx: ModelContext!
    var file: URL!

    override func setUp() async throws {
        container = try ModelContainer(for: Schema(SchemaModels.all),
                                       configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        ctx = ModelContext(container)
        file = try IComptaFixture.make()
    }

    override func tearDown() async throws { try? FileManager.default.removeItem(at: file) }

    /// Remplace le fichier par une variante de la fixture.
    func useFile(extraSQL: String) throws {
        try? FileManager.default.removeItem(at: file)
        file = try IComptaFixture.make(extraSQL: extraSQL)
    }

    /// Importe en attendant un refus pour incohérence ; renvoie le rapport.
    func inconsistentReport() throws -> IComptaImporter.Report {
        do {
            _ = try importNow()
        } catch IComptaImporter.ImportError.inconsistent(let r) {
            XCTAssertEqual(try ctx.fetchCount(FetchDescriptor<Account>()), 0)
            XCTAssertEqual(try ctx.fetchCount(FetchDescriptor<Transaction>()), 0)
            return r
        }
        XCTFail("un refus était attendu")
        throw CancellationError()
    }

    func importNow(replace: Bool = false) throws -> IComptaImporter.Report {
        try IComptaImporter.run(source: file, context: ctx, replaceExisting: replace, today: Day.make(2026, 12, 6))
    }

    func testImportsEverything() throws {
        let report = try importNow()
        XCTAssertTrue(report.isConsistent)
        XCTAssertEqual(report.skippedCanceled, 1)
        let accounts = try ctx.fetch(FetchDescriptor<Account>(sortBy: [SortDescriptor(\.order)]))
        XCTAssertEqual(accounts.map(\.name), ["Courant fictif", "Épargne fictive", "Ancien compte"])
        XCTAssertEqual(accounts.map(\.kind), [.checking, .savings, .loan])
        XCTAssertEqual(accounts[0].group?.name, "Banque fictive")
        XCTAssertEqual(accounts[0].warningBalanceCents, 10000)
        XCTAssertEqual(accounts[0].number, "BE00 0000 0000 0000")
        XCTAssertTrue(accounts[2].hidden)
        XCTAssertEqual(try ctx.fetchCount(FetchDescriptor<Transaction>()), 7)
        let energy = try XCTUnwrap(try ctx.fetch(FetchDescriptor<MacMoney.Category>()).first { $0.name == "Énergie" })
        XCTAssertEqual(energy.path, "Maison › Énergie")
        XCTAssertEqual(try ctx.fetch(FetchDescriptor<MacMoney.Category>()).first { $0.name == "Revenus" }?.kind, .income)
    }

    func testAmountsStatusesAndSplits() throws {
        _ = try importNow()
        let all = try ctx.fetch(FetchDescriptor<Transaction>())
        func t(_ id: String) -> Transaction { all.first { $0.sourceID == id }! }
        XCTAssertEqual(t("T1").amountCents, -8420)
        XCTAssertEqual(t("T1").status, .cleared)
        XCTAssertEqual(t("T1").method, "Bancontact")
        XCTAssertEqual(t("T2").status, .reconciled)
        XCTAssertEqual(t("T3").amountCents, -9600)
        XCTAssertEqual(t("T3").orderedSplits.map(\.memo), ["courses", ""])
        XCTAssertEqual(t("T3").valueDate, Day.make(2026, 12, 6))
        XCTAssertEqual(t("T3").memo, "memo")
        XCTAssertTrue(t("T6").isPlanned)
        XCTAssertEqual(t("T8").amountCents, 1234)
        XCTAssertEqual(t("T8").splits.count, 1)
    }

    func testTransfersAreLinked() throws {
        _ = try importNow()
        let all = try ctx.fetch(FetchDescriptor<Transaction>())
        let a = all.first { $0.sourceID == "T4" }!, b = all.first { $0.sourceID == "T5" }!
        XCTAssertNotNil(a.transferGroupID)
        XCTAssertEqual(a.transferGroupID, b.transferGroupID)
        XCTAssertEqual(try TransactionStore.peer(of: a, context: ctx)?.sourceID, "T5")
        XCTAssertEqual(a.splits.first?.transferAccount?.sourceID, "A2")
        XCTAssertEqual(b.splits.first?.transferAccount?.sourceID, "A1")
        XCTAssertEqual(RegisterModel.categoryLabel(a, peers: [:]), "[Épargne fictive]")
        let t1 = try XCTUnwrap(all.first { $0.sourceID == "T1" })
        XCTAssertNil(t1.splits.first?.transferAccount)
        XCTAssertEqual(RegisterModel.categoryLabel(t1, peers: [:]), "Alimentation")
    }

    func testReportBalances() throws {
        let report = try importNow()
        let courant = try XCTUnwrap(report.lines.first { $0.accountName == "Courant fictif" })
        // 2450 - 84,20 - 96 - 500 = 1769,80 au 06/12 ; la prévue de janvier (-120,50) est exclue du solde du jour
        XCTAssertEqual(courant.balanceTodayCents, 176980)
        XCTAssertEqual(courant.sourceCount, 5)
        XCTAssertEqual(courant.importedCount, 5)
        XCTAssertEqual(courant.sourceSumCents, courant.importedSumCents)
    }

    func testPayees() throws {
        _ = try importNow()
        let payees = try ctx.fetch(FetchDescriptor<Payee>())
        XCTAssertEqual(payees.first { $0.name == "Supermarché" }?.lastCategory?.name, "Alimentation")
        XCTAssertEqual(payees.first { $0.name == "Virement épargne" }?.useCount, 2)
    }

    func testRefusesNonEmptyBaseUnlessReplace() throws {
        _ = try importNow()
        XCTAssertThrowsError(try importNow()) { XCTAssertEqual($0 as? IComptaImporter.ImportError, .notEmpty) }
        let report = try importNow(replace: true)
        XCTAssertTrue(report.isConsistent)
        XCTAssertEqual(try ctx.fetchCount(FetchDescriptor<Account>()), 3)
        XCTAssertEqual(try ctx.fetchCount(FetchDescriptor<Transaction>()), 7)
    }

    func testInconsistencyRollsBack() throws {
        IComptaImporter.testHookCorruptFirstAmount = true
        defer { IComptaImporter.testHookCorruptFirstAmount = false }
        XCTAssertThrowsError(try importNow()) {
            guard case .inconsistent(let report)? = $0 as? IComptaImporter.ImportError else { return XCTFail("\($0)") }
            XCTAssertFalse(report.isConsistent)
        }
        XCTAssertEqual(try ctx.fetchCount(FetchDescriptor<Account>()), 0)
        XCTAssertEqual(try ctx.fetchCount(FetchDescriptor<Transaction>()), 0)
    }

    // MARK: - Contrôle indépendant et cas limites

    func testSourceCents() {
        XCTAssertEqual(IComptaImporter.sourceCents("-84.2"), -8420)
        XCTAssertEqual(IComptaImporter.sourceCents(" 2450 "), 245000)
        XCTAssertEqual(IComptaImporter.sourceCents("0.005"), 1)
        XCTAssertNil(IComptaImporter.sourceCents("abc"))
        XCTAssertNil(IComptaImporter.sourceCents("1,5"))
        XCTAssertNil(IComptaImporter.sourceCents(""))
        XCTAssertNil(IComptaImporter.sourceCents(nil))
        XCTAssertNil(IComptaImporter.sourceCents("1e3"))
    }

    func testCleanImportHasNoWarnings() throws {
        let r = try importNow()
        XCTAssertEqual(r.droppedRows, 0)
        XCTAssertEqual(r.unparseableAmounts, 0)
        XCTAssertEqual(r.unknownCategoryRefs, 0)
        XCTAssertEqual(r.unlinkedTransfers, 0)
        XCTAssertEqual(r.splitTransfers, 0)
        XCTAssertEqual(r.sourceSplitCount, 8)
        XCTAssertEqual(r.importedSplitCount, 8)
    }

    func testDroppedRowsUnknownAccountAndBadDate() throws {
        try useFile(extraSQL: """
        INSERT INTO ICTransaction VALUES (20,'T20','ZZ','2026-12-02',NULL,0,'Compte inconnu',NULL,1,NULL,NULL,NULL,NULL,'ICTransactionStatus.ClearedStatus');
        INSERT INTO ICTransactionSplit (sqlID,ID,"transaction","index",amount) VALUES (20,'S20','T20',0,'-5');
        INSERT INTO ICTransaction VALUES (21,'T21','A1','pas-une-date',NULL,0,'Date cassée',NULL,1,NULL,NULL,NULL,NULL,'ICTransactionStatus.ClearedStatus');
        INSERT INTO ICTransactionSplit (sqlID,ID,"transaction","index",amount) VALUES (21,'S21','T21',0,'-7');
        """)
        let r = try inconsistentReport()
        XCTAssertEqual(r.droppedRows, 2)
        XCTAssertFalse(r.isConsistent)
        // La ligne à date cassée est comptée côté source : l'écart du compte apparaît aussi.
        XCTAssertFalse(try XCTUnwrap(r.lines.first { $0.sourceAccountID == "A1" }).isConsistent)
    }

    func testUnparseableAmountBlocks() throws {
        try useFile(extraSQL: """
        INSERT INTO ICTransaction VALUES (20,'T20','A1','2026-12-02',NULL,0,'Montant illisible',NULL,1,NULL,NULL,NULL,NULL,'ICTransactionStatus.ClearedStatus');
        INSERT INTO ICTransactionSplit (sqlID,ID,"transaction","index",amount) VALUES (20,'S20','T20',0,'douze');
        """)
        let r = try inconsistentReport()
        XCTAssertEqual(r.unparseableAmounts, 1)
        XCTAssertFalse(r.isConsistent)
    }

    func testUnparseableTransactionAmountWithoutSplitsBlocks() throws {
        try useFile(extraSQL: """
        INSERT INTO ICTransaction VALUES (20,'T20','A2','2026-12-02',NULL,0,'Sans ventilation',NULL,0,'x',NULL,NULL,NULL,'ICTransactionStatus.ClearedStatus');
        """)
        XCTAssertEqual(try inconsistentReport().unparseableAmounts, 1)
    }

    func testSumOfSplitsFalseUsesTransactionAmount() throws {
        // useSumOfSplits = 0 : iCompta affiche le montant de l'opération (10), pas la ventilation (12).
        try useFile(extraSQL: """
        INSERT INTO ICTransaction VALUES (20,'T20','A2','2026-12-02',NULL,0,'Écart',NULL,0,'10',NULL,NULL,NULL,'ICTransactionStatus.ClearedStatus');
        INSERT INTO ICTransactionSplit (sqlID,ID,"transaction","index",amount,category) VALUES (20,'S20','T20',0,'12','C3');
        """)
        let r = try importNow()
        XCTAssertTrue(r.isConsistent)
        let t = try XCTUnwrap(try ctx.fetch(FetchDescriptor<Transaction>()).first { $0.sourceID == "T20" })
        XCTAssertEqual(t.amountCents, 1000)
        XCTAssertEqual(t.splits.map(\.amountCents), [1000])
        XCTAssertEqual(t.splits.first?.category?.name, "Revenus")
    }

    func testSumOfSplitsFalseWithNullSplitAmount() throws {
        // Montant porté par l'opération, ventilation unique sans montant.
        try useFile(extraSQL: """
        INSERT INTO ICTransaction VALUES (20,'T20','A1','2026-12-02',NULL,0,'Sans montant de ventilation',NULL,0,'-1000',NULL,NULL,NULL,'ICTransactionStatus.ClearedStatus');
        INSERT INTO ICTransactionSplit (sqlID,ID,"transaction","index",amount,category) VALUES (20,'S20','T20',0,NULL,'C4');
        """)
        let r = try importNow()
        XCTAssertTrue(r.isConsistent)
        XCTAssertEqual(r.unparseableAmounts, 0)
        let t = try XCTUnwrap(try ctx.fetch(FetchDescriptor<Transaction>()).first { $0.sourceID == "T20" })
        XCTAssertEqual(t.amountCents, -100000)
        XCTAssertEqual(t.splits.count, 1)
        XCTAssertEqual(t.splits.first?.category?.name, "Alimentation")
    }

    func testSumOfSplitsFalseMultipleSplitsGetRemainder() throws {
        // T20 : la ventilation sans montant reçoit le reste ; T21 : aucune vide, une ventilation d'écart est ajoutée.
        try useFile(extraSQL: """
        INSERT INTO ICTransaction VALUES (20,'T20','A1','2026-12-02',NULL,0,'Reste',NULL,0,'-50',NULL,NULL,NULL,'ICTransactionStatus.ClearedStatus');
        INSERT INTO ICTransactionSplit (sqlID,ID,"transaction","index",amount,category) VALUES (20,'S20a','T20',0,'-20','C4');
        INSERT INTO ICTransactionSplit (sqlID,ID,"transaction","index",amount,category) VALUES (21,'S20b','T20',1,NULL,'C2');
        INSERT INTO ICTransaction VALUES (21,'T21','A1','2026-12-02',NULL,0,'Écart',NULL,0,'-50',NULL,NULL,NULL,'ICTransactionStatus.ClearedStatus');
        INSERT INTO ICTransactionSplit (sqlID,ID,"transaction","index",amount,category) VALUES (22,'S21a','T21',0,'-20','C4');
        INSERT INTO ICTransactionSplit (sqlID,ID,"transaction","index",amount,category) VALUES (23,'S21b','T21',1,'-20','C2');
        """)
        let r = try importNow()
        XCTAssertTrue(r.isConsistent)
        XCTAssertEqual(r.sourceSplitCount, r.importedSplitCount)
        let all = try ctx.fetch(FetchDescriptor<Transaction>())
        let t20 = try XCTUnwrap(all.first { $0.sourceID == "T20" }), t21 = try XCTUnwrap(all.first { $0.sourceID == "T21" })
        XCTAssertEqual(t20.orderedSplits.map(\.amountCents), [-2000, -3000])
        XCTAssertEqual(t20.orderedSplits.map { $0.category?.name }, ["Alimentation", "Énergie"])
        XCTAssertEqual(t21.orderedSplits.map(\.amountCents), [-2000, -2000, -1000])
        XCTAssertNil(t21.orderedSplits.last?.category)
        XCTAssertEqual(t21.amountCents, -5000)
    }

    func testPersonHoldingTransactionsIsImportedAsAccount() throws {
        // P1 (classe ICPerson) porte des opérations : importé comme compte « Autre », visible, sans groupe,
        // hors du total même sans réglage (NULL), comme dans iCompta.
        try useFile(extraSQL: """
        UPDATE ICAccount SET hidden=1, includedInTotal=NULL WHERE ID='P1';
        INSERT INTO ICTransaction VALUES (20,'T20','P1','2026-12-02',NULL,0,'Chez le titulaire',NULL,1,NULL,NULL,NULL,NULL,'ICTransactionStatus.ClearedStatus');
        INSERT INTO ICTransactionSplit (sqlID,ID,"transaction","index",amount,category) VALUES (20,'S20','T20',0,'-7.5','C4');
        """)
        let r = try importNow()
        XCTAssertTrue(r.isConsistent)
        XCTAssertEqual(r.droppedRows, 0)
        let accounts = try ctx.fetch(FetchDescriptor<Account>())
        XCTAssertEqual(accounts.count, 4)
        let p = try XCTUnwrap(accounts.first { $0.sourceID == "P1" })
        XCTAssertEqual(p.name, "Titulaire")
        XCTAssertEqual(p.kind, .other)
        XCTAssertNil(p.group)
        XCTAssertFalse(p.hidden)
        XCTAssertFalse(p.includedInTotal)
        XCTAssertEqual(p.transactions.map(\.amountCents), [-750])
        XCTAssertEqual(r.lines.first { $0.sourceAccountID == "P1" }?.importedCount, 1)
    }

    /// Constaté sur la vraie base (2026-12-13) : « Tous les comptes » d'iCompta ne compte pas le titulaire.
    func testPersonIsNeverIncludedInTotal() throws {
        try useFile(extraSQL: """
        UPDATE ICAccount SET includedInTotal=NULL WHERE ID='P1';
        INSERT INTO ICTransaction VALUES (20,'T20','P1','2026-12-02',NULL,0,'Chez le titulaire',NULL,1,NULL,NULL,NULL,NULL,'ICTransactionStatus.ClearedStatus');
        INSERT INTO ICTransactionSplit (sqlID,ID,"transaction","index",amount) VALUES (20,'S20','T20',0,'-1');
        """)
        _ = try importNow()
        let p = try XCTUnwrap(try ctx.fetch(FetchDescriptor<Account>()).first { $0.sourceID == "P1" })
        XCTAssertFalse(p.includedInTotal)
    }

    func testUnknownCategoryIsWarningOnly() throws {
        try useFile(extraSQL: """
        INSERT INTO ICTransaction VALUES (20,'T20','A1','2026-12-02',NULL,0,'Catégorie perdue',NULL,1,NULL,NULL,NULL,NULL,'ICTransactionStatus.ClearedStatus');
        INSERT INTO ICTransactionSplit (sqlID,ID,"transaction","index",amount,category) VALUES (20,'S20','T20',0,'-5','NOPE');
        """)
        let r = try importNow()
        XCTAssertTrue(r.isConsistent)
        XCTAssertEqual(r.unknownCategoryRefs, 1)
    }

    func testUnlinkedTransfersToMissingOrCanceledSplit() throws {
        try useFile(extraSQL: """
        INSERT INTO ICTransaction VALUES (20,'T20','A1','2026-12-02',NULL,0,'Vers rien',NULL,1,NULL,NULL,NULL,NULL,'ICTransactionStatus.ClearedStatus');
        INSERT INTO ICTransactionSplit (sqlID,ID,"transaction","index",amount,linkedSplit) VALUES (20,'S20','T20',0,'-5','MANQUANT');
        INSERT INTO ICTransaction VALUES (21,'T21','A1','2026-12-02',NULL,0,'Vers annulée',NULL,1,NULL,NULL,NULL,NULL,'ICTransactionStatus.ClearedStatus');
        INSERT INTO ICTransactionSplit (sqlID,ID,"transaction","index",amount,linkedSplit) VALUES (21,'S21','T21',0,'-6','S7');
        """)
        let r = try importNow()
        XCTAssertTrue(r.isConsistent)
        XCTAssertEqual(r.unlinkedTransfers, 2)
        XCTAssertEqual(r.splitTransfers, 0)
        let all = try ctx.fetch(FetchDescriptor<Transaction>())
        XCTAssertNil(all.first { $0.sourceID == "T20" }?.transferGroupID)
        XCTAssertNil(all.first { $0.sourceID == "T21" }?.transferGroupID)
    }

    func testSplitTransferIsNotLinked() throws {
        // S20 pointe vers S3a, ventilation d'une opération à plusieurs ventilations.
        try useFile(extraSQL: """
        INSERT INTO ICTransaction VALUES (20,'T20','A2','2026-12-02',NULL,0,'Vers ventilée',NULL,1,NULL,NULL,NULL,NULL,'ICTransactionStatus.ClearedStatus');
        INSERT INTO ICTransactionSplit (sqlID,ID,"transaction","index",amount,linkedSplit) VALUES (20,'S20','T20',0,'60','S3a');
        """)
        let r = try importNow()
        XCTAssertTrue(r.isConsistent)
        XCTAssertEqual(r.splitTransfers, 1)
        let all = try ctx.fetch(FetchDescriptor<Transaction>())
        XCTAssertNil(all.first { $0.sourceID == "T20" }?.transferGroupID)
        XCTAssertNil(all.first { $0.sourceID == "T3" }?.transferGroupID)
        XCTAssertNotNil(all.first { $0.sourceID == "T4" }?.transferGroupID)
        // L'autre côté est tout de même mémorisé sur chaque ventilation liée.
        let t20 = try XCTUnwrap(all.first { $0.sourceID == "T20" }), t3 = try XCTUnwrap(all.first { $0.sourceID == "T3" })
        XCTAssertEqual(t20.splits.first?.transferAccount?.sourceID, "A1")
        // Seule la ventilation qui porte le lien (S20) le reçoit ; S3a ne pointe vers rien.
        XCTAssertEqual(t3.orderedSplits.map { $0.transferAccount?.sourceID }, [nil, nil])
        XCTAssertEqual(RegisterModel.categoryLabel(t20, peers: [:]), "[Courant fictif]")
        XCTAssertEqual(RegisterModel.categoryLabel(t3, peers: [:]), "— Ventilée (2) —")
    }

    func testBidirectionalSplitTransferRecordsBothSidesButStaysVentilated() throws {
        try useFile(extraSQL: """
        INSERT INTO ICTransaction VALUES (20,'T20','A2','2026-12-02',NULL,0,'Vers ventilée',NULL,1,NULL,NULL,NULL,NULL,'ICTransactionStatus.ClearedStatus');
        INSERT INTO ICTransactionSplit (sqlID,ID,"transaction","index",amount,linkedSplit) VALUES (20,'S20','T20',0,'60','S3a');
        UPDATE ICTransactionSplit SET linkedSplit='S20' WHERE ID='S3a';
        """)
        let r = try importNow()
        XCTAssertTrue(r.isConsistent)
        XCTAssertEqual(r.splitTransfers, 2)
        let all = try ctx.fetch(FetchDescriptor<Transaction>())
        let t3 = try XCTUnwrap(all.first { $0.sourceID == "T3" })
        XCTAssertNil(t3.transferGroupID)
        XCTAssertEqual(t3.orderedSplits.map { $0.transferAccount?.sourceID }, ["A2", nil])
        XCTAssertEqual(RegisterModel.categoryLabel(t3, peers: [:]), "— Ventilée (2) —")
    }

    func testChainedTransferIsNotLinked() throws {
        // S20 -> S4b, mais S4b est déjà lié à S4a : chaîne, rien de plus n'est lié.
        try useFile(extraSQL: """
        INSERT INTO ICTransaction VALUES (20,'T20','A2','2026-12-02',NULL,0,'Chaîne',NULL,1,NULL,NULL,NULL,NULL,'ICTransactionStatus.ClearedStatus');
        INSERT INTO ICTransactionSplit (sqlID,ID,"transaction","index",amount,linkedSplit) VALUES (20,'S20','T20',0,'500','S4b');
        """)
        let r = try importNow()
        XCTAssertEqual(r.splitTransfers, 1)
        let all = try ctx.fetch(FetchDescriptor<Transaction>())
        XCTAssertNil(all.first { $0.sourceID == "T20" }?.transferGroupID)
        XCTAssertEqual(all.first { $0.sourceID == "T4" }?.transferGroupID, all.first { $0.sourceID == "T5" }?.transferGroupID)
    }

    func testEmptyIDRowsAreSkipped() throws {
        try useFile(extraSQL: """
        INSERT INTO ICCategory VALUES (9,'','ROOT',9,'Sans identifiant','0 0 0 1',1,0);
        """)
        let r = try importNow()
        XCTAssertTrue(r.isConsistent)
        XCTAssertEqual(r.categories, 4)
    }

    func testNotEmptyWhenOnlyCategoriesOrPayeesExist() throws {
        ctx.insert(MacMoney.Category(name: "Seule", kind: .expense))
        try ctx.save()
        XCTAssertThrowsError(try importNow()) { XCTAssertEqual($0 as? IComptaImporter.ImportError, .notEmpty) }

        container = try ModelContainer(for: Schema(SchemaModels.all),
                                       configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        ctx = ModelContext(container)
        ctx.insert(Payee(name: "Seul"))
        try ctx.save()
        XCTAssertThrowsError(try importNow()) { XCTAssertEqual($0 as? IComptaImporter.ImportError, .notEmpty) }
    }

    func testReplaceRemovesOldCategoriesAndPayees() throws {
        _ = try importNow()
        ctx.insert(MacMoney.Category(name: "Orpheline", kind: .expense))
        ctx.insert(Payee(name: "Orphelin"))
        try ctx.save()
        let r = try importNow(replace: true)
        XCTAssertTrue(r.isConsistent)
        let cats = try ctx.fetch(FetchDescriptor<MacMoney.Category>())
        XCTAssertFalse(cats.contains { $0.name == "Orpheline" })
        XCTAssertEqual(cats.count, 4)
        let payees = try ctx.fetch(FetchDescriptor<Payee>())
        XCTAssertFalse(payees.contains { $0.name == "Orphelin" })
        XCTAssertEqual(try ctx.fetchCount(FetchDescriptor<Transaction>()), 7)
        XCTAssertEqual(try ctx.fetchCount(FetchDescriptor<Split>()), 8)
    }

    func testPlannedTransactionsDoNotFeedPayees() throws {
        try useFile(extraSQL: """
        INSERT INTO ICTransaction VALUES (20,'T20','A1','2027-02-01',NULL,0,'Supermarché',NULL,1,NULL,NULL,NULL,NULL,'ICTransactionStatus.PlannedStatus');
        INSERT INTO ICTransactionSplit (sqlID,ID,"transaction","index",amount,category) VALUES (20,'S20','T20',0,'-30','C2');
        """)
        _ = try importNow()
        let payees = try ctx.fetch(FetchDescriptor<Payee>())
        let market = try XCTUnwrap(payees.first { $0.name == "Supermarché" })
        XCTAssertEqual(market.useCount, 1)
        XCTAssertEqual(market.lastCategory?.name, "Alimentation")
        XCTAssertEqual(payees.first { $0.name == "Assurance" }?.useCount, 0)
        XCTAssertNil(payees.first { $0.name == "Assurance" }?.lastCategory)
    }

    func testSameAccountTransferIsNotLinked() throws {
        try useFile(extraSQL: """
        INSERT INTO ICTransaction VALUES (20,'T20','A1','2026-12-02',NULL,0,'Interne',NULL,1,NULL,NULL,NULL,NULL,'ICTransactionStatus.ClearedStatus');
        INSERT INTO ICTransactionSplit (sqlID,ID,"transaction","index",amount,linkedSplit) VALUES (20,'S20','T20',0,'-5','S21');
        INSERT INTO ICTransaction VALUES (21,'T21','A1','2026-12-02',NULL,0,'Interne',NULL,1,NULL,NULL,NULL,NULL,'ICTransactionStatus.ClearedStatus');
        INSERT INTO ICTransactionSplit (sqlID,ID,"transaction","index",amount,linkedSplit) VALUES (21,'S21','T21',0,'5','S20');
        """)
        let r = try importNow()
        XCTAssertTrue(r.isConsistent)
        let all = try ctx.fetch(FetchDescriptor<Transaction>())
        for id in ["T20", "T21"] {
            let t = try XCTUnwrap(all.first { $0.sourceID == id })
            XCTAssertNil(t.splits.first?.transferAccount)
            XCTAssertNil(t.transferGroupID)
        }
        XCTAssertEqual(r.sameAccountTransfers, 1)
        XCTAssertTrue(r.hasWarnings)
    }

    func testAdjustedSplitsCounter() throws {
        let clean = try importNow()
        XCTAssertEqual(clean.adjustedSplits, 0)
        XCTAssertFalse(clean.hasWarnings)
        try useFile(extraSQL: """
        INSERT INTO ICTransaction VALUES (20,'T20','A1','2026-12-02',NULL,0,'Reste',NULL,0,'-50',NULL,NULL,NULL,'ICTransactionStatus.ClearedStatus');
        INSERT INTO ICTransactionSplit (sqlID,ID,"transaction","index",amount,category) VALUES (20,'S20a','T20',0,'-20','C4');
        INSERT INTO ICTransactionSplit (sqlID,ID,"transaction","index",amount,category) VALUES (21,'S20b','T20',1,NULL,'C2');
        INSERT INTO ICTransaction VALUES (21,'T21','A1','2026-12-02',NULL,0,'Déjà juste',NULL,0,'-40',NULL,NULL,NULL,'ICTransactionStatus.ClearedStatus');
        INSERT INTO ICTransactionSplit (sqlID,ID,"transaction","index",amount,category) VALUES (22,'S21a','T21',0,'-40','C4');
        """)
        let r = try importNow(replace: true)
        XCTAssertTrue(r.isConsistent)
        XCTAssertEqual(r.adjustedSplits, 1)
        XCTAssertTrue(r.hasWarnings)
    }

    func testOrderedSplitsKeepSourceOrderWithGapSplit() throws {
        // Deux ventilations source (la première liée à A2) + une ventilation d'écart ajoutée en dernier.
        try useFile(extraSQL: """
        INSERT INTO ICTransaction VALUES (20,'T20','A1','2026-12-02',NULL,0,'Avec écart',NULL,0,'-50',NULL,NULL,NULL,'ICTransactionStatus.ClearedStatus');
        INSERT INTO ICTransactionSplit (sqlID,ID,"transaction","index",amount,category,linkedSplit) VALUES (20,'S20a','T20',0,'-20','C4','S99');
        INSERT INTO ICTransactionSplit (sqlID,ID,"transaction","index",amount,category) VALUES (21,'S20b','T20',1,'-20','C2');
        INSERT INTO ICTransaction VALUES (22,'T99','A2','2026-12-02',NULL,0,'Autre côté',NULL,1,NULL,NULL,NULL,NULL,'ICTransactionStatus.ClearedStatus');
        INSERT INTO ICTransactionSplit (sqlID,ID,"transaction","index",amount,linkedSplit) VALUES (22,'S99','T99',0,'20','S20a');
        """)
        let r = try importNow()
        XCTAssertTrue(r.isConsistent)
        let t = try XCTUnwrap(try ctx.fetch(FetchDescriptor<Transaction>()).first { $0.sourceID == "T20" })
        let s = t.orderedSplits
        XCTAssertEqual(s.map(\.amountCents), [-2000, -2000, -1000])
        XCTAssertEqual(s.map { $0.category?.name }, ["Alimentation", "Énergie", nil])
        XCTAssertEqual(s.map { $0.transferAccount?.sourceID }, ["A2", nil, nil])
        XCTAssertEqual(s[2].memo, "Écart avec le montant iCompta")
    }
}
