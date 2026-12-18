import Foundation
import SwiftData

/// Dates d'opération : un jour, stocké à midi heure locale (pas de décalage au changement d'heure).
enum Day {
    static var calendar: Calendar { Calendar.current }

    static func make(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    /// Comme `make`, mais nil si le jour n'existe pas dans le mois (ex. 31 février).
    static func makeChecked(_ year: Int, _ month: Int, _ day: Int) -> Date? {
        guard let date = calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12)) else { return nil }
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return (c.year == year && c.month == month && c.day == day) ? date : nil
    }

    static func normalize(_ date: Date) -> Date {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return make(c.year!, c.month!, c.day!)
    }

    static func parseISO(_ text: String) -> Date? {
        let parts = text.prefix(10).split(separator: "-")
        guard parts.count == 3, parts[0].count == 4, let y = Int(parts[0]), let m = Int(parts[1]), let d = Int(parts[2]),
              (1...12).contains(m), (1...31).contains(d) else { return nil }
        return makeChecked(y, m, d)
    }

    static func format(_ date: Date) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%02d/%02d/%02d", c.day!, c.month!, c.year! % 100)
    }
}

enum AccountKind: String, CaseIterable, Codable, Identifiable {
    case checking, savings, creditCard, loan, cash, investment, other
    var id: String { rawValue }
    var label: String {
        switch self {
        case .checking: "Compte courant"
        case .savings: "Épargne"
        case .creditCard: "Carte de crédit"
        case .loan: "Prêt"
        case .cash: "Espèces"
        case .investment: "Placements"
        case .other: "Autre"
        }
    }
    var symbol: String {
        switch self {
        case .checking: "building.columns.fill"
        case .savings: "dollarsign.circle.fill"
        case .creditCard: "creditcard.fill"
        case .loan: "house.fill"
        case .cash: "banknote.fill"
        case .investment: "chart.line.uptrend.xyaxis"
        case .other: "folder.fill"
        }
    }
}

enum TransactionStatus: String, CaseIterable, Codable {
    case none, cleared, reconciled
    /// Lettre de la colonne R du registre.
    var mark: String {
        switch self {
        case .none: ""
        case .cleared: "✓"
        case .reconciled: "R"
        }
    }
}

enum CategoryKind: String, Codable { case expense, income }

@Model final class AccountGroup {
    var name: String
    var order: Int
    var sourceID: String?
    @Relationship(deleteRule: .nullify, inverse: \Account.group) var accounts: [Account] = []

    init(name: String, order: Int = 0) {
        self.name = name
        self.order = order
    }
}

@Model final class Account {
    var name: String
    var kindRaw: String
    var group: AccountGroup?
    var order: Int = 0
    var hidden: Bool = false
    var includedInTotal: Bool = true
    var openingBalanceCents: Int = 0
    var number: String = ""
    var comment: String = ""
    var warningBalanceCents: Int?
    var sourceID: String?
    /// Identifiant stable (préférences par compte, navigation). Rempli par `AccountStore.assignMissingKeys` pour les anciennes bases.
    var key: String = ""
    /// Couleur choisie « RRGGBB » ; nil = couleur automatique selon le rang.
    var colorHex: String?
    /// Symbole SF choisi ; nil = symbole du type de compte.
    var symbolName: String?
    /// Image choisie (logo de la banque…), vignette PNG ; prioritaire sur le symbole.
    var iconImageData: Data?
    /// Nom de la banque choisi dans la fiche (vide = déduit, voir `bankDisplayName`).
    var bankName: String = ""
    @Relationship(deleteRule: .cascade, inverse: \Transaction.account) var transactions: [Transaction] = []
    /// Ventilations d'autres comptes dont ce compte est l'autre côté du virement.
    @Relationship(deleteRule: .nullify, inverse: \Split.transferAccount) var incomingTransferSplits: [Split] = []

