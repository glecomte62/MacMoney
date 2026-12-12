import Foundation

enum LoanExport {
    static func plain(_ cents: Int) -> String {
        let sign = cents < 0 ? "-" : ""
        let a = cents.magnitude
        return sign + "\(a / 100)," + String(format: "%02d", Int(a % 100))
    }

    static func date(_ d: Date) -> String {
        let c = Day.calendar.dateComponents([.year, .month, .day], from: d)
        return String(format: "%02d/%02d/%04d", c.day!, c.month!, c.year!)
    }

    static func csv(_ rows: [Installment]) -> String {
        var text = "\u{FEFF}N°;Date;Mensualité;Capital;Intérêts;Assurance;Total;Capital restant dû\n"
        for r in rows {
            text += [String(r.number), date(r.date), plain(r.paymentCents), plain(r.principalCents),
                     plain(r.interestCents), plain(r.insuranceCents), plain(r.totalCents), plain(r.remainingCents)]
                .joined(separator: ";") + "\n"
        }
        return text
    }
}
