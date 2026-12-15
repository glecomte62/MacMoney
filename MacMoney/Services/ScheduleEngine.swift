import Foundation
import SwiftData

/// Échéances : création des opérations prévues, saisie immédiate, saut, validation des prévues arrivées.
@MainActor
enum ScheduleEngine {
    nonisolated static let horizonKey = "schedules.horizonDays"
    static let horizonChoices: [(days: Int, label: String)] = [(0, "Aucune avance"), (7, "1 semaine"), (31, "1 mois"),
                                                                (62, "2 mois"), (93, "3 mois")]

    nonisolated static func horizonDays(_ defaults: UserDefaults = .standard) -> Int {
        defaults.object(forKey: horizonKey) == nil ? 31 : defaults.integer(forKey: horizonKey)
    }

    static func sourceID(_ s: ScheduledTransaction, index: Int) -> String { "sched:\(s.uid.uuidString)#\(index)" }

    static func parts(_ s: ScheduledTransaction) -> [TransactionStore.GeneratedPart] {
        s.orderedSplits.map { ($0.amountCents, $0.category, $0.transferAccount, $0.memo) }
    }

    private static func create(_ s: ScheduledTransaction, index: Int, planned: Bool, context: ModelContext) throws -> Transaction? {
        guard let account = s.account, !s.splits.isEmpty else { return nil }
        return try TransactionStore.createGenerated(date: s.recurrence.date(at: index), payee: s.payee, memo: s.memo,
                                                    number: s.number, method: s.method, parts: parts(s), in: account,
                                                    planned: planned, sourceID: sourceID(s, index: index), context: context)
    }

    /// Crée les opérations prévues jusqu'à `limit` ; renvoie leur nombre.
    @discardableResult
    static func generate(_ s: ScheduledTransaction, through limit: Date, context: ModelContext) throws -> Int {
        var n = 0
        for i in s.recurrence.indices(from: s.nextIndex, through: limit) {
            guard try create(s, index: i, planned: true, context: context) != nil else { break }
            s.nextIndex = i + 1
            n += 1
        }
        if n > 0 { try context.save() }
        return n
    }

    @discardableResult
    static func generateAll(context: ModelContext, today: Date = Date(), horizonDays: Int = horizonDays()) throws -> Int {
        let limit = Day.calendar.date(byAdding: .day, value: max(0, horizonDays), to: Day.normalize(today)) ?? today
        return try context.fetch(FetchDescriptor<ScheduledTransaction>()).reduce(0) { $0 + (try generate($1, through: limit, context: context)) }
    }

    /// Opérations prévues créées par cette échéance (les plus proches d'abord).
    static func planned(of s: ScheduledTransaction, context: ModelContext) throws -> [Transaction] {
        let prefix = "sched:\(s.uid.uuidString)#"
        return try context.fetch(FetchDescriptor<Transaction>(predicate: #Predicate { $0.isPlanned }))
            .filter { $0.sourceID?.hasPrefix(prefix) == true }
            .sorted { $0.date < $1.date }
    }

    /// Prochaine date : la première opération prévue encore en attente, sinon la prochaine occurrence à créer.
    static func nextDate(_ s: ScheduledTransaction, context: ModelContext) -> Date? {
        if let p = try? planned(of: s, context: context).first { return p.date }
        return s.isFinished ? nil : s.recurrence.date(at: s.nextIndex)
    }

    /// « Saisir maintenant » : valide la prochaine prévue, sinon crée l'occurrence suivante comme opération réelle.
    @discardableResult
    static func enterNow(_ s: ScheduledTransaction, context: ModelContext) throws -> Transaction? {
        if let p = try planned(of: s, context: context).first {
            try validate(p, context: context)
            return p
        }
        guard !s.isFinished, let t = try create(s, index: s.nextIndex, planned: false, context: context) else { return nil }
        s.nextIndex += 1
        try context.save()
        return t
    }

    /// « Sauter » : supprime la prochaine prévue, sinon passe l'occurrence suivante.
    static func skip(_ s: ScheduledTransaction, context: ModelContext) throws {
        if let p = try planned(of: s, context: context).first {
            try TransactionStore.delete(p, context: context)
            return
        }
        guard !s.isFinished else { return }
        s.nextIndex += 1
        try context.save()
    }

    /// Après modification d'une échéance : ses opérations prévues sont recréées avec les nouvelles valeurs.
    static func regenerate(_ s: ScheduledTransaction, context: ModelContext, today: Date = Date(),
                           horizonDays: Int = horizonDays()) throws {
        let prefix = "sched:\(s.uid.uuidString)#"
        let existing = try planned(of: s, context: context)
        let firstIndex = existing.compactMap { $0.sourceID.flatMap { Int($0.dropFirst(prefix.count)) } }.min()
        for t in existing { try TransactionStore.delete(t, context: context) }
        if let firstIndex { s.nextIndex = firstIndex }
        try context.save()
        let limit = Day.calendar.date(byAdding: .day, value: max(0, horizonDays), to: Day.normalize(today)) ?? today
        try generate(s, through: limit, context: context)
    }

    /// Nouvelle échéance ou récurrence changée : prévues supprimées, reprise à la première occurrence à partir
    /// d'aujourd'hui (le passé n'est pas recréé), puis prévues recréées.
    static func restart(_ s: ScheduledTransaction, context: ModelContext, today: Date = Date(),
                        horizonDays: Int = horizonDays()) throws {
        for t in try planned(of: s, context: context) { try TransactionStore.delete(t, context: context) }
        s.nextIndex = s.recurrence.firstIndex(onOrAfter: today)
        try context.save()
        let limit = Day.calendar.date(byAdding: .day, value: max(0, horizonDays), to: Day.normalize(today)) ?? today
        try generate(s, through: limit, context: context)
    }

    /// Supprime l'échéance et ses opérations prévues (les opérations déjà validées restent).
    static func delete(_ s: ScheduledTransaction, context: ModelContext) throws {
        for t in try planned(of: s, context: context) { try TransactionStore.delete(t, context: context) }
        context.delete(s)
        try context.save()
    }

    /// Opérations prévues dont la date est arrivée (toutes, y compris reprises d'iCompta), l'autre côté d'un
    /// virement n'étant listé qu'une fois.
    static func arrived(context: ModelContext, today: Date = Date()) throws -> [Transaction] {
        let limit = Day.normalize(today)
        let all = try context.fetch(FetchDescriptor<Transaction>(predicate: #Predicate { $0.isPlanned && $0.date <= limit },
                                                                 sortBy: [SortDescriptor(\.date)]))
        var groups = Set<UUID>()
        return all.filter { t in
            // Contrepartie d'une ventilation : validée avec l'opération ventilée.
            if t.splitParentUID != nil { return false }
            guard let g = t.transferGroupID else { return true }
            return groups.insert(g).inserted
        }
    }

    /// Valide une opération prévue (et l'autre côté du virement).
    static func validate(_ t: Transaction, context: ModelContext) throws {
        t.isPlanned = false
        if let peer = try TransactionStore.peer(of: t, context: context) { peer.isPlanned = false }
        for child in try TransactionStore.splitPeers(of: t, context: context) { child.isPlanned = false }
        try context.save()
    }

    static func validateAll(context: ModelContext, today: Date = Date()) throws -> Int {
        let items = try arrived(context: context, today: today)
        for t in items { try validate(t, context: context) }
        return items.count
    }
}
