import Foundation
import Security

/// Client de l'API Enable Banking (https://api.enablebanking.com). Le transport est injectable pour les tests.
struct EnableBankingClient {
    typealias Transport = (URLRequest) async throws -> (Data, HTTPURLResponse)

    static let base = URL(string: "https://api.enablebanking.com")!

    var applicationID: String
    var key: SecKey
    var transport: Transport = EnableBankingClient.network
    var now: () -> Date = Date.init

    static func network(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw APIError.network("réponse inattendue") }
        return (data, http)
    }

    // MARK: - Erreurs

    enum APIError: Error, LocalizedError, Equatable {
        case http(status: Int, code: String?, message: String)
        case network(String)
        case decoding

        var isExpiredSession: Bool { if case .http(let s, let c, _) = self { c == "EXPIRED_SESSION" || s == 401 && c == nil } else { false } }
        var isRateLimited: Bool { if case .http(let s, _, _) = self { s == 429 } else { false } }

        var errorDescription: String? {
            switch self {
            case .http(let status, let code, let message):
                switch code {
                case "EXPIRED_SESSION": return "L'autorisation de la banque a expiré : reconnectez le compte."
                case "ASPSP_RATE_LIMIT_EXCEEDED": return "La banque limite le nombre de consultations par jour ; réessayez plus tard."
                case "ASPSP_ERROR": return "La banque ne répond pas correctement pour l'instant ; réessayez plus tard."
                default: return "Enable Banking (\(status)\(code.map { ", \($0)" } ?? "")) : \(message)"
                }
            case .network(let m): return "Connexion impossible : \(m)"
            case .decoding: return "Réponse d'Enable Banking illisible."
            }
        }
    }

    private struct ErrorBody: Decodable { var message: String?; var error: String?; var code: Int? }

    // MARK: - Modèles

    struct Application: Decodable, Equatable {
        var name: String?
        var environment: String?
        var active: Bool?
        var redirect_urls: [String]?
    }

    struct ASPSP: Decodable, Equatable, Hashable, Identifiable {
        var name: String
        var country: String
        var logo: String?
        var maximum_consent_validity: Int?
        var psu_types: [String]?
        var id: String { "\(country)/\(name)" }
    }

    struct AccountID: Decodable, Equatable { var iban: String? }
    struct SessionAccount: Decodable, Equatable, Identifiable {
        var uid: String
        var account_id: AccountID?
        var name: String?
        var currency: String?
        var product: String?
        var id: String { uid }
        var label: String {
            [name ?? product, account_id?.iban].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
        }
    }
    struct Access: Decodable, Equatable { var valid_until: String? }
    struct Session: Decodable, Equatable {
        var session_id: String
        var accounts: [SessionAccount]
        var access: Access?
    }

    struct Amount: Decodable, Equatable { var amount: String; var currency: String? }
    struct Party: Decodable, Equatable { var name: String? }
    struct Transaction: Decodable, Equatable {
        var entry_reference: String?
        var transaction_id: String?
        var transaction_amount: Amount
        var credit_debit_indicator: String?
        var status: String?
        var booking_date: String?
        var value_date: String?
        var transaction_date: String?
        var creditor: Party?
        var debtor: Party?
        var remittance_information: [String]?
        var note: String?
    }
    private struct TransactionsPage: Decodable { var transactions: [Transaction]; var continuation_key: String? }

    struct Balance: Decodable, Equatable { var balance_amount: Amount; var balance_type: String?; var name: String? }
    private struct Balances: Decodable { var balances: [Balance] }
    private struct ASPSPs: Decodable { var aspsps: [ASPSP] }
    private struct AuthResponse: Decodable { var url: String }

    // MARK: - Appels

    private func request(_ method: String, _ path: String, query: [URLQueryItem] = [], body: [String: Any]? = nil) async throws -> Data {
        var components = URLComponents(url: Self.base.appendingPathComponent(path), resolvingAgainstBaseURL: false)!
        if !query.isEmpty { components.queryItems = query }
        var r = URLRequest(url: components.url!, timeoutInterval: 30)
        r.httpMethod = method
        r.setValue("Bearer \(try BankJWT.token(applicationID: applicationID, key: key, now: now()))", forHTTPHeaderField: "Authorization")
        r.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body {
            r.setValue("application/json", forHTTPHeaderField: "Content-Type")
            r.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let data: Data, response: HTTPURLResponse
        do { (data, response) = try await transport(r) } catch let e as APIError { throw e } catch { throw APIError.network(error.localizedDescription) }
        guard (200..<300).contains(response.statusCode) else {
            let e = try? JSONDecoder().decode(ErrorBody.self, from: data)
            throw APIError.http(status: response.statusCode, code: e?.error, message: e?.message ?? HTTPURLResponse.localizedString(forStatusCode: response.statusCode))
        }
        return data
    }

    private func decode<T: Decodable>(_ type: T.Type, _ data: Data) throws -> T {
        do { return try JSONDecoder().decode(type, from: data) } catch { throw APIError.decoding }
    }

    func application() async throws -> Application { try decode(Application.self, try await request("GET", "application")) }

    func aspsps(country: String) async throws -> [ASPSP] {
        try decode(ASPSPs.self, try await request("GET", "aspsps", query: [.init(name: "country", value: country), .init(name: "psu_type", value: "personal")])).aspsps
    }

    /// Adresse d'autorisation à ouvrir dans le navigateur.
    func startAuthorization(aspsp: ASPSP, validUntil: Date, redirectURL: String, state: String) async throws -> URL {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let body: [String: Any] = ["access": ["valid_until": f.string(from: validUntil)],
                                   "aspsp": ["name": aspsp.name, "country": aspsp.country],
                                   "state": state, "redirect_url": redirectURL, "psu_type": "personal", "language": "fr"]
        let r = try decode(AuthResponse.self, try await request("POST", "auth", body: body))
        guard let url = URL(string: r.url) else { throw APIError.decoding }
        return url
    }

    func createSession(code: String) async throws -> Session {
        try decode(Session.self, try await request("POST", "sessions", body: ["code": code]))
    }

    func deleteSession(_ id: String) async throws { _ = try await request("DELETE", "sessions/\(id)") }

    func balances(account uid: String) async throws -> [Balance] {
        try decode(Balances.self, try await request("GET", "accounts/\(uid)/balances")).balances
    }

    /// Toutes les pages d'opérations depuis `from` (date incluse).
    func transactions(account uid: String, from: Date, longest: Bool) async throws -> [Transaction] {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian); f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC"); f.dateFormat = "yyyy-MM-dd"
        var out: [Transaction] = []
        var key: String?
        var pages = 0
        repeat {
            var q: [URLQueryItem] = [.init(name: "date_from", value: f.string(from: from)), .init(name: "strategy", value: longest ? "longest" : "default")]
            if let key { q.append(.init(name: "continuation_key", value: key)) }
            let page = try decode(TransactionsPage.self, try await request("GET", "accounts/\(uid)/transactions", query: q))
            out += page.transactions
            key = page.continuation_key
            pages += 1
        } while key != nil && pages < 100
        return out
    }

    /// Code (ou erreur) dans l'adresse de retour du navigateur, collée ou reçue par le schéma de l'app.
    static func callback(_ text: String) -> (code: String?, state: String?, error: String?) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let items = URLComponents(string: trimmed)?.queryItems else { return (nil, nil, nil) }
        func v(_ n: String) -> String? { items.first { $0.name == n }?.value.flatMap { $0.isEmpty ? nil : $0 } }
        return (v("code"), v("state"), v("error_description") ?? v("error"))
    }
}
