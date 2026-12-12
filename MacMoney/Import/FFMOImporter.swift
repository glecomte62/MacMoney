import Foundation
import SwiftData

/// Import de la feuille Excel FFMO (« FraisFixesMensuels ») : charges mensuelles et annuelles, montants réels des
/// mois écoulés, solde de départ et versements de l'année. Les lignes sont repérées par leurs titres.
@MainActor
enum FFMOImporter {
    static let months = ["E", "F", "G", "H", "I", "J", "K", "L", "M", "N", "O", "P"]

    struct Line: Equatable { var row: Int; var name: String; var planned: Int?; var amounts: [Int: Int] }
    struct Parsed: Equatable {
        var monthly: [Line] = []
        var annual: [Line] = []
        var opening: Int?
        var deposits: [Int: Int] = [:]
    }

    struct Report: Equatable {
        var year: Int
        var monthly = 0
        var annual = 0
        var updated = 0
        var actuals = 0
    }

    enum FFMOError: Error, LocalizedError {
        case notFFMO
        var errorDescription: String? { "Ce classeur ne ressemble pas à la feuille FFMO (blocs « Frais fixes Mensuels obligatoires » introuvables)." }
    }

    nonisolated static func message(_ r: Report) -> String {
        "FFMO \(r.year) : \(r.monthly) charge(s) mensuelle(s), \(r.annual) annuelle(s)"
            + (r.updated > 0 ? " (\(r.updated) mise(s) à jour)" : "")
            + ", \(r.actuals) montant(s) réel(s) des mois écoulés."
    }

    nonisolated static func cents(_ d: Double) -> Int { Int((d * 100).rounded()) }

    nonisolated static func parse(_ sheet: XLSXReader.Sheet) throws -> Parsed {
        var labels: [Int: String] = [:]
        for (ref, v) in sheet {
            if let (col, row) = XLSXReader.split(ref), col == "B", let t = v.text { labels[row] = t }
        }
        func row(containing words: String, after start: Int = 0) -> Int? {
            labels.filter { $0.key > start && ImportPipeline.normalize($0.value).contains(words) }.map(\.key).min()
        }
        guard let mStart = row(containing: "frais fixes mensuels obligatoires"),
              let mEnd = row(containing: "total frais fixes mensuels", after: mStart) else { throw FFMOError.notFFMO }
        let aStart = row(containing: "frais obligatoires durant", after: mEnd)
        let aEnd = aStart.flatMap { row(containing: "moyenne frais annuels", after: $0) }
        func amount(_ col: String, _ r: Int) -> Int? { sheet["\(col)\(r)"]?.number.map(cents) }
        func amounts(_ r: Int) -> [Int: Int] {
            var out: [Int: Int] = [:]
            for (i, col) in months.enumerated() { if let v = amount(col, r) { out[i + 1] = v } }
            return out
        }
        var p = Parsed()
        for r in (mStart + 1)..<mEnd {
            guard let name = labels[r]?.trimmingCharacters(in: .whitespaces), !name.isEmpty else { continue }
            p.monthly.append(Line(row: r, name: name, planned: amount("D", r), amounts: amounts(r)))
        }
        if let aStart, let aEnd {
            for r in (aStart + 1)..<aEnd {
                guard let name = labels[r]?.trimmingCharacters(in: .whitespaces), !name.isEmpty else { continue }
                p.annual.append(Line(row: r, name: name, planned: nil, amounts: amounts(r).filter { $0.value != 0 }))
            }
        }
        if let r = row(containing: "montant sur compte debut mois") { p.opening = amount("E", r) }
        if let r = row(containing: "mettre mensuellement sur compte") { p.deposits = amounts(r) }
        return p
    }

    /// Année : celle du nom du fichier (« _2026 »), sinon celle d'aujourd'hui.
    nonisolated static func year(fileName: String, today: Date) -> Int {
        if let r = fileName.range(of: #"20\d\d"#, options: .regularExpression), let y = Int(fileName[r]) { return y }
        return Day.calendar.component(.year, from: today)
    }

    /// Crée ou met à jour (même intitulé, même type) les charges, puis les montants réels des mois écoulés et les
    /// réglages de l'année. Enregistre ; annule tout en cas d'erreur.
    static func run(source: URL, context: ModelContext, today: Date = Date()) throws -> Report {
        let sheets = try XLSXReader.read(source)
        guard let sheet = sheets["FraisFixesMensuels"] ?? (sheets.count == 1 ? sheets.values.first : nil) else { throw FFMOError.notFFMO }
        let parsed = try parse(sheet)
        let year = year(fileName: source.lastPathComponent, today: today)
        let now = ReportMonth(containing: today)
        let lastElapsed: Int = year < now.year ? 12 : (year == now.year ? now.month - 1 : 0)
        var report = Report(year: year)
        do {
            let existing = try context.fetch(FetchDescriptor<FixedCharge>())
            func charge(_ line: Line, kind: FixedChargeKind, order: Int) -> FixedCharge {
                let id = "ffmo:\(kind.rawValue):\(CategoryPath.key(line.name))"
                if let c = existing.first(where: { $0.sourceID == id }) { report.updated += 1; return c }
                let c = FixedCharge(name: line.name, kind: kind)
                context.insert(c)
                c.sourceID = id
                c.order = order
                return c
            }
            func setActual(_ c: FixedCharge, month: Int, cents: Int) {
                let m = c.months.first { $0.year == year && $0.month == month } ?? {
                    let n = FixedChargeMonth(charge: c, year: year, month: month)
                    context.insert(n)
                    return n
                }()
                m.actualCents = cents
                m.notDue = false
                report.actuals += 1
            }
            for (i, line) in parsed.monthly.enumerated() {
                let c = charge(line, kind: .monthly, order: i)
                c.amountCents = line.planned ?? 0
                report.monthly += 1
                for month in 1...max(lastElapsed, 1) where month <= lastElapsed {
                    if let v = line.amounts[month] { setActual(c, month: month, cents: v) }
                }
            }
            for (i, line) in parsed.annual.enumerated() {
                let c = charge(line, kind: .annual, order: i)
                c.monthAmounts = line.amounts
                if line.amounts.isEmpty { c.active = false }
                report.annual += 1
                for (month, v) in line.amounts where month <= lastElapsed { setActual(c, month: month, cents: v) }
            }
            let setup = try FixedChargeSource.setup(year: year, context: context, create: true)!
            if let opening = parsed.opening { setup.openingCents = opening }
            setup.deposits = parsed.deposits
            try context.save()
            return report
        } catch {
            context.rollback()
            throw error
        }
    }
}