    /// Conditions de prêt (comptes de type « Prêt ») ; supprimées avec le compte.
    @Relationship(deleteRule: .cascade, inverse: \LoanTerms.account) var loanTerms: LoanTerms?
    /// Mois de la dernière mensualité (1er du mois) saisi sans les conditions du prêt : l'Accueil répartit le
    /// capital restant dû jusqu'à ce mois. Ignoré si les conditions sont saisies.
    var loanEndMonth: Date?
    /// Nombre total de mensualités et mois de la première, si la durée a été saisie ainsi (`loanEndMonth` en est
    /// déduit à l'enregistrement ; gardés pour réafficher la saisie).
    var loanInstallmentCount: Int?
    var loanFirstInstallmentMonth: Date?

    /// Vrai si le compte est un prêt dont le tableau d'amortissement est connu.
    var hasLoanSchedule: Bool { kind == .loan && loanTerms != nil }

    /// Comptages du portefeuille (comptes Espèces) ; supprimés avec le compte.
    @Relationship(deleteRule: .cascade, inverse: \CashCount.account) var cashCounts: [CashCount] = []

    var latestCashCount: CashCount? { cashCounts.max { $0.date < $1.date } }

    /// Lignes importées en attente ou ignorées (boîte « À valider ») ; supprimées avec le compte.
    @Relationship(deleteRule: .cascade, inverse: \PendingTransaction.account) var pendingTransactions: [PendingTransaction] = []

    var pendingCount: Int { pendingTransactions.filter { $0.state == .pending }.count }

    /// Liaisons bancaires (Enable Banking) ; supprimées avec le compte.
    @Relationship(deleteRule: .cascade, inverse: \BankLink.account) var bankLinks: [BankLink] = []
    /// Titres (comptes Placements) ; supprimés avec le compte.
    @Relationship(deleteRule: .cascade, inverse: \Security.account) var securities: [Security] = []
    /// Échéances du compte ; supprimées avec lui.
    @Relationship(deleteRule: .cascade, inverse: \ScheduledTransaction.account) var schedules: [ScheduledTransaction] = []
    /// Ventilations d'échéances d'autres comptes qui virent vers celui-ci.
    @Relationship(deleteRule: .nullify, inverse: \ScheduledSplit.transferAccount) var incomingScheduledSplits: [ScheduledSplit] = []

    var kind: AccountKind {
        get { AccountKind(rawValue: kindRaw) ?? .other }
        set { kindRaw = newValue.rawValue }
    }

    var displaySymbol: String { symbolName ?? kind.symbol }

    var hasIconImage: Bool { iconImageData != nil }

    var displayColorHex: UInt32 {
        colorHex.flatMap(Hex.parse) ?? AccountPalette.defaults[abs(order) % AccountPalette.defaults.count]
    }

    init(name: String, kind: AccountKind, group: AccountGroup? = nil, order: Int = 0) {
        self.name = name
        self.kindRaw = kind.rawValue
        self.group = group
        self.order = order
        self.key = UUID().uuidString
    }
}

/// Conditions d'un prêt amortissable à taux fixe. Rien d'autre n'est stocké : le tableau est recalculé.
@Model final class LoanTerms {
    var account: Account?
    var principalCents: Int = 0
    /// Millièmes de pour cent : 3,45 % → 3450.
    var annualRateMillis: Int = 0
    var months: Int = 1
    var firstDueDate: Date = Date(timeIntervalSince1970: 0)
    var offerPaymentCents: Int = 0
    var insuranceModeRaw: String = InsuranceMode.none.rawValue
    /// Centimes (montant fixe) ou millièmes de pour cent.
    var insuranceValue: Int = 0

    init(account: Account?, parameters: LoanParameters) {
        self.account = account
        self.parameters = parameters
    }

    var parameters: LoanParameters {
        get {
            LoanParameters(principalCents: principalCents, annualRateMillis: annualRateMillis, months: months,
                           firstDueDate: firstDueDate, offerPaymentCents: offerPaymentCents,
                           insuranceMode: InsuranceMode(rawValue: insuranceModeRaw) ?? .none,
                           insuranceValue: insuranceValue)
        }
        set {
            principalCents = newValue.principalCents
            annualRateMillis = newValue.annualRateMillis
            months = newValue.months
            firstDueDate = Day.normalize(newValue.firstDueDate)
            offerPaymentCents = newValue.offerPaymentCents
            insuranceModeRaw = newValue.insuranceMode.rawValue
            insuranceValue = newValue.insuranceValue
        }
    }
}

