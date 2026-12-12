import Foundation

/// Comptage des espèces : coupures en centimes, total, encodage « coupure:nombre ».
enum WalletCount {
    static let notes = [50_000, 20_000, 10_000, 5_000, 2_000, 1_000, 500]
    static let coins = [200, 100, 50, 20, 10, 5, 2, 1]
    static var all: [Int] { notes + coins }

    static func total(_ counts: [Int: Int]) -> Int {
        counts.reduce(0) { $0 + $1.key * max(0, $1.value) }
    }

    /// Coupures connues, nombres positifs, de la plus grande à la plus petite.
    static func encode(_ counts: [Int: Int]) -> String {
        all.compactMap { d in (counts[d] ?? 0) > 0 ? "\(d):\(counts[d]!)" : nil }.joined(separator: ",")
    }

    static func decode(_ text: String) -> [Int: Int] {
        var out: [Int: Int] = [:]
        let known = Set(all)
        for part in text.split(separator: ",") {
            let kv = part.split(separator: ":")
            guard kv.count == 2, let d = Int(kv[0]), let n = Int(kv[1]), known.contains(d), n > 0 else { continue }
            out[d] = n
        }
        return out
    }

    /// « 500 € », « 2 € », « 0,50 € ».
    static func label(_ cents: Int) -> String {
        cents % 100 == 0 ? "\(cents / 100)" + Money.nbsp + "€" : Money.format(cents, currency: true)
    }
}
