import XCTest
@testable import MacMoney

final class ImportPipelineTests: XCTestCase {
    typealias P = ImportPipeline

    func line(_ d: Int, _ amount: Int, _ payee: String, ref: String? = nil, memo: String = "") -> ImportLine {
        ImportLine(date: Day.make(2026, 12, d), amountCents: amount, payee: payee, memo: memo, reference: ref)
    }

    func run(_ lines: [ImportLine], existing: [P.Existing] = [], known: Set<String> = [], rules: [P.RuleData] = [],
             last: @escaping (String) -> String? = { _ in nil }) -> P.Result {
        P.run(lines, existing: existing, knownFingerprints: known, rules: rules, lastCategory: last)
    }

    func testFingerprints() {
        let fps = P.fingerprints([line(5, -640, "Boulangerie Fictive"), line(5, -640, "BOULANGERIE fictive"), line(6, 100, "X", ref: "R1")])
        XCTAssertEqual(fps, ["2026-12-05|-640|boulangerie fictive#1", "2026-12-05|-640|boulangerie fictive#2", "ref:R1"])
    }

    func testKnownLinesAreDropped() {
        let existing = [P.Existing(uid: UUID(), date: Day.make(2026, 12, 1), amountCents: 5, payee: "a", sourceID: "ref:R1", isUncleared: false)]
        let r = run([line(6, 100, "X", ref: "R1"), line(7, 200, "Y", ref: "R2"), line(8, 300, "Z")], existing: existing, known: ["ref:R2"])
        XCTAssertEqual(r.alreadyKnown, 2)
        XCTAssertEqual(r.proposals.map(\.line.payee), ["Z"])
        XCTAssertEqual(r.proposals.first?.fingerprint, "2026-12-08|300|z#1")
    }

    func testMatchManualEntry() {
        let manual = UUID(), cleared = UUID()
        let existing = [
            P.Existing(uid: cleared, date: Day.make(2026, 12, 4), amountCents: -640, payee: "Autre", sourceID: nil, isUncleared: false),
            P.Existing(uid: manual, date: Day.make(2026, 12, 1), amountCents: -640, payee: "Pain", sourceID: nil, isUncleared: true),
        ]
        let r = run([line(5, -640, "BOULANGERIE"), line(5, -640, "BOULANGERIE")], existing: existing)
        XCTAssertEqual(r.proposals[0].matchUID, manual)
        XCTAssertNil(r.proposals[0].duplicateUID)
        XCTAssertEqual(r.proposals.count, 1, "la seconde ligne est l'opération pointée du 4, déjà au registre")
        XCTAssertEqual(r.links, [P.Link(fingerprint: "2026-12-05|-640|boulangerie#2", uid: cleared)])
    }

    func testRecognizesEntriesAlreadyInRegister() {
        let icompta = UUID(), closer = UUID(), planned = UUID(), linked = UUID()
        let existing = [
            P.Existing(uid: icompta, date: Day.make(2026, 12, 2), amountCents: -1_250, payee: "Syndicat",
                       sourceID: "0A1B2C3D-0000-4000-8000-000000000001", isUncleared: false),
            P.Existing(uid: closer, date: Day.make(2026, 12, 10), amountCents: -999, payee: "Autre", sourceID: nil, isUncleared: false),
            P.Existing(uid: planned, date: Day.make(2026, 12, 20), amountCents: -500, payee: "Loyer", sourceID: nil, isUncleared: false, isPlanned: true),
            P.Existing(uid: linked, date: Day.make(2026, 12, 25), amountCents: -700, payee: "X", sourceID: "ref:OLD", isUncleared: false),
        ]
        let r = run([line(4, -1_250, "PAIEMENT VISA SYNDICAT"), line(14, -999, "B"), line(20, -500, "LOYER"), line(25, -700, "X")],
                    existing: existing)
        XCTAssertEqual(r.links.map(\.uid), [icompta], "à 2 jours : reconnue ; à 4 jours : non")
        XCTAssertEqual(r.proposals.map(\.line.payee), ["B", "LOYER", "X"], "ni échéance ni opération déjà reliée à la banque")
    }

    func testRecognitionPrefersClosestThenSimilarPayee() {
        let a = UUID(), b = UUID(), c = UUID()
        let existing = [
            P.Existing(uid: a, date: Day.make(2026, 12, 5), amountCents: -300, payee: "Pharmacie", sourceID: nil, isUncleared: false),
            P.Existing(uid: b, date: Day.make(2026, 12, 5), amountCents: -300, payee: "Boulangerie", sourceID: nil, isUncleared: false),
            P.Existing(uid: c, date: Day.make(2026, 12, 6), amountCents: -300, payee: "Boulangerie", sourceID: nil, isUncleared: false),
        ]
        XCTAssertEqual(P.recognized(date: Day.make(2026, 12, 5), amountCents: -300, payees: ["CARTE BOULANGERIE"],
                                    existing: existing, used: [])?.uid, b)
        XCTAssertEqual(P.recognized(date: Day.make(2026, 12, 6), amountCents: -300, payees: ["Z"], existing: existing, used: [])?.uid, c)
        XCTAssertTrue(P.isBankFingerprint("2026-12-05|-640|pain#1"))
        XCTAssertTrue(P.isBankFingerprint("ref:R1"))
        XCTAssertFalse(P.isBankFingerprint("0A1B2C3D-0000-4000-8000-000000000001"))
        XCTAssertFalse(P.isBankFingerprint(nil))
    }

