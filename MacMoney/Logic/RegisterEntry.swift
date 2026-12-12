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
        if d.isEmpty && c.isEmpty { throw EntryError.missingAmount }
        if !d.isEmpty && !c.isEmpty { throw EntryError.bothAmounts }
        guard let value = Money.parse(d.isEmpty ? c : d) else { throw EntryError.invalidAmount }
        if value == 0 { throw EntryError.zeroAmount }
        let amount = d.isEmpty ? value : -value

        var transfer: Account?
        var category: Category?
        var pending: String?
        if let name = Self.transferName(self.category) {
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
                                transferAccount: transfer, pendingCategoryPath: pending)
    }

    /// Saisie équivalente à une opération simple ; nil si elle est ventilée ou si c'est un virement non lié
    /// (ces cas se modifient dans la feuille des ventilations).
    @MainActor
    static func from(_ t: Transaction, context: ModelContext) -> RegisterEntry? {
        let splits = t.orderedSplits
        guard splits.count == 1, let split = splits.first else { return nil }
        let peer = try? TransactionStore.peer(of: t, context: context)
        let category: String
        if let other = peer?.account {
            category = "[\(other.name)]"
        } else if split.transferAccount != nil {
            return nil
        } else {
            category = split.category?.path ?? ""
        }
        let amount = t.amountCents
        return RegisterEntry(date: t.date, number: t.number, payee: t.payee, category: category, memo: t.memo,
                             debit: amount < 0 ? Money.format(-amount) : "",
                             credit: amount > 0 ? Money.format(amount) : "",
                             status: t.status, method: t.method, splitMemo: split.memo)
    }
}
