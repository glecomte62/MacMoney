import Foundation

/// Taux de référence de la Banque centrale européenne (un par jour ouvré, publié vers 16 h), via le service gratuit
/// Frankfurter. Seules la date et la devise sont envoyées. Un jour sans cotation (week-end, jour férié) renvoie le
/// dernier taux publié avant : `date` dit lequel.
enum ExchangeRates {
    struct Rate: Equatable {
        /// 1 € = x devise, × 10⁶.
        var rateMicros: Int
        /// Jour de cotation réellement utilisé.
        var date: Date
    }

    enum RateError: Error, LocalizedError {
        case unreadable, http(Int)
        var errorDescription: String? {
            switch self {
            case .unreadable: "Réponse du service des taux illisible."
            case .http(let code): "Service des taux indisponible (erreur \(code))."
            }
        }
    }

    static func url(date: Date, currency: String) -> URL {
        let c = Day.calendar.dateComponents([.year, .month, .day], from: date)
        let day = String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
        return URL(string: "https://api.frankfurter.dev/v1/\(day)?base=EUR&symbols=\(currency)")!
    }

    static func parse(_ data: Data, currency: String) throws -> Rate {
        struct Response: Decodable { var date: String; var rates: [String: Double] }
        guard let r = try? JSONDecoder().decode(Response.self, from: data), let value = r.rates[currency], value > 0,
              let day = Day.parseISO(r.date) else { throw RateError.unreadable }
        return Rate(rateMicros: Int((value * 1e6).rounded()), date: day)
    }

    static func fetch(date: Date, currency: String) async throws -> Rate {
        var request = URLRequest(url: url(date: date, currency: currency))
        request.timeoutInterval = 15
        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, http.statusCode != 200 { throw RateError.http(http.statusCode) }
        return try parse(data, currency: currency)
    }
}