    func testMatchWindowAndImportedEntriesExcluded() {
        let manual = UUID(), imported = UUID()
        let existing = [P.Existing(uid: manual, date: Day.make(2026, 12, 1), amountCents: -640, payee: "Pain", sourceID: nil, isUncleared: true)]
        XCTAssertNil(run([line(7, -640, "B")], existing: existing).proposals[0].matchUID)
        XCTAssertEqual(run([line(6, -640, "B")], existing: existing).proposals[0].matchUID, manual)
        let fromBank = [P.Existing(uid: imported, date: Day.make(2026, 12, 5), amountCents: -640, payee: "B", sourceID: "ref:X", isUncleared: true)]
        let r = run([line(5, -640, "B")], existing: fromBank)
        XCTAssertNil(r.proposals[0].matchUID, "une opération déjà importée n'est pas proposée au rapprochement")
        XCTAssertEqual(r.proposals[0].duplicateUID, imported)
    }

    func testProbableDuplicate() {
        let old = UUID()
        let existing = [P.Existing(uid: old, date: Day.make(2026, 12, 4), amountCents: -2_000, payee: "Station Fictive Lille", sourceID: "ref:OLD", isUncleared: false)]
        let r = run([line(6, -2_000, "STATION FICTIVE"), line(9, -2_000, "STATION FICTIVE")], existing: existing)
        XCTAssertEqual(r.proposals[0].duplicateUID, old)
        XCTAssertNil(r.proposals[1].duplicateUID)
    }

    func testPayeesClose() {
        XCTAssertTrue(P.payeesClose("Station Fictive Lille", "STATION FICTIVE"))
        XCTAssertTrue(P.payeesClose("Delhaize Fictif", "DELHAIZE 123 BRUXELLES"))
        XCTAssertTrue(P.payeesClose("PAIEMENT CARTE DELHAIZE", "Delhaize"))
        XCTAssertFalse(P.payeesClose("PAIEMENT CARTE X", "PAIEMENT CARTE Y"))
        XCTAssertFalse(P.payeesClose("Pain", "Boulangerie"))
        XCTAssertFalse(P.payeesClose("", "Boulangerie"))
    }

    func testRules() {
        let rules = [P.RuleData(pattern: "delhaize", renameTo: "Delhaize", categoryText: "Alimentation"),
                     P.RuleData(pattern: "carte", renameTo: "", categoryText: "Divers")]
        let r = run([line(5, -1_000, "PAIEMENT CARTE DELHAIZE 123"), line(5, -50, "PAIEMENT CARTE X"), line(5, -70, "Boulangerie fictive")],
                    rules: rules, last: { $0 == "Boulangerie fictive" ? "Alimentation › Pain" : nil })
        XCTAssertEqual(r.proposals.map(\.payee), ["Delhaize", "PAIEMENT CARTE X", "Boulangerie fictive"])
        XCTAssertEqual(r.proposals.map(\.categoryText), ["Alimentation", "Divers", "Alimentation › Pain"])
    }

    func testRuleMatchesMemoAndFallsBackToPayeeMemory() {
        let rules = [P.RuleData(pattern: "loyer", renameTo: "Propriétaire fictif", categoryText: "")]
        let r = run([line(1, -80_000, "VIREMENT", memo: "Loyer décembre")], rules: rules,
                    last: { $0 == "Propriétaire fictif" ? "Logement" : nil })
        XCTAssertEqual(r.proposals[0].payee, "Propriétaire fictif")
        XCTAssertEqual(r.proposals[0].categoryText, "Logement")
    }

    func testPlannedOperationIsProposedForReconciliation() {
        let near = UUID(), far = UUID()
        let existing = [
            P.Existing(uid: far, date: Day.make(2026, 12, 1), amountCents: -16_929, payee: "Receveur", sourceID: "plan:x#1",
                       isUncleared: true, isPlanned: true),
            P.Existing(uid: near, date: Day.make(2026, 12, 15), amountCents: -16_929, payee: "Receveur", sourceID: "plan:x#2",
                       isUncleared: true, isPlanned: true),
        ]
        let r = run([line(14, -16_929, "VIREMENT SPW")], existing: existing)
        XCTAssertEqual(r.proposals.first?.matchUID, near)
        XCTAssertTrue(run([line(25, -16_929, "VIREMENT SPW")], existing: existing).proposals.first?.matchUID == nil,
                      "au-delà de 5 jours : pas de rapprochement")
    }
}
