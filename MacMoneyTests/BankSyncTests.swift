import SwiftData
import XCTest
@testable import MacMoney

@MainActor
final class BankSyncTests: XCTestCase {
    typealias T = EnableBankingClient.Transaction

    func tx(_ ref: String?, _ amount: String, _ ind: String, _ date: String, creditor: String? = nil, debtor: String? = nil,
            remittance: [String]? = nil, status: String = "BOOK") -> T {
        T(entry_reference: ref, transaction_id: nil, transaction_amount: .init(amount: amount, currency: "EUR"), credit_debit_indicator: ind,
          status: status, booking_date: date, value_date: nil, transaction_date: nil,
          creditor: creditor.map { .init(name: $0) }, debtor: debtor.map { .init(name: $0) }, remittance_information: remittance, note: nil)
    }

    func testLinesSignPayeeAndReference() {
        let lines = BankStatement.lines([
            tx("R1", "84.20", "DBIT", "2026-12-01", creditor: "Épicerie fictive", remittance: ["Achat carte 1234"]),
            tx("R2", "2450.00", "CRDT", "2026-12-02", debtor: "Employeur fictif"),
            tx(nil, "10", "DBIT", "2026-12-03", remittance: ["Frais fictifs", "décembre"]),
            tx("R4", "5", "DBIT", "2026-12-04", creditor: "En attente", status: "PDNG"),
        ])
        XCTAssertEqual(lines.count, 4)
        XCTAssertTrue(lines[3].isPending); XCTAssertNil(lines[3].reference, "référence provisoire ignorée")
        XCTAssertFalse(lines[0].isPending)
        XCTAssertEqual(BankStatement.lines([tx("R5", "5", "DBIT", "2026-12-04", status: "CNCL")]).count, 0)
        XCTAssertEqual(BankStatement.lines([tx("R6", "5", "DBIT", "2026-12-04", status: "HOLD")]).first?.isPending, true)
        XCTAssertEqual(BankStatement.summary([tx("R1", "1", "DBIT", "2026-12-01"), tx("R2", "1", "DBIT", "2026-12-03", status: "HOLD")]),
                       "reçu 2 (BOOK 1, HOLD 1), la plus récente du 03/12/26")
        XCTAssertEqual(BankStatement.summary([]), "la banque n'a envoyé aucune opération")
        XCTAssertEqual(lines[0], ImportLine(date: Day.make(2026, 12, 1), amountCents: -8_420, payee: "Épicerie fictive", memo: "Achat carte 1234", reference: "eb:R1"))
        XCTAssertEqual(lines[1].amountCents, 245_000); XCTAssertEqual(lines[1].payee, "Employeur fictif")
        XCTAssertEqual(lines[2].payee, "Frais fictifs"); XCTAssertEqual(lines[2].memo, "décembre"); XCTAssertNil(lines[2].reference)
    }

    func testBalanceAndConsent() {
        let b: [EnableBankingClient.Balance] = [.init(balance_amount: .init(amount: "10.00"), balance_type: "ITAV"),
                                                .init(balance_amount: .init(amount: "12.34"), balance_type: "CLBD")]
        XCTAssertEqual(BankStatement.balance(b), 1_234)
        let ordered = BankStatement.ordered(b + [.init(balance_amount: .init(amount: "9.00"), balance_type: "XPCD"),
                                                  .init(balance_amount: .init(amount: "1.00"), balance_type: "CLBD")])
        XCTAssertEqual(ordered.map(\.type), ["CLBD", "ITAV", "XPCD"], "comptable d'abord, un seul par type")
        XCTAssertEqual(BankStatement.decode(BankStatement.encode(ordered)), ordered)
        XCTAssertEqual(BankStatement.encode(ordered), "CLBD=1234;ITAV=1000;XPCD=900")
        XCTAssertEqual(BankStatement.label("ITAV"), "disponible du jour")
        XCTAssertEqual(BankStatement.decode("xx;CLBD=abc;ITAV=-5"), [.init(type: "ITAV", cents: -5)])
        XCTAssertEqual(BankStatement.date("2027-06-10T10:00:00.000000+00:00").map { Calendar(identifier: .gregorian).component(.year, from: $0) }, 2027)
        let link = BankLink(account: nil, aspspName: "KBC", country: "BE", sessionID: "S", accountUID: "U")
        let today = Day.make(2026, 12, 12)
        link.validUntil = Day.make(2027, 6, 1)
        XCTAssertEqual(BankSync.consent(link, today: today), .ok)
        link.validUntil = Day.make(2026, 12, 20)
        XCTAssertEqual(BankSync.consent(link, today: today), .expiresSoon(days: 8))
        link.validUntil = Day.make(2026, 12, 1)
        XCTAssertEqual(BankSync.consent(link, today: today), .expired)
    }

