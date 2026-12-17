import Foundation
import SwiftData

/// Plans de paiement en base : création, modification des mensualités, changement de compte, clôture, suppression.
/// Chaque mensualité est une opération prévue du compte du plan ; chaque action enregistre ou annule entièrement.
@MainActor
enum PaymentPlanStore {
    enum StoreError: LocalizedError, Equatable {
        case invalidTotal, noRows, sumMismatch, invalidAmount, noAccount, exceedsRemaining, notEditable

        var errorDescription: String? {
            switch self {
            case .invalidTotal: "Le montant total doit être positif."
            case .noRows: "Ajoutez au moins une mensualité."
            case .sumMismatch: "La somme des mensualités ne fait pas le montant total."
            case .invalidAmount: "Le montant doit être positif."
            case .noAccount: "Choisissez le compte qui paie."
            case .exceedsRemaining: "Ce montant dépasse le reste dû."
            case .notEditable: "Cette mensualité est déjà payée ou annulée."
            }
        }
    }

    struct Draft {
        var name: String
        var payee: String
        var iban: String
        var reference: String
        var categoryPath: String
        var accountKey: String
        var totalCents: Int
        var rows: [(date: Date, amountCents: Int)]
    }

    static func sourceID(_ plan: PaymentPlan, number: Int) -> String { "plan:\(plan.uid.uuidString)#\(number)" }

    /// Note des opérations : IBAN et communication, pour les avoir sous la main au moment de payer.
    static func memo(_ plan: PaymentPlan) -> String {
        var parts: [String] = []
        let iban = plan.iban.trimmingCharacters(in: .whitespaces), ref = plan.reference.trimmingCharacters(in: .whitespaces)
        if !iban.isEmpty { parts.append("IBAN \(iban)") }
        if !ref.isEmpty { parts.append("Communication \(ref)") }
        return parts.joined(separator: " · ")
    }

