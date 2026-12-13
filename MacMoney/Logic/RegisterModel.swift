import Foundation
import Observation
import SwiftData

struct RegisterRowData: Identifiable, Equatable {
    var id: UUID
    var date: Date
    var number: String
    var payee: String
    var category: String
    var memo: String
    var amountCents: Int
    var status: TransactionStatus
    /// Solde réel (sans les échéances) ; `projectedBalanceCents` les compte (affiché quand elles sont visibles).
    var balanceCents: Int
    var isPlanned: Bool
    var projectedBalanceCents = 0
    var valueDate: Date? = nil
    /// Rang dans l'ordre du livre (date, ordre du jour) : tri par défaut du registre.
    var order: Int = 0
    /// Icône de la colonne Catégorie (nil : pas de catégorie) et sa couleur (nil : couleur du thème).
    var categorySymbol: String? = nil
    var categoryColorHex: UInt32? = nil
}

@MainActor @Observable
final class RegisterModel {
    private(set) var rows: [RegisterRowData] = []
    private(set) var byID: [UUID: Transaction] = [:]
    private(set) var summary = Ledger.Summary(final: 0, today: 0, cleared: 0, unclearedCount: 0)
    /// Incrémenté à chaque rechargement : la fiche du bas s'en sert pour relire une opération modifiée ailleurs.
    private(set) var revision = 0

    func reload(account: Account, context: ModelContext, today: Date = Date()) {
        let txs = account.transactions
        let entries = txs.map(\.ledgerEntry)
        let balances = Ledger.runningBalances(opening: account.openingBalanceCents, entries: entries, includePlanned: false)
        let projected = Ledger.runningBalances(opening: account.openingBalanceCents, entries: entries)
        let lookup = Dictionary(txs.map { ($0.uid, $0) }, uniquingKeysWith: { a, _ in a })
        // Un seul chargement, limité aux groupes de virement de ce compte, pour trouver l'autre côté.
        let groupIDs = Set(txs.compactMap(\.transferGroupID))
        var peers: [UUID: [Transaction]] = [:]
        if !groupIDs.isEmpty {
            let ids = Array(groupIDs)
            let d = FetchDescriptor<Transaction>(predicate: #Predicate { t in
                t.transferGroupID != nil && ids.contains(t.transferGroupID!)
            })
            for t in (try? context.fetch(d)) ?? [] {
                if let g = t.transferGroupID { peers[g, default: []].append(t) }
            }
        }
        rows = Ledger.sorted(entries).enumerated().compactMap { i, e in
            guard let t = lookup[e.id] else { return nil }
            let icon = Self.categoryIcon(t, peers: peers)
            return RegisterRowData(id: t.uid, date: t.date, number: t.number.isEmpty ? t.method : t.number,
                                   payee: t.payee, category: Self.categoryLabel(t, peers: peers), memo: t.memo,
                                   amountCents: t.amountCents, status: t.status,
                                   balanceCents: balances[t.uid] ?? 0, isPlanned: t.isPlanned,
                                   projectedBalanceCents: projected[t.uid] ?? 0,
                                   valueDate: t.valueDate, order: i,
                                   categorySymbol: icon.symbol, categoryColorHex: icon.colorHex)
        }
        byID = lookup
        summary = Ledger.summary(opening: account.openingBalanceCents, entries: entries, today: today)
        revision += 1
    }

    /// « [Compte] » pour un virement (opération liée, ou ventilation unique dont l'autre côté est connu),
    /// « — Ventilée (n) — » pour plusieurs ventilations, sinon la catégorie.
    static func categoryLabel(_ t: Transaction, peers: [UUID: [Transaction]]) -> String {
        if let g = t.transferGroupID, let peer = peers[g]?.first(where: { $0.uid != t.uid }) {
            return "[\(peer.account?.name ?? "?")]"
        }
        let splits = t.orderedSplits
        if splits.count > 1 { return "— Ventilée (\(splits.count)) —" }
        if let other = splits.first?.transferAccount { return "[\(other.name)]" }
        return splits.first?.category?.path ?? ""
    }

    /// Même règle que `categoryLabel` : virement, ventilée, catégorie, ou rien.
    static func categoryIcon(_ t: Transaction, peers: [UUID: [Transaction]]) -> (symbol: String?, colorHex: UInt32?) {
        if let g = t.transferGroupID, peers[g]?.contains(where: { $0.uid != t.uid }) == true {
            return ("arrow.left.arrow.right", nil)
        }
        let splits = t.orderedSplits
        if splits.count > 1 { return ("rectangle.split.3x1", nil) }
        if splits.first?.transferAccount != nil { return ("arrow.left.arrow.right", nil) }
        guard let c = splits.first?.category else { return (nil, nil) }
        return (c.displaySymbol, c.displayColorHex)
    }

    /// Recherche sans tenir compte des majuscules ni des accents, dans le bénéficiaire, la catégorie,
    /// le mémo, le numéro et le montant affiché.
    /// Opérations prévues retirées si l'utilisateur ne veut pas les voir.
    /// Échéances visibles : le solde affiché les compte (projection) ; masquées : solde réel seulement.
    nonisolated static func filter(_ rows: [RegisterRowData], query: String, showPlanned: Bool) -> [RegisterRowData] {
        let shown = showPlanned ? rows.map { r in var r = r; r.balanceCents = r.projectedBalanceCents; return r }
                                : rows.filter { !$0.isPlanned }
        return filter(shown, query: query)
    }

    /// Opérations prévues dont la date est arrivée (à valider ou non).
    nonisolated static func arrivedPlanned(_ rows: [RegisterRowData], today: Date = Date()) -> [RegisterRowData] {
        let limit = Day.normalize(today)
        return rows.filter { $0.isPlanned && $0.date <= limit }
    }

    nonisolated static func filter(_ rows: [RegisterRowData], query: String) -> [RegisterRowData] {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return rows }
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
        func squeeze(_ t: String) -> String {
            t.filter { $0 != " " && $0 != "\u{00A0}" && $0 != "\u{202F}" }
        }
        let amountQuery = squeeze(q).replacingOccurrences(of: ".", with: ",")
        return rows.filter { r in
            [r.payee, r.category, r.memo, r.number].contains { $0.range(of: q, options: options) != nil }
                || squeeze(Money.format(abs(r.amountCents))).contains(amountQuery)
        }
    }
}
