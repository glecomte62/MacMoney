import SwiftData
import XCTest
@testable import MacMoney

@MainActor
final class IComptaScheduleImportTests: XCTestCase {
    static let scheduleSQL = """
    CREATE TABLE ICScheduledTransaction ("sqlID" INTEGER PRIMARY KEY, "ID" TEXT UNIQUE NOT NULL, "account" TEXT NOT NULL,
      "date" TEXT NOT NULL, "index" INTEGER NOT NULL, "name" TEXT NOT NULL, "comment" TEXT, "useSumOfSplits" INTEGER NOT NULL,
      "amount" TEXT, "type" TEXT, "number" TEXT, "frequency" INTEGER, "frequencyUnit" INTEGER,
      "numberOfOccurrences" INTEGER, "nextOccurrence" INTEGER NOT NULL);
    CREATE TABLE ICScheduledTransactionSplit ("sqlID" INTEGER PRIMARY KEY, "ID" TEXT UNIQUE NOT NULL, "transaction" TEXT NOT NULL,
      "index" INTEGER NOT NULL, "amount" TEXT, "comment" TEXT, "category" TEXT, "linkedSplit" TEXT);
    -- loyer mensuel, 12 fois, 3 déjà créées
    INSERT INTO ICScheduledTransaction VALUES (1,'SC1','A1','2026-10-05',0,'Propriétaire fictif',NULL,1,NULL,'Domiciliation',NULL,1,2,12,3);
    INSERT INTO ICScheduledTransactionSplit VALUES (1,'SS1','SC1',0,'-800',NULL,'C1',NULL);
    -- virement mensuel courant → épargne (deux échéances liées)
    INSERT INTO ICScheduledTransaction VALUES (2,'SC2','A1','2026-01-28',1,'Épargne mensuelle',NULL,1,NULL,'Virement',NULL,1,2,NULL,12);
    INSERT INTO ICScheduledTransactionSplit VALUES (2,'SS2','SC2',0,'-200',NULL,NULL,'SS3');
    INSERT INTO ICScheduledTransaction VALUES (3,'SC3','A2','2026-01-28',0,'Épargne mensuelle',NULL,1,NULL,'Virement',NULL,1,2,NULL,12);
    INSERT INTO ICScheduledTransactionSplit VALUES (3,'SS3','SC3',0,'200',NULL,NULL,'SS2');
    -- une seule fois, ventilée
    INSERT INTO ICScheduledTransaction VALUES (4,'SC4','A1','2027-02-01',2,'Taxe fictive','note',1,NULL,NULL,'7',0,2,NULL,0);
    INSERT INTO ICScheduledTransactionSplit VALUES (4,'SS4a','SC4',0,'-100','a','C1',NULL);
    INSERT INTO ICScheduledTransactionSplit VALUES (5,'SS4b','SC4',1,'-50',NULL,'C2',NULL);
    -- unité inconnue : illisible
    INSERT INTO ICScheduledTransaction VALUES (5,'SC5','A1','2026-01-01',3,'Bizarre',NULL,1,NULL,NULL,NULL,1,9,NULL,0);
    INSERT INTO ICScheduledTransactionSplit VALUES (6,'SS5','SC5',0,'-1',NULL,NULL,NULL);
    """

    func testSpecsPairTransfersAndSkipUnreadable() throws {
        let url = try IComptaFixture.make(extraSQL: Self.scheduleSQL)
        defer { try? FileManager.default.removeItem(at: url) }
        let (specs, unreadable) = IComptaScheduleImport.specs(try IComptaReader.read(url))
        XCTAssertEqual(unreadable, 1)
        XCTAssertEqual(specs.map(\.sourceID), ["SC1", "SC2", "SC4"])
        let transfer = specs[1]
        XCTAssertEqual(transfer.parts, [.init(amountCents: -20_000, categoryID: nil, transferAccountID: "A2", memo: "")])
        XCTAssertEqual(specs[0].count, 12); XCTAssertEqual(specs[0].nextIndex, 3); XCTAssertEqual(specs[0].unit, .month)
        XCTAssertEqual(specs[2].every, 0); XCTAssertNil(specs[2].count); XCTAssertEqual(specs[2].parts.count, 2)
    }

    func testFullImportKeepsICompaNextOccurrence() throws {
        let url = try IComptaFixture.make(extraSQL: Self.scheduleSQL)
        defer { try? FileManager.default.removeItem(at: url) }
        let container = try ModelContainer(for: Schema(SchemaModels.all), configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let report = try IComptaImporter.run(source: url, context: container.mainContext, replaceExisting: false, today: Day.make(2026, 12, 12))
        XCTAssertEqual(report.schedules, 3)
        let all = try container.mainContext.fetch(FetchDescriptor<ScheduledTransaction>())
        let loyer = try XCTUnwrap(all.first { $0.sourceID == "SC1" })
        XCTAssertEqual(loyer.nextIndex, 3)
        XCTAssertEqual(loyer.orderedSplits.first?.category?.name, "Maison")
        XCTAssertEqual(all.first { $0.sourceID == "SC2" }?.transferAccount?.name, "Épargne fictive")
    }

    func testMergeMatchesByNameStartsFromTodayAndIsIdempotent() throws {
        let url = try IComptaFixture.make(extraSQL: Self.scheduleSQL)
        defer { try? FileManager.default.removeItem(at: url) }
        let container = try ModelContainer(for: Schema(SchemaModels.all), configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let ctx = container.mainContext
        let a = Account(name: "courant FICTIF", kind: .checking); ctx.insert(a)
        let maison = MacMoney.Category(name: "Maison"); ctx.insert(maison)
        try ctx.save()
        let today = Day.make(2026, 12, 12)
        let r = try IComptaScheduleImport.merge(source: url, context: ctx, today: today)
        XCTAssertEqual(r, .init(created: 3, alreadyPresent: 0, missingAccount: 0, unreadable: 1))
        let loyer = try XCTUnwrap(try ctx.fetch(FetchDescriptor<ScheduledTransaction>()).first { $0.sourceID == "SC1" })
        XCTAssertEqual(loyer.orderedSplits.first?.category, maison)
        // Première occurrence à partir du 12/12 : 5 janv. 2027 (rang 3), créée comme prévue (horizon 1 mois).
        XCTAssertEqual(try ScheduleEngine.planned(of: loyer, context: ctx).map(\.date), [Day.make(2027, 1, 5)])
        let again = try IComptaScheduleImport.merge(source: url, context: ctx, today: today)
        XCTAssertEqual(again.created, 0)
        XCTAssertEqual(again.alreadyPresent, 3)
    }
}
