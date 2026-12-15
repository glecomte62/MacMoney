import Foundation
import SwiftData

struct RegisterEntry: Equatable {
    var date: Date
    var number: String
    var payee: String
    var category: String
    var memo: String
    var debit: String
    var credit: String
    var status: TransactionStatus = .none
    var method: String = ""
    /// Mémo de l'unique ventilation (conservé à la modification).
    var splitMemo: String = ""
    /// Compter dans les rapports : choix de la fiche (nil = règle automatique).
    var countsInReports: Bool? = nil
    /// Remboursement : réduit les dépenses de la catégorie dans les rapports.
    var isRefund = false
    /// État de l'opération d'origine (renseigné par `from`) : tant que le texte n'est pas modifié, on réutilise
    /// les objets exacts au lieu de les retrouver par leur nom.
    var origin: Origin? = nil

    struct Origin: Equatable {
        var categoryText: String
        var category: Category?
        var transfer: Account?
        var debitText: String
        var creditText: String
        var amountCents: Int
        static func == (l: Origin, r: Origin) -> Bool {
            l.categoryText == r.categoryText && l.debitText == r.debitText && l.creditText == r.creditText
                && l.amountCents == r.amountCents
                && l.category?.persistentModelID == r.category?.persistentModelID
                && l.transfer?.persistentModelID == r.transfer?.persistentModelID
        }
    }

    enum EntryError: Error, Equatable, LocalizedError {
        case missingAmount, zeroAmount, bothAmounts, invalidAmount, unknownAccount, transferToSelf
        var errorDescription: String? {
            switch self {
            case .missingAmount: "Indiquez un montant au débit ou au crédit."
            case .zeroAmount: "Le montant ne peut pas être nul."
            case .bothAmounts: "Un seul montant : débit ou crédit."
            case .invalidAmount: "Montant illisible."
            case .unknownAccount: "Compte de virement inconnu."
            case .transferToSelf: "Un virement doit aller vers un autre compte."
            }
        }
    }

    static func empty(date: Date = Date()) -> RegisterEntry {
        RegisterEntry(date: Day.normalize(date), number: "", payee: "", category: "", memo: "", debit: "", credit: "")
    }

    /// Nom du compte si la catégorie est « [Compte] ».
    static func transferName(_ category: String) -> String? {
        let t = category.trimmingCharacters(in: .whitespaces)
        guard t.hasPrefix("["), t.hasSuffix("]"), t.count > 2 else { return nil }
        return String(t.dropFirst().dropLast()).trimmingCharacters(in: .whitespaces)
    }

    @MainActor
    func draft(account: Account, context: ModelContext) throws -> TransactionDraft {
        let d = debit.trimmingCharacters(in: .whitespaces)
        let c = credit.trimmingCharacters(in: .whitespaces)
        let amount: Int
        if let o = origin, debit == o.debitText, credit == o.creditText {
            amount = o.amountCents
        } else {
            if d.isEmpty && c.isEmpty { throw EntryError.missingAmount }
            if !d.isEmpty && !c.isEmpty { throw EntryError.bothAmounts }
            guard let value = Money.parse(d.isEmpty ? c : d) else { throw EntryError.invalidAmount }
            if value == 0 { throw EntryError.zeroAmount }
            amount = d.isEmpty ? value : -value
        }

        var transfer: Account?
        var category: Category?
        var pending: String?
        if let o = origin, self.category == o.categoryText {
            if let other = o.transfer {
                guard other.persistentModelID != account.persistentModelID else { throw EntryError.transferToSelf }
                transfer = other
            } else {
                category = o.category
            }
        } else if let name = Self.transferName(self.category) {
            let key = CategoryPath.key(name)
            guard let other = try context.fetch(FetchDescriptor<Account>()).first(where: { CategoryPath.key($0.name) == key })
            else { throw EntryError.unknownAccount }
            guard other.persistentModelID != account.persistentModelID else { throw EntryError.transferToSelf }
            transfer = other
        } else {
            category = try CategoryPath.resolve(self.category, in: context, create: false)
            if category == nil, !CategoryPath.components(self.category).isEmpty { pending = self.category }
        }
        return TransactionDraft(date: date, payee: payee.trimmingCharacters(in: .whitespaces), number: number,
                                method: method, memo: memo, status: status,
                                splits: [.init(amountCents: amount, category: category, memo: splitMemo)],
                                transferAccount: transfer, pendingCategoryPath: pending, countsInReports: countsInReports,
                                isRefund: transfer == nil && isRefund)
    }