/// Comptage des espèces d'un compte, avec le solde du compte au même moment. Contrôle seul.
@Model final class CashCount {
    var account: Account?
    var date: Date = Date(timeIntervalSince1970: 0)
    var countsRaw: String = ""
    var balanceCents: Int = 0

    init(account: Account?, date: Date, counts: [Int: Int], balanceCents: Int) {
        self.account = account
        self.date = date
        self.countsRaw = WalletCount.encode(counts)
        self.balanceCents = balanceCents
    }

    var counts: [Int: Int] {
        get { WalletCount.decode(countsRaw) }
        set { countsRaw = WalletCount.encode(newValue) }
    }

    var totalCents: Int { WalletCount.total(counts) }
    /// Compté − solde du compte : positif = plus d'espèces que prévu.
    var differenceCents: Int { totalCents - balanceCents }
}

enum PendingState: String { case pending, ignored }
enum PendingOrigin: String { case file, bank }

/// Ligne importée (relevé ou banque) dans la boîte « À valider » de son compte.
@Model final class PendingTransaction {
    var account: Account?
    var date: Date = Date(timeIntervalSince1970: 0)
    var amountCents: Int = 0
    /// Libellé tel que reçu.
    var rawPayee: String = ""
    /// Bénéficiaire proposé (règles appliquées), modifiable avant validation.
    var payee: String = ""
    var memo: String = ""
    /// Catégorie proposée (« Parent › Enfant ») ou « [Compte] » ; modifiable.
    var categoryText: String = ""
    /// Empreinte (voir `ImportPipeline.fingerprints`), reportée dans `Transaction.sourceID` à la validation.
    var fingerprint: String = ""
    var stateRaw: String = PendingState.pending.rawValue
    var originRaw: String = PendingOrigin.file.rawValue
    /// Opération du registre qui ressemble à un doublon.
    var duplicateUID: UUID?
    /// Opération saisie à la main, non pointée, proposée pour le rapprochement.
    var matchUID: UUID?
    var importedAt: Date = Date()

    init(account: Account?, proposal: ImportPipeline.Proposal, origin: PendingOrigin, importedAt: Date = Date()) {
        self.account = account
        self.date = Day.normalize(proposal.line.date)
        self.amountCents = proposal.line.amountCents
        self.rawPayee = proposal.line.payee
        self.payee = proposal.payee
        self.memo = proposal.line.memo
        self.categoryText = proposal.categoryText
        self.fingerprint = proposal.fingerprint
        self.originRaw = origin.rawValue
        self.duplicateUID = proposal.duplicateUID
        self.matchUID = proposal.matchUID
        self.importedAt = importedAt
    }

    var state: PendingState {
        get { PendingState(rawValue: stateRaw) ?? .pending }
        set { stateRaw = newValue.rawValue }
    }

    var origin: PendingOrigin { PendingOrigin(rawValue: originRaw) ?? .file }
}

/// Règle d'import : si le libellé ou la communication contient `pattern`, renomme et catégorise.
@Model final class ImportRule {
    var pattern: String = ""
    var renameTo: String = ""
    var categoryText: String = ""
    var order: Int = 0
    var enabled: Bool = true

    init(pattern: String, renameTo: String = "", categoryText: String = "", order: Int = 0) {
        self.pattern = pattern
        self.renameTo = renameTo
        self.categoryText = categoryText
        self.order = order
    }

    var data: ImportPipeline.RuleData { .init(pattern: pattern, renameTo: renameTo, categoryText: categoryText) }
}

@Model final class Category {
    var name: String
    var parent: Category?
    var kindRaw: String = CategoryKind.expense.rawValue
    var order: Int = 0
    var sourceID: String?
    /// Symbole SF choisi ; nil = déduit du nom (voir `displaySymbol`).
    var symbolName: String?
    /// Couleur « RRGGBB » choisie ; nil = celle du parent, sinon couleur secondaire du thème.
    var colorHex: String?
    @Relationship(deleteRule: .cascade, inverse: \Category.parent) var children: [Category] = []
    /// Enveloppes du budget : à la suppression de la catégorie, elles perdent leur catégorie (nil).
    @Relationship(deleteRule: .nullify, inverse: \BudgetEnvelope.category) var budgetEnvelopes: [BudgetEnvelope] = []
    @Relationship(deleteRule: .nullify, inverse: \PaymentPlan.category) var paymentPlans: [PaymentPlan] = []

