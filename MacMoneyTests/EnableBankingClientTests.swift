import XCTest
@testable import MacMoney

/// Réponses fictives : aucun appel réseau.
final class EnableBankingClientTests: XCTestCase {
    final class Recorder: @unchecked Sendable { var requests: [URLRequest] = [] }

    func client(_ routes: [String: (Int, String)], recorder: Recorder) throws -> EnableBankingClient {
        let key = try BankJWT.privateKey(pem: BankJWTTests.testKey().pem8)
        return EnableBankingClient(applicationID: "app-fictive", key: key, transport: { r in
            recorder.requests.append(r)
            let path = r.url!.path + (r.url!.query.map { "?" + $0 } ?? "")
            let match = routes.filter { path.hasPrefix($0.key) }.max { $0.key.count < $1.key.count } ?? (key: "", value: (404, #"{"message":"inconnu"}"#))
            return (Data(match.value.1.utf8), HTTPURLResponse(url: r.url!, statusCode: match.value.0, httpVersion: nil, headerFields: nil)!)
        })
    }

    func testAuthorizationRequestAndBearer() async throws {
        let rec = Recorder()
        let c = try client(["/auth": (200, #"{"url":"https://banque.example/autoriser?x=1","authorization_id":"a"}"#)], recorder: rec)
        let url = try await c.startAuthorization(aspsp: .init(name: "KBC", country: "BE"), validUntil: Date(timeIntervalSince1970: 1_800_000_000),
                                                 redirectURL: "macmoney://enablebanking", state: "etat-1")
        XCTAssertEqual(url.host, "banque.example")
        let r = try XCTUnwrap(rec.requests.first)
        XCTAssertEqual(r.httpMethod, "POST")
        XCTAssertTrue(r.value(forHTTPHeaderField: "Authorization")?.hasPrefix("Bearer ") == true)
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(r.httpBody)) as? [String: Any])
        XCTAssertEqual((body["aspsp"] as? [String: String])?["name"], "KBC")
        XCTAssertEqual(body["redirect_url"] as? String, "macmoney://enablebanking")
        XCTAssertEqual(body["psu_type"] as? String, "personal")
        XCTAssertTrue(((body["access"] as? [String: String])?["valid_until"])?.hasPrefix("2027-01-15T") == true)
    }

    func testSessionAccountsAndPaginatedTransactions() async throws {
        let rec = Recorder()
        let page2 = #"{"transactions":[{"entry_reference":"R2","transaction_amount":{"amount":"12.50","currency":"EUR"},"credit_debit_indicator":"CRDT","status":"BOOK","booking_date":"2026-12-02","debtor":{"name":"Employeur fictif"}}],"continuation_key":null}"#
        let page1 = #"{"transactions":[{"entry_reference":"R1","transaction_amount":{"amount":"84.20","currency":"EUR"},"credit_debit_indicator":"DBIT","status":"BOOK","booking_date":"2026-12-01","creditor":{"name":"Épicerie fictive"},"remittance_information":["Achat carte"]}],"continuation_key":"K2"}"#
        let c = try client([
            "/sessions": (200, #"{"session_id":"S1","accounts":[{"uid":"U1","account_id":{"iban":"BE00 0000"},"name":"Compte fictif","currency":"EUR"}],"access":{"valid_until":"2027-06-10T10:00:00+00:00"}}"#),
            "/accounts/U1/transactions?date_from=2026-11-01&strategy=default&continuation_key=K2": (200, page2),
            "/accounts/U1/transactions": (200, page1),
        ], recorder: rec)
        let s = try await c.createSession(code: "C0DE")
        XCTAssertEqual(s.accounts.first?.label, "Compte fictif · BE00 0000")
        let from = Day.make(2026, 11, 1)
        let t = try await c.transactions(account: "U1", from: from, longest: false)
        XCTAssertEqual(t.map(\.entry_reference), ["R1", "R2"])
        XCTAssertEqual(rec.requests.count, 3)
    }

    func testErrorsAreMapped() async throws {
        let rec = Recorder()
        let c = try client(["/accounts/U1/balances": (401, #"{"message":"Session expired","error":"EXPIRED_SESSION","code":401}"#)], recorder: rec)
        do {
            _ = try await c.balances(account: "U1")
            XCTFail("erreur attendue")
        } catch let e as EnableBankingClient.APIError {
            XCTAssertTrue(e.isExpiredSession)
            XCTAssertTrue(e.localizedDescription.contains("reconnectez"))
        }
    }

    func testCallbackParsing() {
        let ok = EnableBankingClient.callback("https://localhost/macmoney?state=abc&code=XYZ")
        XCTAssertEqual(ok.code, "XYZ"); XCTAssertEqual(ok.state, "abc"); XCTAssertNil(ok.error)
        let ko = EnableBankingClient.callback("macmoney://enablebanking?error=access_denied&error_description=Refus%C3%A9&state=abc")
        XCTAssertNil(ko.code); XCTAssertEqual(ko.error, "Refusé")
        XCTAssertNil(EnableBankingClient.callback("pas une adresse").code)
    }
}
