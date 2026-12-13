import SwiftData
import XCTest
@testable import MacMoney

@MainActor
final class RegisterEntryTests: XCTestCase {
    var ctx: ModelContext!
    var main: Account!
    var savings: Account!

    override func setUp() async throws {
        let container = try ModelContainer(for: Schema(SchemaModels.all),
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        ctx = ModelContext(container)
        main = Account(name: "Courant fictif", kind: .checking); ctx.insert(main)
        savings = Account(name: "Épargne fictive", kind: .savings); ctx.insert(savings)
        try ctx.save()
    }

    func entry(debit: String = "", credit: String = "", category: String = "") -> RegisterEntry {
        RegisterEntry(date: Day.make(2026, 12, 2), number: "CB", payee: "Supermarché", category: category,
                      memo: "", debit: debit, credit: credit)
    }

    func testDebit() throws {
        let d = try entry(debit: "84,20", category: "Alimentation").draft(account: main, context: ctx)
        XCTAssertEqual(d.amountCents, -8420)
        XCTAssertNil(d.splits.first?.category)                       // pas encore créée
        XCTAssertEqual(d.pendingCategoryPath, "Alimentation")
        XCTAssertTrue(try ctx.fetch(FetchDescriptor<MacMoney.Category>()).isEmpty)
        let t = try TransactionStore.create(d, in: main, context: ctx)
        XCTAssertEqual(t.orderedSplits.first?.category?.name, "Alimentation")   // créée à l'enregistrement
        XCTAssertNil(d.transferAccount)
    }

    func testCredit() throws {
        XCTAssertEqual(try entry(credit: "2 450").draft(account: main, context: ctx).amountCents, 245000)
    }

    func testTransferByBracketedAccount() throws {
        let d = try entry(debit: "500", category: "[épargne fictive]").draft(account: main, context: ctx)
        XCTAssertEqual(d.transferAccount?.persistentModelID, savings.persistentModelID)
        XCTAssertNil(d.splits.first?.category)
    }

    func testErrors() {
        XCTAssertThrowsError(try entry().draft(account: main, context: ctx)) {
            XCTAssertEqual($0 as? RegisterEntry.EntryError, .missingAmount)
        }
        XCTAssertThrowsError(try entry(debit: "1", credit: "2").draft(account: main, context: ctx)) {
            XCTAssertEqual($0 as? RegisterEntry.EntryError, .bothAmounts)
        }
        XCTAssertThrowsError(try entry(debit: "abc").draft(account: main, context: ctx)) {
            XCTAssertEqual($0 as? RegisterEntry.EntryError, .invalidAmount)
        }
        XCTAssertThrowsError(try entry(debit: "5", category: "[Inconnu]").draft(account: main, context: ctx)) {
            XCTAssertEqual($0 as? RegisterEntry.EntryError, .unknownAccount)
        }
        XCTAssertThrowsError(try entry(debit: "5", category: "[Courant fictif]").draft(account: main, context: ctx)) {
            XCTAssertEqual($0 as? RegisterEntry.EntryError, .transferToSelf)
        }
    }

    func testZeroAmountRejected() {
        XCTAssertThrowsError(try entry(debit: "0").draft(account: main, context: ctx)) {
            XCTAssertEqual($0 as? RegisterEntry.EntryError, .zeroAmount)
        }
    }

    func testNegativeDebitBecomesCredit() throws {
        XCTAssertEqual(try entry(debit: "-10").draft(account: main, context: ctx).amountCents, 1000)
    }

    func testEntryFromSimpleTransactionRoundTrips() throws {
        let food = MacMoney.Category(name: "Alimentation"); ctx.insert(food)
        let t = Transaction(account: main, date: Day.make(2026, 12, 4), payee: "Épicerie fictive"); ctx.insert(t)
        t.setSplits([(-1_250, food, "pain")])
        t.number = "12"; t.method = "Bancontact"; t.memo = "samedi"; t.status = .cleared
        try ctx.save()

        let e = try XCTUnwrap(RegisterEntry.from(t, context: ctx))
        XCTAssertEqual(e.debit, "12,50")
        XCTAssertEqual(e.credit, "")
        XCTAssertEqual(e.category, "Alimentation")
        XCTAssertEqual(e.status, .cleared)
        XCTAssertEqual(e.splitMemo, "pain")

        let d = try e.draft(account: main, context: ctx)
        XCTAssertEqual(d.amountCents, -1_250)
        XCTAssertEqual(d.status, .cleared)
        XCTAssertEqual(d.method, "Bancontact")
        XCTAssertEqual(d.memo, "samedi")
        XCTAssertEqual(d.splits.first?.memo, "pain")
        XCTAssertEqual(d.splits.first?.category?.name, "Alimentation")
    }

    func testEntryFromLinkedTransferShowsAccount() throws {
        let draft = TransactionDraft(date: Day.make(2026, 12, 4), payee: "Virement", number: "", method: "", memo: "",
                                     status: .none, splits: [.init(amountCents: 5_000, category: nil, memo: "")],
                                     transferAccount: savings)
        let t = try TransactionStore.create(draft, in: main, context: ctx)
        let e = try XCTUnwrap(RegisterEntry.from(t, context: ctx))
        XCTAssertEqual(e.category, "[Épargne fictive]")
        XCTAssertEqual(e.credit, "50,00")
    }

    func testEntryFromSplitTransactionIsNil() throws {
        let t = Transaction(account: main, date: Day.make(2026, 12, 4), payee: "Ventilée fictive"); ctx.insert(t)
        t.setSplits([(-100, nil, ""), (-200, nil, "")])
        XCTAssertNil(RegisterEntry.from(t, context: ctx))
    }

    func testUneditedTransferKeepsExactPeerAccountWithHomonyms() throws {
        let second = Account(name: "epargne fictive", kind: .savings); ctx.insert(second)
        let draft = TransactionDraft(date: Day.make(2026, 12, 4), payee: "Virement", number: "", method: "", memo: "",
                                     status: .none, splits: [.init(amountCents: -5_000, category: nil, memo: "")],
                                     transferAccount: second)
        let t = try TransactionStore.create(draft, in: main, context: ctx)
        let e = try XCTUnwrap(RegisterEntry.from(t, context: ctx))
        let d = try e.draft(account: main, context: ctx)
        XCTAssertEqual(d.transferAccount?.persistentModelID, second.persistentModelID)
    }

    func testUneditedCategoryWithSeparatorCharactersKeepsCategory() throws {
        let cat = MacMoney.Category(name: "Auto: Entretien fictif"); ctx.insert(cat)
        let t = Transaction(account: main, date: Day.make(2026, 12, 4), payee: "Garage fictif"); ctx.insert(t)
        t.setSplits([(-4_000, cat, "")])
        try ctx.save()
        let e = try XCTUnwrap(RegisterEntry.from(t, context: ctx))
        let d = try e.draft(account: main, context: ctx)
        XCTAssertEqual(d.splits.first?.category?.persistentModelID, cat.persistentModelID)
        XCTAssertNil(d.pendingCategoryPath)
    }

    func testUneditedZeroAmountCanBeResaved() throws {
        let cat = MacMoney.Category(name: "Divers fictif"); ctx.insert(cat)
        let t = Transaction(account: main, date: Day.make(2026, 12, 4), payee: "Zéro fictif"); ctx.insert(t)
        t.setSplits([(0, cat, "")])
        try ctx.save()
        let e = try XCTUnwrap(RegisterEntry.from(t, context: ctx))
        XCTAssertEqual(try e.draft(account: main, context: ctx).amountCents, 0)
    }

    func testEditedCategoryTextStillResolvesByText() throws {
        let cat = MacMoney.Category(name: "Alimentation"); ctx.insert(cat)
        let other = MacMoney.Category(name: "Loisirs"); ctx.insert(other)
        let t = Transaction(account: main, date: Day.make(2026, 12, 4), payee: "Épicerie fictive"); ctx.insert(t)
        t.setSplits([(-100, cat, "")])
        try ctx.save()
        var e = try XCTUnwrap(RegisterEntry.from(t, context: ctx))
        e.category = "Loisirs"
        XCTAssertEqual(try e.draft(account: main, context: ctx).splits.first?.category?.persistentModelID,
                       other.persistentModelID)
        e.category = "[Épargne fictive]"
        XCTAssertEqual(try e.draft(account: main, context: ctx).transferAccount?.persistentModelID,
                       savings.persistentModelID)
    }

    // MARK: - rebase : changements faits ailleurs pendant que la fiche est modifiée

    func simpleTransaction(status: TransactionStatus = .none) throws -> Transaction {
        let food = MacMoney.Category(name: "Alimentation"); ctx.insert(food)
        let t = Transaction(account: main, date: Day.make(2026, 12, 4), payee: "Épicerie fictive"); ctx.insert(t)
        t.setSplits([(-1_250, food, "pain")])
        t.memo = "samedi"; t.status = status
        try ctx.save()
        return t
    }

    func testRebaseKeepsFreshStatusWhenOnlyMemoEdited() throws {
        let t = try simpleTransaction()
        let original = try XCTUnwrap(RegisterEntry.from(t, context: ctx))
        var edited = original
        edited.memo = "dimanche"
        t.status = .cleared
        let fresh = try XCTUnwrap(RegisterEntry.from(t, context: ctx))
        let r = try XCTUnwrap(RegisterEntry.rebase(edited: edited, original: original, fresh: fresh))
        XCTAssertEqual(r.status, .cleared)
        XCTAssertEqual(r.memo, "dimanche")
        XCTAssertEqual(r.origin, fresh.origin)
    }

    func testRebaseTakesEditedFieldsAndKeepsOtherFreshFields() throws {
        let t = try simpleTransaction()
        let original = try XCTUnwrap(RegisterEntry.from(t, context: ctx))
        var edited = original
        edited.memo = "dimanche"
        edited.status = .cleared
        t.payee = "Épicerie renommée"; t.number = "77"
        let fresh = try XCTUnwrap(RegisterEntry.from(t, context: ctx))
        let r = try XCTUnwrap(RegisterEntry.rebase(edited: edited, original: original, fresh: fresh))
        XCTAssertEqual(r.memo, "dimanche")
        XCTAssertEqual(r.status, .cleared)
        XCTAssertEqual(r.payee, "Épicerie renommée")
        XCTAssertEqual(r.number, "77")
    }

    func testRebaseIgnoresTimeOfDayInDate() throws {
        let t = try simpleTransaction()
        let original = try XCTUnwrap(RegisterEntry.from(t, context: ctx))
        var edited = original
        edited.date = original.date.addingTimeInterval(3_600)         // même jour, autre heure : pas une modification
        t.date = Day.make(2026, 12, 6)
        let fresh = try XCTUnwrap(RegisterEntry.from(t, context: ctx))
        let r = try XCTUnwrap(RegisterEntry.rebase(edited: edited, original: original, fresh: fresh))
        XCTAssertEqual(r.date, Day.make(2026, 12, 6))
    }

    func testRebaseReturnsNilWhenFreshIsNil() throws {
        let t = try simpleTransaction()
        let original = try XCTUnwrap(RegisterEntry.from(t, context: ctx))
        var edited = original
        edited.memo = "dimanche"
        XCTAssertNil(RegisterEntry.rebase(edited: edited, original: original, fresh: nil))
    }

    func testRebaseTakesDebitAndCreditAsAPair() throws {
        let t = try simpleTransaction()
        let original = try XCTUnwrap(RegisterEntry.from(t, context: ctx))   // débit 12,50
        var edited = original
        edited.debit = ""
        edited.credit = "3,00"                                         // passe au crédit
        t.setSplits([(-2_000, t.orderedSplits.first?.category, "pain")])  // montant changé ailleurs
        let fresh = try XCTUnwrap(RegisterEntry.from(t, context: ctx))
        let r = try XCTUnwrap(RegisterEntry.rebase(edited: edited, original: original, fresh: fresh))
        XCTAssertEqual(r.debit, "")
        XCTAssertEqual(r.credit, "3,00")
        XCTAssertEqual(try r.draft(account: main, context: ctx).amountCents, 300)

        var onlyMemo = original
        onlyMemo.memo = "x"
        let r2 = try XCTUnwrap(RegisterEntry.rebase(edited: onlyMemo, original: original, fresh: fresh))
        XCTAssertEqual(r2.debit, "20,00")
        XCTAssertEqual(try r2.draft(account: main, context: ctx).amountCents, -2_000)
    }

    func testRebasedSaveKeepsReconciliationMadeElsewhere() throws {
        let t = try simpleTransaction(status: .cleared)
        let original = try XCTUnwrap(RegisterEntry.from(t, context: ctx))
        var edited = original
        edited.memo = "modifié dans la fiche"
        t.status = .reconciled                                         // rapprochement terminé pendant l'édition
        try ctx.save()

        let fresh = RegisterEntry.from(t, context: ctx)
        let r = try XCTUnwrap(RegisterEntry.rebase(edited: edited, original: original, fresh: fresh))
        try TransactionStore.update(t, with: try r.draft(account: main, context: ctx), context: ctx)
        XCTAssertEqual(t.status, .reconciled)
        XCTAssertEqual(t.memo, "modifié dans la fiche")
        XCTAssertEqual(t.orderedSplits.first?.amountCents, -1_250)
        XCTAssertEqual(t.orderedSplits.first?.category?.name, "Alimentation")
    }

    func testDiffersIgnoresTimeOfDay() throws {
        let t = try simpleTransaction()
        let original = try XCTUnwrap(RegisterEntry.from(t, context: ctx))
        var e = original
        e.date = Calendar.current.startOfDay(for: original.date)       // même jour resélectionné
        XCTAssertFalse(e.differs(from: original))
        e.date = Day.make(2026, 12, 5)
        XCTAssertTrue(e.differs(from: original))
    }

    func testAmountAndKindHelpers() {
        var e = RegisterEntry.empty()
        XCTAssertFalse(e.isIncome)
        e.setAmount("12,50", income: false)
        XCTAssertEqual(e.debit, "12,50"); XCTAssertEqual(e.credit, "")
        e.switchKind(toIncome: true)
        XCTAssertEqual(e.debit, ""); XCTAssertEqual(e.credit, "12,50")
        XCTAssertTrue(e.isIncome)
        XCTAssertEqual(e.amountText(income: true), "12,50")
        e.switchKind(toIncome: false)
        XCTAssertEqual(e.debit, "12,50"); XCTAssertEqual(e.credit, "")
    }
}