    var kind: CategoryKind {
        get { CategoryKind(rawValue: kindRaw) ?? .expense }
        set { kindRaw = newValue.rawValue }
    }

    /// « Parent › Enfant ».
    var path: String {
        var names = [name]
        var p = parent
        var guardCount = 0
        while let current = p, guardCount < 20 { names.insert(current.name, at: 0); p = current.parent; guardCount += 1 }
        return names.joined(separator: " › ")
    }

    /// Choix de l'utilisateur, sinon déduite du nom ; sinon même règle sur le parent ; sinon étiquette neutre.
    var displaySymbol: String {
        var current: Category? = self
        var guardCount = 0
        while let c = current, guardCount < 20 {
            if let s = c.symbolName ?? CategoryIcons.symbol(forName: c.name) { return s }
            current = c.parent
            guardCount += 1
        }
        return CategoryIcons.neutral
    }

    var isSymbolAutomatic: Bool { symbolName == nil }

    /// Couleur choisie (valide) de la catégorie ou du plus proche parent ; nil sinon.
    var displayColorHex: UInt32? {
        var current: Category? = self
        var guardCount = 0
        while let c = current, guardCount < 20 {
            if let hex = c.colorHex.flatMap(Hex.parse) { return hex }
            current = c.parent
            guardCount += 1
        }
        return nil
    }

    init(name: String, parent: Category? = nil, kind: CategoryKind = .expense) {
        self.name = name
        self.parent = parent
        self.kindRaw = kind.rawValue
    }
}

@Model final class Transaction {
    #Index<Transaction>([\.date])
    var uid: UUID = UUID()
    var account: Account?
    var date: Date
    var valueDate: Date?
    var payee: String
    /// N° de chèque ou référence.
    var number: String = ""
    /// Moyen de paiement libre (« Bancontact », « Virement »…).
    var method: String = ""
    var memo: String = ""
    var statusRaw: String = TransactionStatus.none.rawValue
    var isPlanned: Bool = false
    /// Somme des ventilations, tenue à jour par `setSplits` / `recomputeAmount`.
    var amountCents: Int = 0
    /// Ordre dans la journée.
    var sortIndex: Int = 0
    /// Les deux côtés d'un virement partagent le même identifiant.
    var transferGroupID: UUID?
    var sourceID: String?
    /// Choix fait dans la fiche : compter (vrai) ou non (faux) l'opération dans les rapports ; nil = règle
    /// automatique (`ReportSource.countsByDefault`). Les deux côtés d'un virement portent le même choix.
    var countsInReports: Bool?
    /// Remboursement (mutuelle, achat rendu…) : dans les rapports, l'entrée d'argent réduit les dépenses de sa
    /// catégorie au lieu de compter comme revenu.
    var isRefund: Bool = false
    /// Contrepartie d'une ventilation vers ce compte : `uid` de l'opération ventilée (voir `Split.linkedTransactionUID`).
    var splitParentUID: UUID?
    @Relationship(deleteRule: .cascade, inverse: \Split.transaction) var splits: [Split] = []
    /// Détail titre (achat, vente, dividende) d'une opération d'un compte Placements ; supprimé avec elle.
    @Relationship(deleteRule: .cascade, inverse: \SecurityTrade.transaction) var securityTrade: SecurityTrade?

    var status: TransactionStatus {
        get { TransactionStatus(rawValue: statusRaw) ?? .none }
        set { statusRaw = newValue.rawValue }
    }

    var orderedSplits: [Split] { splits.sorted { $0.order < $1.order } }

    init(account: Account?, date: Date, payee: String) {
        self.account = account
        self.date = Day.normalize(date)
        self.payee = payee
    }

