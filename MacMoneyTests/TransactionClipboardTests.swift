import AppKit
import SwiftUI
import SwiftData
import XCTest
@testable import MacMoney

@MainActor
final class TransactionClipboardTests: XCTestCase {
    var ctx: ModelContext!
    var board: NSPasteboard!

    override func setUp() async throws {
        let container = try ModelContainer(for: Schema(SchemaModels.all),
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        ctx = ModelContext(container)
        board = NSPasteboard(name: NSPasteboard.Name("mm-test-\(UUID().uuidString)"))
    }

    override func tearDown() async throws { board.releaseGlobally() }

    func testCopyPasteSplitTransactionThenEditIt() throws {
        let a = Account(name: "Courant fictif", kind: .checking); ctx.insert(a)
        let b = Account(name: "Autre fictif", kind: .checking); ctx.insert(b)
        let food = MacMoney.Category(name: "Alimentation"); ctx.insert(food)
        let home = MacMoney.Category(name: "Maison"); ctx.insert(home)
        let t = Transaction(account: a, date: Day.make(2026, 12, 2), payee: "Magasin fictif"); ctx.insert(t)
        t.setSplits([(-1_000, food, "pain"), (-2_500, home, "ampoule")])
        t.status = .reconciled
        try ctx.save()

        let text = TransactionClipboard.copy(t, context: ctx, pasteboard: board)
        XCTAssertEqual(board.string(forType: .string), text)
        XCTAssertTrue(text.contains("Magasin fictif"))
        let copied = try XCTUnwrap(TransactionClipboard.pending(pasteboard: board))
        let pasted = try TransactionClipboard.paste(copied, into: b, date: Day.make(2026, 12, 15), context: ctx)
        XCTAssertNotEqual(pasted.uid, t.uid)
        XCTAssertEqual(pasted.account?.name, "Autre fictif")
        XCTAssertEqual(pasted.date, Day.make(2026, 12, 15), "Coller : date du jour")
        XCTAssertEqual(try TransactionClipboard.paste(copied, into: b, date: nil, context: ctx).date, Day.make(2026, 12, 2),
                       "Dupliquer : même date")
        XCTAssertEqual(try TransactionClipboard.paste(copied, into: b, context: ctx).date, Day.normalize(Date()))
        XCTAssertEqual(pasted.status, TransactionStatus.none)
        XCTAssertEqual(pasted.orderedSplits.map(\.amountCents), [-1_000, -2_500])
        XCTAssertEqual(pasted.orderedSplits.map { $0.category?.name }, ["Alimentation", "Maison"])
        XCTAssertEqual(pasted.orderedSplits.map(\.memo), ["pain", "ampoule"])

        // La copie se modifie ensuite comme toute opération (date, ventilations) sans toucher l'original.
        var d = TransactionStore.draft(from: pasted, context: ctx)
        d.date = Day.make(2026, 12, 20)
        d.splits = [.init(amountCents: -3_500, category: food, memo: "")]
        try TransactionStore.update(pasted, with: d, context: ctx)
        XCTAssertEqual(pasted.date, Day.make(2026, 12, 20))
        XCTAssertEqual(t.date, Day.make(2026, 12, 2))
        XCTAssertEqual(t.orderedSplits.count, 2)

        // Presse-papiers changé ailleurs : plus rien à coller.
        board.clearContents(); board.setString("autre chose", forType: .string)
        XCTAssertNil(TransactionClipboard.pending(pasteboard: board))
    }

    func testTransferPastedInOtherSideIsReversed() throws {
        let a = Account(name: "Courant fictif", kind: .checking); ctx.insert(a)
        let s = Account(name: "Épargne fictive", kind: .savings); ctx.insert(s)
        let d = TransactionDraft(date: Day.make(2026, 12, 3), payee: "Mise de côté", number: "", method: "", memo: "",
                                 status: .cleared, splits: [.init(amountCents: -5_000, category: nil, memo: "")],
                                 transferAccount: s, countsInReports: false)
        let t = try TransactionStore.create(d, in: a, context: ctx)
        TransactionClipboard.copy(t, context: ctx, pasteboard: board)
        let copied = try XCTUnwrap(TransactionClipboard.pending(pasteboard: board))

        let same = try TransactionClipboard.paste(copied, into: a, context: ctx)       // duplication
        XCTAssertEqual(same.amountCents, -5_000)
        XCTAssertEqual(try TransactionStore.peer(of: same, context: ctx)?.account?.name, "Épargne fictive")
        XCTAssertEqual(same.countsInReports, false)

        let other = try TransactionClipboard.paste(copied, into: s, context: ctx)      // collé côté épargne
        XCTAssertEqual(other.amountCents, 5_000)
        XCTAssertEqual(try TransactionStore.peer(of: other, context: ctx)?.account?.name, "Courant fictif")
    }

    /// ⌘C / ⌘V du menu Édition : vers le registre seulement quand son tableau a le focus.
    func testEditMenuRouting() {
        XCTAssertTrue(EditRouting.targetsRegister(firstResponder: NSTableView(), registerShown: true))
        XCTAssertFalse(EditRouting.targetsRegister(firstResponder: NSTextView(), registerShown: true))
        XCTAssertFalse(EditRouting.targetsRegister(firstResponder: NSTableView(), registerShown: false))
        XCTAssertFalse(EditRouting.targetsRegister(firstResponder: nil, registerShown: true))
    }
}