    /// Reporte les modifications en cours (`edited` par rapport à `original`) sur l'état actuel de l'opération
    /// (`fresh`, relu après un changement fait ailleurs : pointage, rapprochement, ventilations).
    /// Seuls les champs modifiés dans la fiche sont repris ; les autres gardent leur valeur actuelle, et l'origine
    /// est celle de `fresh` (point de départ du résultat). Débit et crédit vont ensemble. nil si l'opération n'est plus simple (`fresh` nil) :
    /// les modifications ne peuvent pas être reportées.
    static func rebase(edited: RegisterEntry, original: RegisterEntry, fresh: RegisterEntry?) -> RegisterEntry? {
        guard var r = fresh else { return nil }
        if Day.normalize(edited.date) != Day.normalize(original.date) { r.date = edited.date }
        if edited.number != original.number { r.number = edited.number }
        if edited.payee != original.payee { r.payee = edited.payee }
        if edited.category != original.category { r.category = edited.category }
        if edited.memo != original.memo { r.memo = edited.memo }
        if edited.debit != original.debit || edited.credit != original.credit {
            r.debit = edited.debit
            r.credit = edited.credit
        }
        if edited.status != original.status { r.status = edited.status }
        if edited.method != original.method { r.method = edited.method }
        if edited.splitMemo != original.splitMemo { r.splitMemo = edited.splitMemo }
        if edited.countsInReports != original.countsInReports { r.countsInReports = edited.countsInReports }
        if edited.isRefund != original.isRefund { r.isRefund = edited.isRefund }
        return r
    }

    /// Vrai si la saisie diffère de `original` (le jour seul compte pour la date).
    func differs(from original: RegisterEntry) -> Bool {
        var a = self, b = original
        a.date = Day.normalize(a.date)
        b.date = Day.normalize(b.date)
        return a != b
    }

    /// Saisie équivalente à une opération simple ; nil si elle est ventilée ou si c'est un virement non lié
    /// (ces cas se modifient dans la feuille des ventilations).
    @MainActor
    static func from(_ t: Transaction, context: ModelContext) -> RegisterEntry? {
        let splits = t.orderedSplits
        guard splits.count == 1, let split = splits.first else { return nil }
        let peer = try? TransactionStore.peer(of: t, context: context)
        let categoryText: String
        var transfer: Account?
        if let other = peer?.account {
            categoryText = "[\(other.name)]"
            transfer = other
        } else if split.transferAccount != nil {
            return nil
        } else {
            categoryText = split.category?.path ?? ""
        }
        let amount = split.amountCents
        let debitText = amount < 0 ? Money.format(-amount) : ""
        let creditText = amount > 0 ? Money.format(amount) : ""
        var entry = RegisterEntry(date: t.date, number: t.number, payee: t.payee, category: categoryText, memo: t.memo,
                                  debit: debitText, credit: creditText,
                                  status: t.status, method: t.method, splitMemo: split.memo,
                                  countsInReports: t.countsInReports, isRefund: t.isRefund)
        entry.origin = Origin(categoryText: categoryText, category: transfer == nil ? split.category : nil,
                              transfer: transfer, debitText: debitText, creditText: creditText, amountCents: amount)
        return entry
    }
}

/// Saisie « montant + sens » de la fiche : un seul champ montant et un choix Dépense / Revenu, écrits dans
/// `debit` / `credit` (l'autre côté vidé), ce qui garde intacte la lecture de `draft`.
extension RegisterEntry {
    /// Revenu si seul le crédit est rempli.
    var isIncome: Bool {
        debit.trimmingCharacters(in: .whitespaces).isEmpty && !credit.trimmingCharacters(in: .whitespaces).isEmpty
    }

    func amountText(income: Bool) -> String { income ? credit : debit }

    mutating func setAmount(_ text: String, income: Bool) {
        if income { credit = text; debit = "" } else { debit = text; credit = "" }
    }

    /// Change le sens en gardant le montant saisi.
    mutating func switchKind(toIncome income: Bool) {
        let current = debit.trimmingCharacters(in: .whitespaces).isEmpty ? credit : debit
        setAmount(current, income: income)
    }
}