    /// Remplace toutes les ventilations (le contexte doit déjà contenir l'opération).
    func setSplits(_ parts: [(amountCents: Int, category: Category?, memo: String)]) {
        assert(modelContext != nil, "insérer l'opération avant setSplits")
        let context = modelContext
        for s in splits { context?.delete(s) }
        splits = []
        for (i, part) in parts.enumerated() {
            let s = Split(amountCents: part.amountCents, category: part.category, memo: part.memo, order: i)
            context?.insert(s)
            s.transaction = self
            splits.append(s)
        }
        recomputeAmount()
    }

    func recomputeAmount() { amountCents = splits.reduce(0) { $0 + $1.amountCents } }
}

@Model final class Split {
    var amountCents: Int
    var category: Category?
    var memo: String
    var order: Int
    var transaction: Transaction?
    /// Compte de l'autre côté d'un virement (renseigné à l'import, y compris pour une opération ventilée).
    var transferAccount: Account?
    /// Ventilation vers un autre compte : opération tenue en face (créée ou reliée), dont `splitParentUID` désigne
    /// l'opération de cette ventilation. nil = compte seulement mémorisé (reprise d'iCompta, virement non lié).
    var linkedTransactionUID: UUID?

    init(amountCents: Int, category: Category?, memo: String, order: Int) {
        self.amountCents = amountCents
        self.category = category
        self.memo = memo
        self.order = order
    }
}

@Model final class Payee {
    var name: String
    var lastCategory: Category?
    var useCount: Int = 0

    init(name: String, lastCategory: Category? = nil) {
        self.name = name
        self.lastCategory = lastCategory
    }
}

/// Échéance : opération récurrente qui crée ses opérations prévues à l'avance.
@Model final class ScheduledTransaction {
    var uid: UUID = UUID()
    var account: Account?
    var payee: String = ""
    var memo: String = ""
    var number: String = ""
    var method: String = ""
    var firstDate: Date = Date(timeIntervalSince1970: 0)
    var unitRaw: String = RecurrenceUnit.month.rawValue
    /// Tous les `every` unités ; 0 = une seule fois.
    var every: Int = 1
    /// Nombre total d'occurrences ; nil = sans fin.
    var count: Int?
    /// Rang de la prochaine occurrence à créer.
    var nextIndex: Int = 0
    var sourceID: String?
    @Relationship(deleteRule: .cascade, inverse: \ScheduledSplit.schedule) var splits: [ScheduledSplit] = []

    init(account: Account?, payee: String, firstDate: Date) {
        self.account = account
        self.payee = payee
        self.firstDate = Day.normalize(firstDate)
    }

    var unit: RecurrenceUnit {
        get { RecurrenceUnit(rawValue: unitRaw) ?? .month }
        set { unitRaw = newValue.rawValue }
    }

    var recurrence: Recurrence { Recurrence(first: firstDate, unit: unit, every: every, count: count) }
    var orderedSplits: [ScheduledSplit] { splits.sorted { $0.order < $1.order } }
    var amountCents: Int { splits.reduce(0) { $0 + $1.amountCents } }
    var isFinished: Bool { recurrence.isFinished(next: nextIndex) }
    /// Compte en face si l'échéance est un virement.
    var transferAccount: Account? { splits.lazy.compactMap(\.transferAccount).first }

    /// Remplace les ventilations (l'échéance doit être dans un contexte).
    func setSplits(_ parts: [(amountCents: Int, category: Category?, transfer: Account?, memo: String)]) {
        let context = modelContext
        for x in splits { context?.delete(x) }
        splits = []
        for (i, p) in parts.enumerated() {
            let x = ScheduledSplit(amountCents: p.amountCents, category: p.transfer == nil ? p.category : nil, memo: p.memo, order: i)
            context?.insert(x)
            x.transferAccount = p.transfer
            x.schedule = self
            splits.append(x)
        }
    }
}

@Model final class ScheduledSplit {
    var amountCents: Int
    var category: Category?
    var transferAccount: Account?
    var memo: String
    var order: Int
    var schedule: ScheduledTransaction?

    init(amountCents: Int, category: Category?, memo: String, order: Int) {
        self.amountCents = amountCents
        self.category = category
        self.memo = memo
        self.order = order
    }
}

