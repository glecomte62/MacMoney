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
    /// Une ligne sur deux dans l'ordre affiché (fond rayé du registre), fixé après filtre et tri.
    var stripe = false
}

@MainActor @Observable
final class RegisterModel {
    private(set) var rows: [RegisterRowData] = []
    private(set) var byID: [UUID: Transaction] = [:]
    private(set) var summary = Ledger.Summary(final: 0, today: 0, cleared: 0, unclearedCount: 0)
    /// Incrémenté à chaque rechargement : la fiche du bas s'en sert pour relire une opération modifiée ailleurs.
    private(set) var revision = 0

    /// Lignes, opérations et totaux d'un compte : ce que `reload` calcule, gardable dans le `DataCache`.
    struct Snapshot {
        var rows: [RegisterRowData]
        var byID: [UUID: Transaction]
        var summary: Ledger.Summary
    }

    func reload(account: Account, context: ModelContext, today: Date = Date()) {
        apply(Self.snapshot(account: account, context: context, today: today))
    }

    /// Changement de compte : registre repris du cache s'il est encore valable (base non enregistrée depuis) ;
    /// `fresh` (après une modification faite ici) : recalculé puis gardé.
    func reload(account: Account, context: ModelContext, cache: DataCache, fresh: Bool) {
        let key = "register|\(String(describing: account.persistentModelID))"
        if fresh { cache.forget(key) }
        apply(cache.value(key) { Self.snapshot(account: account, context: context, today: Date()) })
    }

    private func apply(_ s: Snapshot) {
        rows = s.rows
        byID = s.byID
        summary = s.summary
        revision += 1
    }

    static func snapshot(account: Account, context: ModelContext, today: Date) -> Snapshot {
        let txs = Self.transactionsWithSplits(account, context: context)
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
        // Chemin, icône et couleur d'une catégorie : calculés une fois par catégorie, pas une fois par opération.
        var known: [PersistentIdentifier: CategoryDisplay] = [:]
        let rows: [RegisterRowData] = Ledger.sorted(entries).enumerated().compactMap { i, e in
            guard let t = lookup[e.id] else { return nil }
            let shown = Self.categoryDisplay(t, peers: peers, known: &known)
            let icon = (symbol: shown.symbol, colorHex: shown.colorHex)
            return RegisterRowData(id: t.uid, date: t.date, number: t.number.isEmpty ? t.method : t.number,
                                   payee: t.payee, category: shown.label, memo: t.memo,
                                   amountCents: t.amountCents, status: t.status,
                                   balanceCents: balances[t.uid] ?? 0, isPlanned: t.isPlanned,
                                   projectedBalanceCents: projected[t.uid] ?? 0,
                                   valueDate: t.valueDate, order: i,
                                   categorySymbol: icon.symbol, categoryColorHex: icon.colorHex)
        }
        return Snapshot(rows: rows, byID: lookup,
                        summary: Ledger.summary(opening: account.openingBalanceCents, entries: entries, today: today))
    }

    /// Opérations du compte avec leurs ventilations chargées en une seule requête (au lieu d'une par opération).
    static func transactionsWithSplits(_ account: Account, context: ModelContext) -> [Transaction] {
        let id = account.persistentModelID
        var d = FetchDescriptor<Transaction>(predicate: #Predicate { $0.account?.persistentModelID == id })
        d.relationshipKeyPathsForPrefetching = [\.splits]
        guard let fetched = try? context.fetch(d) else { return account.transactions }
        return fetched
    }

    struct CategoryDisplay {
        var label: String
        var symbol: String?
        var colorHex: UInt32?
    }

    /// Libellé et icône de la colonne Catégorie en un seul passage (voir `categoryLabel` et `categoryIcon`).
    /// `known` garde ce qui a déjà été calculé pour chaque catégorie pendant un rechargement.
    static func categoryDisplay(_ t: Transaction, peers: [UUID: [Transaction]],
                                known: inout [PersistentIdentifier: CategoryDisplay]) -> CategoryDisplay {
        if let g = t.transferGroupID, let peer = peers[g]?.first(where: { $0.uid != t.uid }) {
            return CategoryDisplay(label: "[\(peer.account?.name ?? "?")]", symbol: "arrow.left.arrow.right",
                                   colorHex: peer.account?.displayColorHex)
        }
        let splits = t.orderedSplits
        if splits.count > 1 { return CategoryDisplay(label: "— Ventilée (\(splits.count)) —", symbol: "rectangle.split.3x1") }
        if let other = splits.first?.transferAccount {
            return CategoryDisplay(label: "[\(other.name)]", symbol: "arrow.left.arrow.right", colorHex: other.displayColorHex)
        }
        guard let c = splits.first?.category else { return CategoryDisplay(label: "") }
        if let d = known[c.persistentModelID] { return d }
        let d = CategoryDisplay(label: c.path, symbol: c.displaySymbol, colorHex: c.displayColorHex ?? automaticColor(c))
        known[c.persistentModelID] = d
        return d
    }

    /// Catégorie sans couleur choisie : couleur stable tirée du nom de sa catégorie principale (même famille, même couleur).
    static func automaticColor(_ c: Category) -> UInt32 {
        var root = c
        var guardCount = 0
        while let p = root.parent, guardCount < 20 { root = p; guardCount += 1 }
        let key = CategoryPath.key(root.name)
        let hash = key.unicodeScalars.reduce(UInt32(2166136261)) { ($0 ^ $1.value) &* 16777619 }
        return CategoryPalette.automatic[Int(hash % UInt32(CategoryPalette.automatic.count))]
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

/// Couleurs automatiques des catégories du registre : soutenues, lisibles en clair comme en sombre.
enum CategoryPalette {
    static let automatic: [UInt32] = [
        0x2E86DE, 0x10AC84, 0xEE5253, 0xF39C12, 0x8E44AD, 0x16A085,
        0xD35400, 0x2C3E91, 0xC2185B, 0x7CB342, 0x0097A7, 0x6D4C41,
    ]
}