    func testLinkThenSyncStagesIntoInboxAndHandlesExpiry() async throws {
        let container = try ModelContainer(for: Schema(SchemaModels.all), configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let ctx = container.mainContext
        let a = Account(name: "Courant fictif", kind: .checking); ctx.insert(a)
        try ctx.save()
        let session = EnableBankingClient.Session(session_id: "S1", accounts: [.init(uid: "U1", account_id: .init(iban: "BE00"), name: "Compte", currency: "EUR"),
                                                                                .init(uid: "U2", account_id: nil, name: "Autre", currency: "EUR")],
                                                  access: .init(valid_until: "2027-06-10T10:00:00+00:00"))
        XCTAssertEqual(try BankSync.link(session: session, choices: ["U1": a], aspsp: .init(name: "KBC", country: "BE"), context: ctx), 1)
        let link = try XCTUnwrap(try ctx.fetch(FetchDescriptor<BankLink>()).first)
        XCTAssertEqual(link.label, "Compte · BE00")

        final class Box: @unchecked Sendable { var status = 200 }
        let box = Box()
        let txs = #"{"transactions":[{"entry_reference":"R1","transaction_amount":{"amount":"84.20","currency":"EUR"},"credit_debit_indicator":"DBIT","status":"BOOK","booking_date":"2026-12-01","creditor":{"name":"Épicerie fictive"}}],"continuation_key":null}"#
        let key = try BankJWT.privateKey(pem: BankJWTTests.testKey().pem8)
        let client = EnableBankingClient(applicationID: "app", key: key, transport: { r in
            let body = box.status != 200 ? #"{"message":"expired","error":"EXPIRED_SESSION"}"# :
                (r.url!.path.hasSuffix("balances") ? #"{"balances":[{"balance_amount":{"amount":"915.80","currency":"EUR"},"balance_type":"CLBD"}]}"# : txs)
            return (Data(body.utf8), HTTPURLResponse(url: r.url!, statusCode: box.status, httpVersion: nil, headerFields: nil)!)
        })
        let today = Day.make(2026, 12, 12)
        let first = await BankSync.sync(link, client: client, context: ctx, today: today)
        XCTAssertEqual(first.added, 1); XCTAssertNil(first.error)
        XCTAssertEqual(a.pendingTransactions.first?.origin, .bank)
        XCTAssertEqual(link.bankBalanceCents, 91_580)
        XCTAssertEqual(link.bankBalances, "CLBD=91580")
        XCTAssertEqual(link.lastSync, today)
        let again = await BankSync.sync(link, client: client, context: ctx, today: today)
        XCTAssertEqual(again.added, 0, "même référence : déjà connue")
        box.status = 401
        let expired = await BankSync.sync(link, client: client, context: ctx, today: today)
        XCTAssertNotNil(expired.error)
        XCTAssertTrue(link.needsReconnect)
        XCTAssertEqual(BankSync.consent(link, today: today), .expired)
        XCTAssertTrue(BankSync.message([expired]).contains("Courant fictif"))
    }
}