/// Charge fixe (remplace la feuille FFMO) : mensuelle ou annuelle (un ou plusieurs mois de paiement).
@Model final class FixedCharge {
    var uid: UUID = UUID()
    var name: String = ""
    var kindRaw: String = FixedChargeKind.monthly.rawValue
    /// Mensuelle : montant prévu (positif).
    var amountCents: Int = 0
    /// Annuelle : « mois:centimes » séparés par « ; » (ex. « 3:12000;9:12000 »).
    var monthAmountsRaw: String = ""
    /// Texte cherché dans bénéficiaire + mémo des opérations du compte des frais fixes.
    var matchText: String = ""
    var category: Category?
    var dueDay: Int?
    var active: Bool = true
    var order: Int = 0
    var sourceID: String?
    @Relationship(deleteRule: .cascade, inverse: \FixedChargeMonth.charge) var months: [FixedChargeMonth] = []

    init(name: String, kind: FixedChargeKind) {
        self.name = name
        self.kindRaw = kind.rawValue
        self.matchText = name
    }

    var kind: FixedChargeKind {
        get { FixedChargeKind(rawValue: kindRaw) ?? .monthly }
        set { kindRaw = newValue.rawValue }
    }

    var monthAmounts: [Int: Int] {
        get { FixedCharge.decode(monthAmountsRaw) }
        set { monthAmountsRaw = newValue.sorted { $0.key < $1.key }.map { "\($0.key):\($0.value)" }.joined(separator: ";") }
    }

    static func decode(_ raw: String) -> [Int: Int] {
        var out: [Int: Int] = [:]
        for part in raw.split(separator: ";") {
            let kv = part.split(separator: ":")
            if kv.count == 2, let m = Int(kv[0]), let v = Int(kv[1]), (1...12).contains(m) { out[m] = v }
        }
        return out
    }

    var data: FixedCharges.Charge {
        FixedCharges.Charge(id: uid.uuidString, name: name, kind: kind, amountCents: amountCents, monthAmounts: monthAmounts,
                            matchText: matchText, categoryKey: category.map { CategoryPath.normalizedKey($0.path) },
                            dueDay: dueDay, active: active)
    }
}

/// Montant saisi (ou importé de FFMO) pour une charge et un mois, ou « non due » forcé.
@Model final class FixedChargeMonth {
    var charge: FixedCharge?
    var year: Int = 0
    var month: Int = 0
    var actualCents: Int?
    var notDue: Bool = false
    /// Opération reliée à la main (n'importe quel compte) : la charge est payée par elle.
    var transactionUID: UUID?

    init(charge: FixedCharge?, year: Int, month: Int) {
        self.charge = charge
        self.year = year
        self.month = month
    }
}

/// Réglages d'une année : solde du compte au 1er janvier, versements de chaque mois, compte des frais fixes.
@Model final class FixedChargeYear {
    var year: Int = 0
    var openingCents: Int = 0
    /// Versements « mois:centimes » ; mois absent = montant à verser calculé.
    var depositsRaw: String = ""
    /// Clé du compte des frais fixes ; vide = aucun (pas de rapprochement).
    var accountKey: String = ""

    init(year: Int) { self.year = year }

    var deposits: [Int: Int] {
        get { FixedCharge.decode(depositsRaw) }
        set { depositsRaw = newValue.sorted { $0.key < $1.key }.map { "\($0.key):\($0.value)" }.joined(separator: ";") }
    }
}

/// Liaison d'un compte Mac Money à un compte bancaire (Enable Banking). Aucun secret ici : la clé privée est
/// dans le Trousseau.
@Model final class BankLink {
    var account: Account?
    var aspspName: String = ""
    var country: String = "BE"
    var sessionID: String = ""
    var accountUID: String = ""
    /// Nom et IBAN du compte côté banque.
    var label: String = ""
    var validUntil: Date?
    var lastSync: Date?
    var lastError: String = ""
    var needsReconnect: Bool = false
    var bankBalanceCents: Int?
    var bankBalanceDate: Date?
    /// Tous les soldes envoyés par la banque à la dernière synchro, « TYPE=centimes » séparés par « ; »
    /// (voir `BankStatement.encode`) ; le premier est celui de `bankBalanceCents`.
    var bankBalances: String = ""
    var createdAt: Date = Date()

