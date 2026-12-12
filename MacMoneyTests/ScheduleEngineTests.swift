import SwiftData
import XCTest
@testable import MacMoney

@MainActor
final class ScheduleEngineTests: XCTestCase {
    var container: ModelContainer!
    var ctx: ModelContext { container.mainContext }
    var a: Account!
    var b: Account!
    var loyer: MacMoney.Category!

    override func setUp() async throws {
        container = try ModelContainer(for: Schema(SchemaModels.all), configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        a = Account(name: "Courant fictif", kind: .checking); ctx.insert(a)
        b = Account(name: "Épargne fictive", kind: .savings); ctx.insert(b)
        loyer = MacMoney.Category(name: "Loyer"); ctx.insert(loyer)
        try ctx.save()
    }

    func schedule(_ first: Date, amount: Int = -80_000, transfer: Account? = nil, count: Int? = nil) -> ScheduledTransaction {
        let s = ScheduledTransaction(account: a, payee: "Propriétaire fictif", firstDate: first); ctx.insert(s)
        s.count = count
        s.setSplits([(amount, transfer == nil ? loyer : nil, transfer, "")])
        return s
    }

    func testGenerateCreatesPlannedUntilHorizon() throws {
        let s = schedule(Day.make(2026, 11, 5))
        let n = try ScheduleEngine.generateAll(context: ctx, today: Day.make(2026, 12, 12), horizonDays: 31)
        XCTAssertEqual(n, 3)   // 5 nov., 5 déc., 5 janv.
        XCTAssertEqual(s.nextIndex, 3)
        let planned = try ScheduleEngine.planned(of: s, context: ctx)
        XCTAssertEqual(planned.map(\.date), [Day.make(2026, 11, 5), Day.make(2026, 12, 5), Day.make(2027, 1, 5)])
        XCTAssertTrue(planned.allSatisfy { $0.isPlanned && $0.amountCents == -80_000 && $0.splits.first?.category === loyer })
        XCTAssertEqual(try ScheduleEngine.generateAll(context: ctx, today: Day.make(2026, 12, 12), horizonDays: 31), 0)
        XCTAssertEqual(ScheduleEngine.nextDate(s, context: ctx), Day.make(2026, 11, 5))
    }

    func testArrivedAndValidate() throws {
        _ = schedule(Day.make(2026, 11, 5))
        try ScheduleEngine.generateAll(context: ctx, today: Day.make(2026, 12, 12), horizonDays: 31)
        let arrived = try ScheduleEngine.arrived(context: ctx, today: Day.make(2026, 12, 12))
        XCTAssertEqual(arrived.count, 2)
        XCTAssertEqual(try ScheduleEngine.validateAll(context: ctx, today: Day.make(2026, 12, 12)), 2)
        XCTAssertTrue(try ScheduleEngine.arrived(context: ctx, today: Day.make(2026, 12, 12)).isEmpty)
        XCTAssertEqual(a.transactions.filter { !$0.isPlanned }.count, 2)
    }

    func testTransferCreatesPlannedPeerListedOnce() throws {
        let s = schedule(Day.make(2026, 12, 1), amount: -20_000, transfer: b)
        try ScheduleEngine.generateAll(context: ctx, today: Day.make(2026, 12, 12), horizonDays: 0)
        XCTAssertEqual(b.transactions.count, 1)
        XCTAssertEqual(b.transactions.first?.amountCents, 20_000)
        XCTAssertEqual(b.transactions.first?.isPlanned, true)
        XCTAssertEqual(try ScheduleEngine.arrived(context: ctx, today: Day.make(2026, 12, 12)).count, 1)
        try ScheduleEngine.enterNow(s, context: ctx)
        XCTAssertEqual(b.transactions.first?.isPlanned, false)
        XCTAssertTrue(ReportSource.entries(accounts: [a, b]).isEmpty, "un virement n'est ni revenu ni dépense")
    }

    func testEnterNowAndSkipWithoutPlanned() throws {
        let s = schedule(Day.make(2027, 3, 10), count: 2)
        let t = try XCTUnwrap(ScheduleEngine.enterNow(s, context: ctx))
        XCTAssertFalse(t.isPlanned)
        XCTAssertEqual(t.date, Day.make(2027, 3, 10))
        XCTAssertEqual(s.nextIndex, 1)
        try ScheduleEngine.skip(s, context: ctx)
        XCTAssertTrue(s.isFinished)
        XCTAssertNil(ScheduleEngine.nextDate(s, context: ctx))
        XCTAssertNil(try ScheduleEngine.enterNow(s, context: ctx))
    }

    func testSkipDeletesNextPlanned() throws {
        let s = schedule(Day.make(2026, 12, 20))
        try ScheduleEngine.generateAll(context: ctx, today: Day.make(2026, 12, 12), horizonDays: 31)
        try ScheduleEngine.skip(s, context: ctx)
        XCTAssertTrue(try ScheduleEngine.planned(of: s, context: ctx).isEmpty)
        XCTAssertEqual(ScheduleEngine.nextDate(s, context: ctx), Day.make(2027, 1, 20))
    }

    func testRegenerateAfterEditAndDelete() throws {
        let s = schedule(Day.make(2026, 12, 20))
        try ScheduleEngine.generateAll(context: ctx, today: Day.make(2026, 12, 12), horizonDays: 31)
        s.setSplits([(-85_000, loyer, nil, "")])
        try ScheduleEngine.regenerate(s, context: ctx, today: Day.make(2026, 12, 12), horizonDays: 31)
        XCTAssertEqual(try ScheduleEngine.planned(of: s, context: ctx).map(\.amountCents), [-85_000])
        let manual = Transaction(account: a, date: Day.make(2026, 12, 1), payee: "Autre"); ctx.insert(manual)
        manual.setSplits([(-1_000, nil, "")])
        try ScheduleEngine.delete(s, context: ctx)
        XCTAssertEqual(try ctx.fetch(FetchDescriptor<ScheduledTransaction>()).count, 0)
        XCTAssertEqual(a.transactions.map(\.payee), ["Autre"])
    }

    func testRestartSkipsPast() throws {
        let s = schedule(Day.make(2026, 1, 15))
        try ScheduleEngine.restart(s, context: ctx, today: Day.make(2026, 12, 12), horizonDays: 31)
        XCTAssertEqual(try ScheduleEngine.planned(of: s, context: ctx).map(\.date), [Day.make(2026, 12, 15)])
        XCTAssertTrue(try ScheduleEngine.arrived(context: ctx, today: Day.make(2026, 12, 12)).isEmpty)
    }

    func testHomeUpcomingIncludesNotYetGenerated() throws {
        let s = schedule(Day.make(2026, 11, 14))
        try ScheduleEngine.generateAll(context: ctx, today: Day.make(2026, 12, 12), horizonDays: 0)   // 14 nov. seulement
        let planned = try ctx.fetch(FetchDescriptor<Transaction>()).filter(\.isPlanned)
        let r = UpcomingSchedulesCard.items(planned: planned, schedules: [s], today: Day.make(2026, 12, 12))
        XCTAssertEqual(r.arrived, 1)
        XCTAssertEqual(r.upcoming.map(\.date), [Day.make(2026, 12, 14)])
    }
}
