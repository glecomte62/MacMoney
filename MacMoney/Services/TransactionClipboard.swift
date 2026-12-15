import AppKit
import Foundation
import SwiftData

/// Copier / coller d'opérations dans le registre. L'opération copiée est gardée en mémoire (catégories, comptes,
/// ventilations) ; le presse-papiers du système reçoit sa version texte, utilisable ailleurs (Numbers, Mail…).
/// Coller ne reprend l'opération que si le presse-papiers n'a pas changé depuis la copie.
@MainActor
enum TransactionClipboard {
    struct Copied {
        var draft: TransactionDraft
        /// Compte d'où vient la copie : coller un virement dans le compte d'en face le retourne.
        var sourceAccount: Account?
    }

    private static var copied: Copied?
    private static var changeCount = -1

    /// Copie l'opération (statut remis à « non pointée ») ; renvoie le texte mis dans le presse-papiers.
    @discardableResult
    static func copy(_ t: Transaction, context: ModelContext, pasteboard: NSPasteboard = .general) -> String {
        var draft = TransactionStore.draft(from: t, context: context)
        draft.status = .none
        copied = Copied(draft: draft, sourceAccount: t.account)
        let text = plainText(t, draft: draft)
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        changeCount = pasteboard.changeCount
        return text
    }

    /// Opération à coller, si le presse-papiers contient toujours la dernière copie.
    static func pending(pasteboard: NSPasteboard = .general) -> Copied? {
        pasteboard.changeCount == changeCount ? copied : nil
    }

    /// Colle `copied` dans `account` : nouvelle opération (et l'autre côté d'un virement), datée de `date`
    /// (aujourd'hui pour Coller ; nil = même date que l'original, pour Dupliquer).
    static func paste(_ copied: Copied, into account: Account, date: Date? = Date(), context: ModelContext) throws -> Transaction {
        var d = adapted(copied, to: account)
        if let date { d.date = Day.normalize(date) }
        return try TransactionStore.create(d, in: account, context: context)
    }

    /// Ajuste la copie au compte de destination : un virement collé dans le compte d'en face devient le même
    /// virement vu de ce compte (sens inversé) ; une ventilation qui virerait vers ce compte lui-même perd ce lien.
    static func adapted(_ copied: Copied, to account: Account) -> TransactionDraft {
        var d = copied.draft
        let here = account.persistentModelID
        if let other = d.transferAccount, other.persistentModelID == here {
            d.transferAccount = copied.sourceAccount?.persistentModelID == here ? nil : copied.sourceAccount
            d.splits = d.splits.map { var p = $0; p.amountCents = -p.amountCents; return p }
        }
        d.splits = d.splits.map { p in
            var p = p
            // Une ventilation tenue en face recrée la sienne pour la copie.
            p.linkPeer = p.linkedUID != nil
            p.linkedUID = nil
            if p.transferAccount?.persistentModelID == here { p.transferAccount = nil; p.linkPeer = false }
            return p
        }
        return d
    }

    /// « date ⇥ bénéficiaire ⇥ catégorie ⇥ mémo ⇥ montant », comme une ligne du registre.
    static func plainText(_ t: Transaction, draft: TransactionDraft) -> String {
        let category: String
        if let other = draft.transferAccount { category = "[\(other.name)]" }
        else if draft.splits.count > 1 { category = "Ventilée (\(draft.splits.count))" }
        else { category = draft.splits.first?.category?.path ?? draft.splits.first?.transferAccount.map { "[\($0.name)]" } ?? "" }
        return [Day.format(t.date), t.payee, category, t.memo, Money.format(draft.amountCents)].joined(separator: "\t")
    }
}