    init(account: Account?, aspspName: String, country: String, sessionID: String, accountUID: String) {
        self.account = account
        self.aspspName = aspspName
        self.country = country
        self.sessionID = sessionID
        self.accountUID = accountUID
    }
}

/// Enveloppe du budget : plafond mensuel des dépenses d'une catégorie (et de ses sous-catégories).
/// Catégorie supprimée : `category` devient nil, l'enveloppe est ignorée puis supprimée (`BudgetStore.purgeOrphans`).
@Model final class BudgetEnvelope {
    var uid: UUID = UUID()
    var category: Category?
    /// Plafond mensuel, positif.
    var monthlyCents: Int = 0
    var order: Int = 0

    init(category: Category?, monthlyCents: Int, order: Int) {
        self.category = category
        self.monthlyCents = monthlyCents
        self.order = order
    }
}

/// Réglages du budget (une seule ligne) : comptes de la mise de côté et mois de début.
@Model final class BudgetSetup {
    /// `Account.key` du compte qui paie la mise de côté.
    var fromAccountKey: String?
    /// `Account.key` du livret qui la reçoit.
    var savingsAccountKey: String?
    var startYear: Int = 2026
    var startMonth: Int = 1

    init(startYear: Int, startMonth: Int) {
        self.startYear = startYear
        self.startMonth = startMonth
    }
}

/// Mise de côté d'un mois terminé : virement créé, ou mois passé (« Pas ce mois-ci »).
@Model final class BudgetMonth {
    var year: Int = 2026
    var month: Int = 1
    var transactionUID: UUID?
    var savedCents: Int = 0
    var skipped: Bool = false

    init(year: Int, month: Int) {
        self.year = year
        self.month = month
    }
}

enum PaymentPlanState: String, Codable { case open, paid, closed }

/// Plan de paiement (étalement d'une taxe, d'une facture) : mensualités datées, chacune une opération prévue
/// (`sourceID` « plan:<uid>#<n> ») dans le compte `accountKey`.
@Model final class PaymentPlan {
    var uid: UUID = UUID()
    var name: String = ""
    var payee: String = ""
    var iban: String = ""
    /// Communication (structurée ou libre).
    var reference: String = ""
    var category: Category?
    /// `Account.key` du compte qui paie.
    var accountKey: String?
    /// Montant dû, positif.
    var totalCents: Int = 0
    var stateRaw: String = PaymentPlanState.open.rawValue
    var createdAt: Date = Date()
    @Relationship(deleteRule: .cascade, inverse: \PaymentPlanInstallment.plan) var installments: [PaymentPlanInstallment] = []

    init(name: String, payee: String, totalCents: Int) {
        self.name = name
        self.payee = payee
        self.totalCents = totalCents
    }

    var state: PaymentPlanState {
        get { PaymentPlanState(rawValue: stateRaw) ?? .open }
        set { stateRaw = newValue.rawValue }
    }

    var ordered: [PaymentPlanInstallment] { installments.sorted { $0.number < $1.number } }
}

/// Mensualité d'un plan ; son statut (prévue, payée…) se lit sur l'opération `transactionUID`.
@Model final class PaymentPlanInstallment {
    var number: Int = 0
    var date: Date = Date(timeIntervalSince1970: 0)
    /// Positif.
    var amountCents: Int = 0
    var transactionUID: UUID?
    /// Mensualité retirée (clôture anticipée, reste ramené à 0).
    var isCancelled: Bool = false
    /// Paiement du solde à la clôture anticipée.
    var isClosure: Bool = false
    var plan: PaymentPlan?

    init(number: Int, date: Date, amountCents: Int) {
        self.number = number
        self.date = Day.normalize(date)
        self.amountCents = amountCents
    }
}