    static func account(key: String?, context: ModelContext) -> Account? {
        guard let key, !key.isEmpty else { return nil }
        return try? context.fetch(FetchDescriptor<Account>(predicate: #Predicate { $0.key == key })).first
    }

    static func transaction(of i: PaymentPlanInstallment, context: ModelContext) -> Transaction? {
        guard let uid = i.transactionUID else { return nil }
        return try? TransactionStore.live(uid: uid, context: context)
    }

    static func status(_ i: PaymentPlanInstallment, context: ModelContext, today: Date = Date()) -> PaymentPlanMath.Status {
        let t = transaction(of: i, context: context)
        return PaymentPlanMath.status(isCancelled: i.isCancelled, exists: t != nil, isPlanned: t?.isPlanned ?? false,
                                      date: i.date, today: today)
    }

    /// Payé : montant réel des opérations validées (modifié dans le registre le cas échéant).
    static func paidCents(_ plan: PaymentPlan, context: ModelContext) -> Int {
        plan.installments.reduce(0) { sum, i in
            guard !i.isCancelled, let t = transaction(of: i, context: context), !t.isPlanned else { return sum }
            return sum - t.amountCents
        }
    }

    static func remainingCents(_ plan: PaymentPlan, context: ModelContext) -> Int {
        max(0, plan.totalCents - paidCents(plan, context: context))
    }

    /// Mensualités encore à payer (prévues, en retard ou à recréer), dans l'ordre.
    static func open(_ plan: PaymentPlan, context: ModelContext) -> [PaymentPlanInstallment] {
        plan.ordered.filter { [.planned, .late, .missing].contains(status($0, context: context)) }
    }

    /// En cours → soldé quand toutes les mensualités non annulées sont payées (et inversement) ; clôturé ne bouge pas.
    static func refreshState(_ plan: PaymentPlan, context: ModelContext) {
        guard plan.state != .closed else { return }
        let active = plan.installments.filter { !$0.isCancelled }
        let paid = !active.isEmpty && active.allSatisfy { status($0, context: context) == .paid }
        let new: PaymentPlanState = paid ? .paid : .open
        if plan.state != new { plan.state = new; try? context.save() }
    }

    static func create(_ draft: Draft, context: ModelContext) throws -> PaymentPlan {
        guard draft.totalCents > 0 else { throw StoreError.invalidTotal }
        guard !draft.rows.isEmpty else { throw StoreError.noRows }
        guard draft.rows.allSatisfy({ $0.amountCents > 0 }) else { throw StoreError.invalidAmount }
        guard draft.rows.reduce(0, { $0 + $1.amountCents }) == draft.totalCents else { throw StoreError.sumMismatch }
        guard let account = account(key: draft.accountKey, context: context) else { throw StoreError.noAccount }
        let plan = PaymentPlan(name: draft.name.trimmingCharacters(in: .whitespaces),
                               payee: draft.payee.trimmingCharacters(in: .whitespaces), totalCents: draft.totalCents)
        do {
            context.insert(plan)
            plan.iban = draft.iban
            plan.reference = draft.reference
            plan.accountKey = account.key
            plan.category = try CategoryPath.resolve(draft.categoryPath, in: context, create: true)
            for (n, row) in draft.rows.enumerated() {
                let i = PaymentPlanInstallment(number: n + 1, date: row.date, amountCents: row.amountCents)
                context.insert(i)
                i.plan = plan
            }
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
        do {
            for i in plan.ordered { try makeTransaction(i, in: account, context: context) }
        } catch {
            try? delete(plan, context: context)
            throw error
        }
        return plan
    }

    /// Crée l'opération de la mensualité ; prévue sauf `planned: false` (clôture à une date passée).
    private static func makeTransaction(_ i: PaymentPlanInstallment, in account: Account, planned: Bool = true,
                                        context: ModelContext) throws {
        guard let plan = i.plan else { return }
        let t = try TransactionStore.createGenerated(date: i.date, payee: plan.payee, memo: memo(plan), number: "", method: "",
                                                     parts: [(-i.amountCents, plan.category, nil, "")], in: account,
                                                     planned: planned, sourceID: sourceID(plan, number: i.number), context: context)
        i.transactionUID = t.uid
        try context.save()
    }

    static func recreate(_ i: PaymentPlanInstallment, context: ModelContext) throws {
        guard status(i, context: context) == .missing, let plan = i.plan else { throw StoreError.notEditable }
        guard let account = account(key: plan.accountKey, context: context) else { throw StoreError.noAccount }
        try makeTransaction(i, in: account, context: context)
    }

    /// Supprime le plan et ses opérations encore prévues ; les mensualités payées restent au registre.
    static func delete(_ plan: PaymentPlan, context: ModelContext) throws {
        do {
            for i in plan.installments {
                if let t = transaction(of: i, context: context), t.isPlanned { try TransactionStore.delete(t, context: context) }
            }
            context.delete(plan)
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }

    /// Change date et montant d'une mensualité encore à payer ; `rebalance` répartit le reste dû sur les suivantes.
    /// Une mensualité ramenée à 0 est annulée (son opération prévue supprimée).
    static func update(_ i: PaymentPlanInstallment, date: Date, amountCents: Int, rebalance: Bool, context: ModelContext) throws {
        guard let plan = i.plan else { throw StoreError.notEditable }
        guard [.planned, .late, .missing].contains(status(i, context: context)) else { throw StoreError.notEditable }
        guard amountCents > 0 else { throw StoreError.invalidAmount }
        let rows = plan.ordered.filter { !$0.isCancelled }
        guard let changed = rows.firstIndex(where: { $0 === i }) else { throw StoreError.notEditable }
        var amounts = rows.map(\.amountCents)
        if rebalance {
            let locked = Set(rows.indices.filter { status(rows[$0], context: context) == .paid })
            do { amounts = try PaymentPlanMath.rebalance(amounts: amounts, locked: locked, changed: changed,
                                                         newAmount: amountCents, totalCents: plan.totalCents) }
            catch { throw StoreError.exceedsRemaining }
        } else {
            amounts[changed] = amountCents
        }
        do {
            i.date = Day.normalize(date)
            for (row, amount) in zip(rows, amounts) {
                row.amountCents = amount
                guard let t = transaction(of: row, context: context), t.isPlanned else { continue }
                if amount == 0 {
                    try TransactionStore.delete(t, context: context)
                    row.isCancelled = true
                    row.transactionUID = nil
                    continue
                }
                t.date = row.date
                if t.amountCents != -amount { t.setSplits([(-amount, plan.category, "")]) }
            }
            for row in rows where row.amountCents == 0 && !row.isCancelled { row.isCancelled = true }
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }

    /// Nouveau compte : les opérations encore prévues y passent ; les payées restent où elles sont.
    static func move(_ plan: PaymentPlan, toAccountKey key: String, context: ModelContext) throws {
        guard let target = account(key: key, context: context) else { throw StoreError.noAccount }
        do {
            for i in plan.installments {
                if let t = transaction(of: i, context: context), t.isPlanned { t.account = target }
            }
            plan.accountKey = target.key
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }

    /// Nom, bénéficiaire, IBAN, communication, catégorie ; recopiés sur les opérations encore prévues.
    static func updateDetails(_ plan: PaymentPlan, name: String, payee: String, iban: String, reference: String,
                              categoryPath: String, context: ModelContext) throws {
        do {
            plan.name = name.trimmingCharacters(in: .whitespaces)
            plan.payee = payee.trimmingCharacters(in: .whitespaces)
            plan.iban = iban
            plan.reference = reference
            plan.category = try CategoryPath.resolve(categoryPath, in: context, create: true)
            for i in plan.installments {
                guard let t = transaction(of: i, context: context), t.isPlanned else { continue }
                t.payee = plan.payee
                t.memo = memo(plan)
                t.setSplits([(t.amountCents, plan.category, "")])
            }
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }

    /// Clôture anticipée : une opération pour `amountCents` (validée si la date est passée, prévue sinon) dans le
    /// compte choisi ; les mensualités encore à payer sont annulées.
    static func close(_ plan: PaymentPlan, date: Date, accountKey: String, amountCents: Int, context: ModelContext,
                      today: Date = Date()) throws {
        guard amountCents > 0 else { throw StoreError.invalidAmount }
        guard let target = account(key: accountKey, context: context) else { throw StoreError.noAccount }
        do {
            for i in open(plan, context: context) {
                if let t = transaction(of: i, context: context) { try TransactionStore.delete(t, context: context) }
                i.isCancelled = true
                i.transactionUID = nil
            }
            let closure = PaymentPlanInstallment(number: (plan.installments.map(\.number).max() ?? 0) + 1, date: date,
                                                 amountCents: amountCents)
            context.insert(closure)
            closure.isClosure = true
            closure.plan = plan
            plan.state = .closed
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
        let last = plan.ordered.last!
        try makeTransaction(last, in: target, planned: Day.normalize(date) > Day.normalize(today), context: context)
    }
}
