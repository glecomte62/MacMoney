import AppKit
import SwiftData
import XCTest
@testable import MacMoney

/// Base de démonstration entièrement fictive (captures d'écran, notice) écrite dans le dossier MM_DEMO_OUT ;
/// ignoré sinon. Noms de banques et montants inventés.
@MainActor
final class DemoDataExportTests: XCTestCase {
    /// Générateur pseudo-aléatoire reproductible.
    struct Seeded {
        var state: UInt64
        mutating func next(_ range: ClosedRange<Int>) -> Int {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return range.lowerBound + Int((state >> 33) % UInt64(range.count))
        }
    }

    func testExportDemoData() throws {
        guard let out = ProcessInfo.processInfo.environment["MM_DEMO_OUT"] else { throw XCTSkip("MM_DEMO_OUT non défini") }
        let folder = URL(fileURLWithPath: out, isDirectory: true)
        try? FileManager.default.removeItem(at: folder)
        let container = try DataLocation.openContainer(folder: folder)
        let ctx = container.mainContext
        var rnd = Seeded(state: 42)
        let today = Day.normalize(Date())
        let cal = Day.calendar
        let thisMonth = LoanOutlook.monthStart(today)

        // Groupes et comptes
        func group(_ n: String, _ o: Int) -> AccountGroup { let g = AccountGroup(name: n, order: o); ctx.insert(g); return g }
        let gComptes = group("COMPTES", 0), gEpargne = group("ÉPARGNE", 1), gCartes = group("CARTES", 2), gPrets = group("PRÊTS", 3)
        var order = 0
        func account(_ n: String, _ k: AccountKind, _ g: AccountGroup, opening: Int, symbol: String? = nil) -> Account {
            let a = Account(name: n, kind: k, group: g, order: order); order += 1
            a.openingBalanceCents = opening; a.symbolName = symbol
            ctx.insert(a); return a
        }
        let courant = account("Banque Exemple - Courant", .checking, gComptes, opening: 245_000)
        let factures = account("Banque Exemple - Factures", .checking, gComptes, opening: 120_000, symbol: "doc.text.fill")
        // Banque fictive : logo dessiné ici (lettres « BE » sur fond bleu), nom et numéro factices.
        let logo = NSImage(size: NSSize(width: 128, height: 128), flipped: false) { r in
            NSColor(red: 0.12, green: 0.35, blue: 0.62, alpha: 1).setFill()
            NSBezierPath(roundedRect: r, xRadius: 26, yRadius: 26).fill()
            let text = NSAttributedString(string: "BE", attributes: [.font: NSFont.systemFont(ofSize: 58, weight: .heavy),
                                                                    .foregroundColor: NSColor.white])
            let size = text.size()
            text.draw(at: NSPoint(x: (r.width - size.width) / 2, y: (r.height - size.height) / 2))
            return true
        }
        let logoData = logo.tiffRepresentation.flatMap { NSBitmapImageRep(data: $0)?.representation(using: .png, properties: [:]) }
        for (a, n) in [(courant, "BE00 0000 0000 0001"), (factures, "BE00 0000 0000 0002")] {
            a.bankName = "Banque Exemple"; a.number = n
        }
        courant.iconImageData = logoData; courant.symbolName = nil
        let livret = account("Livret d'épargne", .savings, gEpargne, opening: 850_000)
        let projets = account("Épargne projets", .savings, gEpargne, opening: 210_000, symbol: "airplane")
        let carte = account("Carte de crédit", .creditCard, gCartes, opening: 0)
        let immo = account("Prêt immobilier", .loan, gPrets, opening: -18_450_000, symbol: "house.fill")
        let auto = account("Prêt voiture", .loan, gPrets, opening: -1_240_000, symbol: "car.fill")

        // Catégories
        func cat(_ n: String, _ p: MacMoney.Category? = nil, _ k: CategoryKind = .expense) -> MacMoney.Category {
            let c = MacMoney.Category(name: n, parent: p, kind: k); ctx.insert(c); return c
        }
        let revenus = cat("Revenus", nil, .income)
        let salaire = cat("Salaire", revenus, .income), rembours = cat("Remboursements", revenus, .income)
        let maison = cat("Maison")
        let energie = cat("Énergie", maison), internet = cat("Internet et téléphone", maison), assur = cat("Assurances", maison)
        let vie = cat("Vie courante")
        let courses = cat("Courses et alimentation", vie), resto = cat("Restaurants", vie), sante = cat("Santé", vie), vetements = cat("Vêtements", vie)
        let transport = cat("Transport")
        let carbu = cat("Carburant", transport), entretien = cat("Entretien voiture", transport), train = cat("Train et bus", transport)
        let loisirs = cat("Loisirs")
        let sorties = cat("Sorties", loisirs), abonnements = cat("Abonnements", loisirs), voyages = cat("Voyages", loisirs)
        let credits = cat("Crédits et emprunts")
        _ = (rembours, credits)

        // Opérations : de janvier à aujourd'hui
        func op(_ a: Account, _ date: Date, _ payee: String, _ cents: Int, _ c: MacMoney.Category?, memo: String = "", status: TransactionStatus) {
            let t = Transaction(account: a, date: date, payee: payee); ctx.insert(t)
            t.memo = memo
            t.setSplits([(cents, c, "")])
            t.status = status
        }
        func transfer(_ from: Account, _ to: Account, _ date: Date, _ payee: String, _ cents: Int, status: TransactionStatus) throws {
            let d = TransactionDraft(date: date, payee: payee, number: "", method: "", memo: "", status: status,
                                     splits: [.init(amountCents: -cents, category: nil, memo: "")],
                                     transferAccount: to, countsInReports: nil)
            _ = try TransactionStore.create(d, in: from, context: ctx)
        }
        let shops = ["Supermarché du Centre", "Épicerie Bio Fictive", "Marché couvert", "Boulangerie du Coin", "Hypermarché Exemple"]
        let restos = ["Brasserie de la Gare", "Pizzeria Bella", "Café des Arts"]
        for back in stride(from: cal.component(.month, from: today) - 1, through: 0, by: -1) {
            let m = cal.date(byAdding: .month, value: -back, to: thisMonth)!
            let comps = cal.dateComponents([.year, .month], from: m)
            let y = comps.year!, mo = comps.month!
            let lastDay = back == 0 ? cal.component(.day, from: today) : (cal.range(of: .day, in: .month, for: m)?.count ?? 28)
            func d(_ day: Int) -> Date? { day <= lastDay ? Day.make(y, mo, day) : nil }
            let st: (Int) -> TransactionStatus = { day in back >= 2 ? .reconciled : (back == 1 || day < lastDay - 2 ? .cleared : .none) }
            if let x = d(1) { op(courant, x, "Employeur Exemple SA", 315_000, salaire, memo: "Salaire", status: st(1)) }
            if let x = d(2) { try transfer(courant, factures, x, "Provision factures", 165_000, status: st(2)) }
            if let x = d(3) { try transfer(courant, livret, x, "Épargne mensuelle", 30_000, status: st(3)) }
            if let x = d(5) { try transfer(factures, immo, x, "Échéance prêt immobilier", 98_000, status: st(5)) }
            if let x = d(5) { try transfer(factures, auto, x, "Échéance prêt voiture", 32_000, status: st(5)) }
            if let x = d(8) { op(factures, x, "Fournisseur d'énergie", -13_000, energie, memo: "Mensualité", status: st(8)) }
            if let x = d(10) { op(factures, x, "Opérateur télécom", -4_499, internet, status: st(10)) }
            if let x = d(12) { op(factures, x, "Assurance habitation", -3_850, assur, status: st(12)) }
            if let x = d(15) { op(courant, x, "Plateforme de streaming", -1_399, abonnements, status: st(15)) }
            for day in [4, 9, 13, 18, 22, 27] {
                if let x = d(day) { op(courant, x, shops[rnd.next(0...4)], -rnd.next(1_800...11_500), courses, status: st(day)) }
            }
            for day in [7, 21] { if let x = d(day) { op(carte, x, "Station-service", -rnd.next(5_500...7_800), carbu, status: st(day)) } }
            if let x = d(16) { op(courant, x, restos[rnd.next(0...2)], -rnd.next(2_800...7_500), resto, status: st(16)) }
            if let x = d(24) { op(courant, x, "Cinéma Le Lumière", -2_400, sorties, status: st(24)) }
            if back % 2 == 0, let x = d(19) { op(courant, x, "Pharmacie Centrale", -rnd.next(900...3_500), sante, status: st(19)) }
            if back % 3 == 1, let x = d(11) { op(courant, x, "Boutique Mode", -rnd.next(3_500...9_000), vetements, status: st(11)) }
            if back == 4, let x = d(14) { op(carte, x, "Garage Exemple", -38_900, entretien, memo: "Révision", status: st(14)) }
            if back == 3, let x = d(20) { op(projets, x, "Agence de voyages", -64_000, voyages, memo: "Vacances d'été", status: st(20)) }
            if back % 2 == 1, let x = d(26) { op(courant, x, "Société de chemins de fer", -rnd.next(1_900...4_800), train, status: st(26)) }
            if let x = d(28) { try transfer(courant, carte, x, "Remboursement carte", 14_000, status: st(28)) }
            if mo == 10, let x = d(15) { op(factures, x, "Taxe foncière", -98_000, maison, status: st(15)) }
            if mo == 3 || mo == 9, let x = d(20) { op(factures, x, "Assurance auto Exemple", -54_000, transport, status: st(20)) }
        }
        // Statut selon l'ancienneté, des deux côtés des virements : rapproché avant le mois dernier, pointé
        // ensuite, les 3 derniers jours non pointés.
        for t in try ctx.fetch(FetchDescriptor<Transaction>()) {
            let age = cal.dateComponents([.month], from: LoanOutlook.monthStart(t.date), to: thisMonth).month ?? 0
            let days = cal.dateComponents([.day], from: t.date, to: today).day ?? 0
            t.status = age >= 2 ? .reconciled : (days > 2 ? .cleared : .none)
        }
        try ctx.save()

        // Prêts : durée par nombre de mensualités et mensualités restantes
        immo.loanInstallmentCount = 300
        immo.loanFirstInstallmentMonth = Day.make(2019, 5, 1)
        immo.loanEndMonth = LoanDuration.endMonth(first: Day.make(2019, 5, 1), count: 300)
        auto.loanEndMonth = LoanDuration.endMonth(remaining: 38, today: today)

        // Échéances
        func schedule(_ a: Account, _ payee: String, _ cents: Int, _ c: MacMoney.Category?, day: Int) {
            let first = cal.date(byAdding: .month, value: 1, to: thisMonth).map { d in
                Day.make(cal.component(.year, from: d), cal.component(.month, from: d), day) }!
            let s = ScheduledTransaction(account: a, payee: payee, firstDate: first); ctx.insert(s)
            let sp = ScheduledSplit(amountCents: cents, category: c, memo: "", order: 0); ctx.insert(sp)
            sp.schedule = s
        }
        schedule(courant, "Employeur Exemple SA", 315_000, salaire, day: 1)
        schedule(courant, "Plateforme de streaming", -1_399, abonnements, day: 15)
        schedule(factures, "Opérateur télécom", -4_499, internet, day: 10)
        schedule(factures, "Assurance habitation", -3_850, assur, day: 12)

        // Charges fixes de l'année, rapprochées sur le compte des factures
        try AccountStore.assignMissingKeys(context: ctx)
        var fcOrder = 0
        func charge(_ n: String, _ cents: Int, _ match: String, _ c: MacMoney.Category?, day: Int, annual: [Int: Int]? = nil) {
            let f = FixedCharge(name: n, kind: annual == nil ? .monthly : .annual); ctx.insert(f)
            f.amountCents = cents; f.matchText = match; f.category = c; f.dueDay = day; f.order = fcOrder; fcOrder += 1
            if let annual { f.monthAmounts = annual }
        }
        charge("Prêt immobilier", 98_000, "prêt immobilier", credits, day: 5)
        charge("Prêt voiture", 32_000, "prêt voiture", credits, day: 5)
        charge("Énergie", 13_000, "énergie", energie, day: 8)
        charge("Internet et téléphone", 4_499, "télécom", internet, day: 10)
        charge("Assurance habitation", 3_850, "habitation", assur, day: 12)
        charge("Taxe foncière", 0, "taxe foncière", maison, day: 15, annual: [10: 98_000])
        charge("Assurance voiture", 0, "assurance auto", transport, day: 20, annual: [3: 54_000, 9: 54_000])
        let year = FixedChargeYear(year: cal.component(.year, from: today)); ctx.insert(year)
        year.openingCents = 120_000; year.accountKey = factures.key

        // Règles d'import
        for (i, r) in [("supermarche", "Supermarché du Centre", "Vie courante › Courses et alimentation"),
                       ("station", "Station-service", "Transport › Carburant"),
                       ("streaming", "Plateforme de streaming", "Loisirs › Abonnements")].enumerated() {
            ctx.insert(ImportRule(pattern: r.0, renameTo: r.1, categoryText: r.2, order: i))
        }
        try ctx.save()

        // Boîte « À valider » : relevé fictif avec des opérations récentes non encore au registre
        let lines = [
            ImportLine(date: today, amountCents: -4_785, payee: "SUPERMARCHE DU CENTRE 1234 VILLE", memo: "Paiement carte"),
            ImportLine(date: today, amountCents: -6_210, payee: "STATION SERVICE A12", memo: "Paiement carte"),
            ImportLine(date: today, amountCents: -1_399, payee: "STREAMING PLATFORM", memo: "Prélèvement"),
            ImportLine(date: today, amountCents: -2_350, payee: "LIBRAIRIE DU PARC", memo: "Paiement carte"),
        ]
        _ = try ImportInbox.stage(lines, into: courant, origin: .file, context: ctx, now: today)
        try ctx.save()
        // Rapport PDF du mois dernier, comme le bouton « Rapport PDF du mois… »
        let lastMonth = ReportMonth(containing: today).previous
        _ = try MonthlyReport.make(month: lastMonth, accounts: try ctx.fetch(FetchDescriptor<Account>()),
                                   categories: try ctx.fetch(FetchDescriptor<MacMoney.Category>()),
                                   theme: ResolvedTheme.make(.ledger, dark: false), storeURL: DataLocation.storeURL(in: folder), today: today)
        try "Base de démonstration fictive\n".write(to: folder.appendingPathComponent("MacMoney-reprise-faite.txt"), atomically: true, encoding: .utf8)
    }
}