/// Logo de bénéficiaire, retrouvé par son mot repère (mots entiers, sans casse ni accents) dans le libellé.
@Model final class PayeeLogo {
    var uid: UUID = UUID()
    /// Mot repère normalisé (`ImportPipeline.normalize`).
    var pattern: String = ""
    /// Site d'où vient le logo (annuaire des enseignes ou saisi).
    var domain: String = ""
    /// Vignette PNG ; nil = pas d'image (recherche ratée, symbole ou « Pas de logo »).
    var imageData: Data?
    var symbolName: String?
    /// Réglé à la main : prioritaire sur l'annuaire.
    var isManual: Bool = false
    /// « Pas de logo » : aucun logo pour ce mot repère, même automatique.
    var isDisabled: Bool = false
    /// Dernière recherche automatique (après un échec, pas de nouvel essai avant 30 jours).
    var lastAttempt: Date?

    init(pattern: String, domain: String, isManual: Bool) {
        self.pattern = pattern
        self.domain = domain
        self.isManual = isManual
    }
}

enum SecurityTradeKind: String, Codable, CaseIterable { case buy, sell, dividend }

/// Titre (action, ETF) d'un compte Placements ; cours saisi à la main, dans la devise du titre.
@Model final class Security {
    var uid: UUID = UUID()
    var name: String = ""
    var symbol: String = ""
    var isin: String = ""
    /// « EUR » ou « USD ».
    var currency: String = "EUR"
    /// Dernier cours saisi × 1 000 000, dans la devise du titre.
    var priceMicros: Int?
    var priceDate: Date?
    var account: Account?
    /// La suppression d'un titre utilisé est refusée par `PortfolioStore` (pas par la base : supprimer le compte
    /// doit rester possible).
    @Relationship(deleteRule: .nullify, inverse: \SecurityTrade.security) var trades: [SecurityTrade] = []

    init(name: String, symbol: String, currency: String) {
        self.name = name
        self.symbol = symbol
        self.currency = currency
    }

    /// Symbole, ou le nom s'il n'y a pas de symbole.
    var label: String { symbol.isEmpty ? name : symbol }
}

/// Détail titre d'une opération du registre. Le montant en euros est celui de l'opération.
@Model final class SecurityTrade {
    var kindRaw: String = SecurityTradeKind.buy.rawValue
    var transaction: Transaction?
    var security: Security?
    /// Quantité × 10⁸ (fractions d'action) ; 0 pour un dividende.
    var quantityE8: Int = 0
    /// Prix unitaire × 10⁶, devise du titre ; pour un dividende : montant brut total.
    var unitPriceMicros: Int = 0
    /// Frais (achat, vente) ou retenue à la source (dividende), × 10⁶, devise du titre.
    var feesMicros: Int = 0
    /// Taux du jour : 1 € = x devise, × 10⁶ (1 000 000 pour un titre en euros).
    var fxRateMicros: Int = 1_000_000

    var kind: SecurityTradeKind {
        get { SecurityTradeKind(rawValue: kindRaw) ?? .buy }
        set { kindRaw = newValue.rawValue }
    }

    init(kind: SecurityTradeKind) { self.kindRaw = kind.rawValue }
}

/// Taux de change actuel saisi : 1 € = `ratePerEurMicros` / 10⁶ unités de `currency`.
@Model final class CurrencyRate {
    var currency: String = "USD"
    var ratePerEurMicros: Int = 1_000_000
    var date: Date = Date(timeIntervalSince1970: 0)

    init(currency: String, ratePerEurMicros: Int, date: Date) {
        self.currency = currency
        self.ratePerEurMicros = ratePerEurMicros
        self.date = date
    }
}

enum SchemaModels {
    static let all: [any PersistentModel.Type] = [
        AccountGroup.self, Account.self, Category.self, Transaction.self, Split.self, Payee.self,
        LoanTerms.self, CashCount.self, PendingTransaction.self, ImportRule.self,
        ScheduledTransaction.self, ScheduledSplit.self, FixedCharge.self, FixedChargeMonth.self, FixedChargeYear.self,
        BankLink.self, BudgetEnvelope.self, BudgetSetup.self, BudgetMonth.self,
        PaymentPlan.self, PaymentPlanInstallment.self, PayeeLogo.self,
        Security.self, SecurityTrade.self, CurrencyRate.self,
    ]
}
