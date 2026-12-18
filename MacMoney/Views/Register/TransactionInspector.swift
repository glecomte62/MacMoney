import SwiftData
import SwiftUI

/// Fiche du bas : modifie l'opération sélectionnée ou, sans sélection, saisit une nouvelle opération.
/// Enregistrement par Entrée / « Enregistrer », et automatiquement quand on passe à une autre opération
/// ou que la fiche est masquée (jamais pour une nouvelle opération).
struct TransactionInspector: View {
    var account: Account
    var transaction: Transaction?
    /// Révision du registre : une opération modifiée ailleurs (pointage, ventilations, rapprochement) est relue ;
    /// si la fiche est modifiée, la saisie est reportée sur l'état relu (`RegisterEntry.rebase`).
    var revision: Int
    var onSaved: (UUID) -> Void
    var onEditSplits: (Transaction) -> Void
    /// Erreur à signaler quand la fiche n'est plus affichée pour la montrer (fiche masquée en cours de modification).
    var onError: (String) -> Void = { _ in }
    /// Incrémenté par la vue du compte avant une action qui doit partir de données enregistrées (rapprochement) :
    /// la fiche enregistre ses modifications en cours puis répond par `onFlushed` (faux si l'enregistrement a échoué).
    var flushRequest: Int = 0
    var onFlushed: (Bool) -> Void = { _ in }
    @Environment(\.modelContext) private var context
    @Environment(\.theme) private var theme
    @Query(sort: [SortDescriptor(\Account.order), SortDescriptor(\Account.name)]) private var accounts: [Account]
    @State private var entry = RegisterEntry.empty()
    @State private var original: RegisterEntry?
    @State private var loaded: Transaction?
    /// Identifiant de l'opération chargée : elle est relue par lui avant chaque usage (jamais d'objet supprimé).
    @State private var loadedID: UUID?
    @State private var complex = false
    @State private var wasReconciled = false
    @State private var unlocked = false
    @State private var error: String?
    /// Sens choisi (Dépense / Revenu ; pour un virement : entrant / sortant) : reste valable pendant que le montant est vide.
    @State private var income = false
    /// Virement vers / depuis un autre compte (la catégorie est alors « [Compte] »).
    @State private var isTransfer = false
    /// Détail titre (compte Placements : achat, vente, dividende) ; nil pour une opération ordinaire.
    @State private var trade: TradeEntry?
    @State private var originalTrade: TradeEntry?
    /// Dernier libellé proposé par le détail titre : remplacé tant que l'utilisateur ne l'a pas changé.
    @State private var lastAutoPayee = ""
    @State private var creatingSecurity = false
    @FocusState private var focus: Field?

    enum Field: Hashable { case amount }

    private var locked: Bool { wasReconciled && !unlocked }
    private var dirty: Bool {
        guard loaded != nil, let original else { return false }
        return entry.differs(from: original) || trade != originalTrade
    }

    /// Résultat d'un enregistrement dans l'opération chargée.
    private enum Outcome {
        case saved
        /// Saisie refusée (montant illisible…) : la fiche garde la saisie pour correction.
        case failed(String)
        /// Opération changée ailleurs de façon incompatible : la saisie est abandonnée.
        case dropped(String)
        /// Aucune opération chargée.
        case skipped

        var message: String? {
            switch self {
            case .failed(let m), .dropped(let m): m
            case .saved, .skipped: nil
            }
        }
    }

    private static let deletedMessage = "L'opération a été supprimée : modifications abandonnées."

    /// L'opération chargée relue dans la base ; nil si elle a été supprimée (ou si la lecture échoue).
    private func liveLoaded() -> Transaction? {
        guard let id = loadedID else { return nil }
        return (try? TransactionStore.live(uid: id, context: context)) ?? nil
    }

    var body: some View {
        let p = theme.palette
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: loaded == nil ? "plus.circle.fill" : "doc.text.fill")
                    .foregroundStyle(theme.accent.color)
                Text(title).font(theme.font(14, weight: .semibold, title: true)).foregroundStyle(p.registerText.color)
                if dirty {
                    Text("Modifiée").font(theme.font(10.5, weight: .semibold)).foregroundStyle(.white)
                        .padding(.horizontal, 7).padding(.vertical, 2)
                        .background(Capsule().fill(Color(red: 0.90, green: 0.55, blue: 0.12)))
                }
                Spacer()
                if wasReconciled {
                    Toggle("Modifier quand même", isOn: unlockBinding).font(theme.font(11))
                        .help("Cette opération est rapprochée : la modifier peut fausser le rapprochement.")
                }
                if !complex {
                    StatusPills(status: $entry.status, showsReconciled: wasReconciled).disabled(locked)
                }
            }
            if complex, let t = loaded { splitSummary(t) } else { form }
            if let error { Text(error).font(theme.font(11)).foregroundStyle(p.debit.color) }
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .themedSurface(.inspector)
        .onAppear { load(transaction) }
        .onChange(of: transaction?.uid) { _, uid in
            // Déjà chargée par `refresh` (ex. opération supprimée) : garder son message.
            guard uid != loadedID else { return }
            let failure = autosave()
            load(transaction)
            error = failure
        }
        .onChange(of: revision) { refresh() }
        .onChange(of: flushRequest) { onFlushed(!dirty || locked || save()) }
        .onDisappear { if let failure = autosave() { onError(failure) } }
        .sheet(isPresented: $creatingSecurity) {
            SecurityEditorSheet(account: account, security: nil) { s in
                var t = tradeBinding.wrappedValue
                t.securityUID = s.uid
                if s.currency != "EUR", t.rate.isEmpty, let r = PortfolioStore.rateMicros(s.currency, context: context) {
                    t.rate = PortfolioMath.format(r, scale: 6, maxFraction: 6)
                }
                tradeBinding.wrappedValue = t
            }
        }
    }

    /// Reverrouiller une opération rapprochée abandonne les modifications en cours.
    private var unlockBinding: Binding<Bool> {
        Binding(get: { unlocked }, set: { value in
            unlocked = value
            if !value, loadedID != nil { load(liveLoaded()) }
        })
    }

    /// Enregistrement automatique en quittant l'opération (autre sélection, fiche masquée). Jamais pour une
    /// nouvelle opération, ni pour une opération verrouillée ou supprimée. Renvoie le message à afficher.
    private func autosave() -> String? {
        guard dirty, !locked else { return nil }
        return persistLoaded().message
    }

    /// Le registre a été rechargé (pointage, ventilations, rapprochement…) : relit l'opération et, si la fiche est
    /// modifiée, reporte la saisie sur l'état actuel au lieu de l'écraser plus tard.
    private func refresh() {
        // Nouvelle opération en cours de saisie : rien à relire, la saisie est conservée.
        if loaded == nil && transaction == nil { return }
        guard dirty, let id = loadedID, let base = original else {
            // Simple relecture : le message affiché (ex. échec d'un enregistrement automatique) est conservé.
            let kept = error
            load(transaction)
            error = kept
            return
        }
        let t: Transaction
        do {
            guard let found = try TransactionStore.live(uid: id, context: context) else {
                load(transaction)
                error = Self.deletedMessage
                return
            }
            t = found
        } catch {
            return      // lecture impossible : la saisie est gardée, l'enregistrement la reportera
        }
        if t.status == .reconciled && !wasReconciled {
            let name = t.payee
            load(t)
            error = "« \(name) » a été rapprochée ailleurs : modifications abandonnées."
            return
        }
        let fresh = RegisterEntry.from(t, context: context)
        guard fresh != base else { return }
        guard let fresh, let rebased = RegisterEntry.rebase(edited: entry, original: base, fresh: fresh) else {
            let name = t.payee
            load(t)
            error = "« \(name) » a été ventilée ailleurs : modifications abandonnées."
            return
        }
        entry = rebased
        original = fresh
        let reconciled = t.status == .reconciled
        if reconciled != wasReconciled { unlocked = false }
        wasReconciled = reconciled
    }

    private var title: String {
        guard let t = loaded else { return "Nouvelle opération" }
        return "Opération du \(Day.format(t.date))"
    }

    private var form: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 14) {
                amountCard
                Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 6) {
                    GridRow {
                        field("Bénéficiaire", "person.fill") {
                            HStack(spacing: 6) {
                                PayeeLogoView(payees: [entry.payee], size: 18)
                                PayeeField(text: $entry.payee) { payee in
                                    if entry.category.isEmpty, let c = payee.lastCategory { entry.category = c.path }
                                    focus = .amount
                                }
                            }
                        }
                        field("Date", "calendar") { dateControl }.frame(width: 300, alignment: .leading)
                    }
                    GridRow {
                        if trade != nil {
                            TradeFields(account: account, trade: tradeBinding, onNewSecurity: { creatingSecurity = true }, date: entry.date)
                        } else if isTransfer {
                            field(income ? "Depuis le compte" : "Vers le compte", income ? "arrow.down.left" : "arrow.up.right") {
                                transferAccountPicker
                            }
                        } else {
                            field("Catégorie", "tag.fill") {
                                CategoryField(text: $entry.category, excluding: account)
                            }
                        }
                        field("N° / chèque", "number") { ThemedField(placeholder: "facultatif", text: $entry.number).frame(width: 140) }
                            .frame(width: 300, alignment: .leading)
                    }
                    GridRow {
                        field("Mémo", "text.alignleft") { ThemedField(placeholder: "Note libre", text: $entry.memo) }
                        if trade != nil { tradeNote.frame(width: 300, alignment: .leading) }
                        else if isTransfer { reportToggle.frame(width: 300, alignment: .leading) }
                        else if income { refundToggle.frame(width: 300, alignment: .leading) }
                        else { Color.clear.frame(width: 300, height: 1) }
                    }
                }
            }
            footer
        }
        .font(theme.bodyFont)
        .disabled(locked)
    }

    /// Sens (Dépense / Revenu) et montant en grand, en couleur.
    private var amountCard: some View {
        let p = theme.palette
        let color = isTransfer ? theme.accent.color : (income ? p.credit : p.debit).color
        return VStack(alignment: .leading, spacing: 8) {
            KindToggle(mode: Binding(get: { currentMode }, set: setMode), showsTrades: account.kind == .investment)
            if isTransfer {
                DirectionToggle(incoming: Binding(get: { income }, set: { value in
                    income = value
                    entry.switchKind(toIncome: value)
                }), color: color)
            }
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(income ? "+" : "−").font(theme.font(22, weight: .semibold)).foregroundStyle(color)
                TextField("", text: Binding(get: { entry.amountText(income: income) },
                                            set: { entry.setAmount($0, income: income) }),
                          prompt: Text("0,00").foregroundStyle(p.registerSecondaryText.color))
                    .textFieldStyle(.plain)
                    .font(theme.font(22, weight: .semibold)).monospacedDigit()
                    .multilineTextAlignment(.trailing)
                    .foregroundStyle(color)
                    .focused($focus, equals: .amount)
                Text("€").font(theme.font(16, weight: .medium)).foregroundStyle(p.registerSecondaryText.color)
            }
            .padding(.horizontal, 8).padding(.vertical, 5)
            .themedFieldBackground()
            if let v = loaded?.valueDate {
                Label("Valeur : \(Day.format(v))", systemImage: "clock")
                    .font(theme.font(10.5)).foregroundStyle(p.registerSecondaryText.color)
            }
        }
        .padding(10)
        .frame(width: 250)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(color.opacity(0.08)))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(color.opacity(0.35)))
    }

    private var currentMode: EntryKind {
        if let trade { return EntryKind(trade.kind) }
        return isTransfer ? .transfer : (income ? .income : .expense)
    }

    /// Dépense / Revenu / Virement / Achat / Vente / Dividende. Quitter le virement efface le compte choisi et le
    /// choix des rapports ; quitter un mode titre retire le détail titre (à l'enregistrement).
    private func setMode(_ mode: EntryKind) {
        if let kind = mode.tradeKind {
            if isTransfer, RegisterEntry.transferName(entry.category) != nil { entry.category = "" }
            isTransfer = false
            entry.isRefund = false
            var t = trade ?? originalTrade ?? TradeEntry(kind: kind, securityUID: account.securities.count == 1 ? account.securities.first?.uid : nil)
            t.kind = kind
            prefillRate(&t)
            trade = t
            applyTradeMode()
            recomputeFromTrade()
            return
        }
        if trade != nil {
            trade = nil
            if entry.category == PortfolioStore.dividendPath.joined(separator: " › ") { entry.category = "" }
            entry.countsInReports = nil
        }
        switch mode {
        case .buy, .sell, .dividend:
            return
        case .transfer:
            entry.isRefund = false
            if !isTransfer, RegisterEntry.transferName(entry.category) == nil { entry.category = "" }
            isTransfer = true
        case .expense, .income:
            if isTransfer {
                if RegisterEntry.transferName(entry.category) != nil { entry.category = "" }
                entry.countsInReports = nil
            }
            isTransfer = false
            income = mode == .income
            if !income { entry.isRefund = false }
            entry.switchKind(toIncome: income)
        }
    }

    /// Sens, catégorie et choix des rapports imposés par le mode titre.
    private func applyTradeMode() {
        guard let trade else { return }
        income = trade.kind != .buy
        entry.switchKind(toIncome: income)
        entry.category = trade.kind == .dividend ? PortfolioStore.dividendPath.joined(separator: " › ") : ""
        entry.countsInReports = trade.kind == .dividend ? nil : false
    }

    /// Saisie titre modifiée par l'utilisateur : montant et libellé recalculés (le montant reste modifiable ensuite).
    private var tradeBinding: Binding<TradeEntry> {
        Binding(get: { trade ?? TradeEntry(kind: .buy) }, set: { value in
            trade = value
            recomputeFromTrade()
        })
    }

    private func security(_ uid: UUID?) -> Security? { account.securities.first { $0.uid == uid } }

    /// Taux vide d'un titre en devise : le dernier taux connu est proposé.
    private func prefillRate(_ t: inout TradeEntry) {
        guard let sec = security(t.securityUID), sec.currency != "EUR", t.rate.trimmingCharacters(in: .whitespaces).isEmpty,
              let r = PortfolioStore.rateMicros(sec.currency, context: context) else { return }
        t.rate = PortfolioMath.format(r, scale: 6, maxFraction: 6)
    }

    private func recomputeFromTrade() {
        guard let trade else { return }
        let sec = security(trade.securityUID)
        if let cents = trade.proposedAmountCents(currency: sec?.currency ?? "EUR") {
            entry.setAmount(Money.format(abs(cents)), income: income)
        }
        if let sec {
            let auto = trade.autoPayee(symbol: sec.label)
            if entry.payee.trimmingCharacters(in: .whitespaces).isEmpty || entry.payee == lastAutoPayee { entry.payee = auto }
            lastAutoPayee = auto
        }
    }

    /// Détail titre prêt à enregistrer ; nil hors mode titre.
    private func tradeDraft() throws -> TradeDraft? {
        guard let trade else { return nil }
        guard let sec = security(trade.securityUID) else { throw TradeEntry.EntryError.missingSecurity }
        let v = try trade.values(currency: sec.currency)
        return TradeDraft(kind: trade.kind, security: sec, quantityE8: v.quantityE8, unitPriceMicros: v.unitPriceMicros,
                          feesMicros: v.feesMicros, fxRateMicros: v.fxRateMicros)
    }

    /// Contrôles du détail titre avant d'écrire l'opération (vente au-delà des titres détenus…).
    private func checkTrade(_ draft: TradeDraft?, date: Date, excluding uid: UUID?) throws {
        guard let draft else { return }
        try PortfolioStore.validate(draft, date: date, excluding: uid)
        if draft.kind == .dividend { _ = try PortfolioStore.dividendCategory(context: context) }
        // Premier taux saisi dans la fiche : il devient le taux actuel du Portefeuille.
        let currency = draft.security.currency
        if currency != "EUR", PortfolioStore.rate(currency, context: context) == nil {
            try PortfolioStore.setRate(currency, micros: draft.fxRateMicros, date: date, context: context)
        }
    }

    /// Note du mode titre : ce que l'opération représente dans les rapports.
    private var tradeNote: some View {
        let p = theme.palette
        let text: String = switch trade?.kind {
        case .dividend: "Revenu (« Placements › Dividendes »). Montant reçu, converti en euros."
        case .sell: "Vente : ni dépense ni revenu ; la plus-value est suivie dans le Portefeuille."
        default: "Recopiez l'écran Revolut : quantité, prix, frais (ou le total). Flèche ↓ : taux BCE du jour. Ni dépense ni revenu."
        }
        return Text(text)
            .font(theme.font(10.5)).foregroundStyle(p.registerSecondaryText.color)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 12)
    }

    /// Autres comptes (cachés seulement s'il s'agit du compte déjà choisi), par groupe.
    private var transferTargets: [Account] {
        let chosen = selectedTransferAccount?.persistentModelID
        return accounts.filter { $0.persistentModelID != account.persistentModelID && (!$0.hidden || $0.persistentModelID == chosen) }
    }

    private var selectedTransferAccount: Account? {
        guard let name = RegisterEntry.transferName(entry.category) else { return nil }
        let key = CategoryPath.key(name)
        return accounts.first { CategoryPath.key($0.name) == key }
    }

    private var transferAccountPicker: some View {
        let groups = Dictionary(grouping: transferTargets) { $0.group?.name ?? SidebarModel.ungroupedTitle }
        let order = transferTargets.reduce(into: [String]()) { list, a in
            let g = a.group?.name ?? SidebarModel.ungroupedTitle
            if !list.contains(g) { list.append(g) }
        }
        return HStack(spacing: 6) {
            if let a = selectedTransferAccount { AccountIconView(account: a, size: 16) }
            Picker("", selection: Binding<String?>(
                get: { selectedTransferAccount?.key },
                set: { key in entry.category = accounts.first { $0.key == key }.map { "[\($0.name)]" } ?? "" })) {
                Text("Choisir un compte…").tag(String?.none)
                ForEach(order, id: \.self) { g in
                    Section(g) {
                        ForEach(groups[g] ?? []) { a in Text(a.name).tag(Optional(a.key)) }
                    }
                }
            }
            .labelsHidden()
        }
    }

    /// Case « Remboursement » (revenus) : l'entrée d'argent réduit les dépenses de la catégorie dans les rapports.
    private var refundToggle: some View {
        let p = theme.palette
        return VStack(alignment: .leading, spacing: 2) {
            Toggle("Remboursement", isOn: $entry.isRefund)
                .toggleStyle(.checkbox)
                .font(theme.font(12, weight: .medium))
            Text(entry.isRefund ? "Réduit les dépenses de sa catégorie dans les rapports (mutuelle, achat rendu…)."
                 : "Compté comme revenu dans les rapports.")
                .font(theme.font(10.5)).foregroundStyle(p.registerSecondaryText.color)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 12)
    }

    /// Case « Ne pas compter dans les rapports » ; cochée par défaut sauf pour le remboursement d'un prêt.
    private var reportToggle: some View {
        let p = theme.palette
        let auto = ReportSource.transferCountsByDefault(from: account, to: selectedTransferAccount, amountCents: income ? 1 : -1)
        let counts = entry.countsInReports ?? auto
        return VStack(alignment: .leading, spacing: 2) {
            Toggle("Ne pas compter dans les rapports", isOn: Binding(get: { !counts }, set: { entry.countsInReports = !$0 }))
                .toggleStyle(.checkbox)
                .font(theme.font(12, weight: .medium))
            Text(!counts ? "Simple mouvement entre vos comptes : ni dépense ni revenu."
                 : income ? "Compté comme dépense du compte d'où part l'argent."
                 : "Compté en dépense (« \(selectedTransferAccount?.kind == .loan ? Reports.loanRepayment : Reports.transfers) »).")
                .font(theme.font(10.5)).foregroundStyle(p.registerSecondaryText.color)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 12)
    }

    /// Date : champ, jour précédent / suivant, « Aujourd'hui ».
    private var dateControl: some View {
        HStack(spacing: 4) {
            Button { shiftDate(-1) } label: { Image(systemName: "chevron.left") }
                .buttonStyle(.borderless).help("Jour précédent")
            DatePicker("", selection: $entry.date, displayedComponents: .date).labelsHidden().datePickerStyle(.field)
            Button { shiftDate(1) } label: { Image(systemName: "chevron.right") }
                .buttonStyle(.borderless).help("Jour suivant")
            Button("Aujourd'hui") { entry.date = Day.normalize(Date()) }
                .buttonStyle(ThemedButtonStyle()).controlSize(.small)
        }
        .fixedSize()
    }

    private func shiftDate(_ days: Int) {
        entry.date = Day.calendar.date(byAdding: .day, value: days, to: entry.date) ?? entry.date
    }

    private var footer: some View {
        let p = theme.palette
        return HStack(spacing: 8) {
            if originalTrade != nil && trade == nil {
                Label("Le détail titre sera retiré à l'enregistrement.", systemImage: "exclamationmark.triangle.fill")
                    .font(theme.font(11)).foregroundStyle(p.debit.color)
            }
            if let t = loaded, trade == nil, originalTrade == nil {
                Button { if !dirty || save() { onEditSplits(t) } } label: { Label("Ventiler…", systemImage: "square.split.2x1") }
                    .buttonStyle(ThemedButtonStyle())
                    .help("Répartir l'opération sur plusieurs catégories")
            }
            Spacer()
            Text("↩ pour enregistrer").font(theme.font(10.5)).foregroundStyle(p.registerSecondaryText.color)
            if dirty {
                Button("Annuler les modifications") { load(liveLoaded()) }.buttonStyle(ThemedButtonStyle())
            }
            Button { save() } label: { Label(loaded == nil ? "Ajouter" : "Enregistrer", systemImage: "checkmark") }
                .buttonStyle(ThemedButtonStyle(prominent: true))
                .keyboardShortcut(.defaultAction)
        }
    }

    /// Champ avec son libellé (icône + texte) au-dessus.
    private func field(_ title: String, _ symbol: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Label(title, systemImage: symbol)
                .font(theme.font(10.5, weight: .medium))
                .foregroundStyle(theme.palette.registerSecondaryText.color)
                .labelStyle(.titleAndIcon)
            content()
        }
    }

    private func splitSummary(_ t: Transaction) -> some View {
        let p = theme.palette
        return VStack(alignment: .leading, spacing: 4) {
            Text("\(t.payee) — opération ventilée").foregroundStyle(p.registerText.color)
            ForEach(t.orderedSplits, id: \.persistentModelID) { s in
                HStack {
                    Text(s.category?.path ?? s.transferAccount.map { "[\($0.name)]" } ?? "— Sans catégorie —")
                    Text(s.memo).foregroundStyle(p.registerSecondaryText.color)
                    Spacer()
                    Text(Money.format(s.amountCents)).monospacedDigit()
                        .foregroundStyle((s.amountCents < 0 ? p.debit : p.credit).color)
                }
                .frame(maxWidth: 520)
            }
            Button("Modifier les ventilations…") { onEditSplits(t) }.buttonStyle(ThemedButtonStyle())
        }
        .font(theme.bodyFont)
    }

    private func load(_ t: Transaction?) {
        error = nil
        unlocked = false
        loaded = t
        loadedID = t?.uid
        guard let t else {
            entry = RegisterEntry.empty(date: entry.date)
            income = false
            isTransfer = false
            trade = nil
            originalTrade = nil
            lastAutoPayee = ""
            original = nil
            complex = false
            wasReconciled = false
            return
        }
        wasReconciled = t.status == .reconciled
        if let st = t.securityTrade, let sec = st.security {
            let e = TradeEntry(kind: st.kind, securityUID: sec.uid, quantityE8: st.quantityE8, unitPriceMicros: st.unitPriceMicros,
                               feesMicros: st.feesMicros, fxRateMicros: st.fxRateMicros, currency: sec.currency)
            trade = e
            originalTrade = e
            lastAutoPayee = e.autoPayee(symbol: sec.label)
        } else {
            trade = nil
            originalTrade = nil
            lastAutoPayee = ""
        }
        if let e = RegisterEntry.from(t, context: context) {
            entry = e
            original = e
            income = e.isIncome
            isTransfer = RegisterEntry.transferName(e.category) != nil
            complex = false
        } else {
            original = nil
            complex = true
        }
    }

    /// Enregistre la saisie dans `t`. Si l'opération a changé depuis son chargement, la saisie est d'abord reportée
    /// sur son état actuel : on n'écrit jamais de champs périmés.
    private func persistLoaded() -> Outcome {
        guard let id = loadedID, let base = original else { return .skipped }
        let t: Transaction
        do {
            guard let found = try TransactionStore.live(uid: id, context: context) else { return .dropped(Self.deletedMessage) }
            t = found
        } catch {
            return .failed("Modifications non enregistrées : \(error.localizedDescription)")
        }
        let name = t.payee
        if t.status == .reconciled && !wasReconciled {
            return .dropped("« \(name) » a été rapprochée ailleurs : modifications abandonnées.")
        }
        var toSave = entry
        let fresh = RegisterEntry.from(t, context: context)
        if fresh != base {
            guard let rebased = RegisterEntry.rebase(edited: entry, original: base, fresh: fresh) else {
                return .dropped("« \(name) » a été ventilée ailleurs : modifications abandonnées.")
            }
            toSave = rebased
        }
        do {
            let td = try tradeDraft()
            try checkTrade(td, date: toSave.date, excluding: t.uid)
            let draft = try toSave.draft(account: t.account ?? account, context: context)
            try TransactionStore.update(t, with: draft, context: context, allowReconciledPeer: unlocked)
            if td != nil || t.securityTrade != nil { try PortfolioStore.apply(td, to: t, context: context) }
            onSaved(t.uid)
            return .saved
        } catch {
            return .failed("Modifications de « \(name) » non enregistrées : \(error.localizedDescription)")
        }
    }

    /// « Enregistrer » / Entrée. Renvoie vrai si l'enregistrement a réussi.
    @discardableResult
    private func save() -> Bool {
        if loadedID != nil {
            guard !locked else { return false }
            switch persistLoaded() {
            case .saved:
                load(liveLoaded())
                return true
            case .skipped:
                return false
            case .failed(let m):
                error = m
                return false
            case .dropped(let m):
                load(liveLoaded())
                error = m
                return false
            }
        }
        do {
            let td = try tradeDraft()
            try checkTrade(td, date: entry.date, excluding: nil)
            let draft = try entry.draft(account: account, context: context)
            let t = try TransactionStore.create(draft, in: account, context: context)
            if let td { try PortfolioStore.apply(td, to: t, context: context) }
            entry = RegisterEntry.empty(date: entry.date)   // le mode (virement, titre…) et le sens restent choisis
            if let kept = trade {
                trade = TradeEntry(kind: kept.kind, securityUID: kept.securityUID, rate: kept.rate)
                lastAutoPayee = ""
                applyTradeMode()
            }
            error = nil
            onSaved(t.uid)
            return true
        } catch {
            self.error = error.localizedDescription
            return false
        }
    }
}

enum EntryKind {
    case expense, income, transfer, buy, sell, dividend

    init(_ kind: SecurityTradeKind) {
        switch kind {
        case .buy: self = .buy
        case .sell: self = .sell
        case .dividend: self = .dividend
        }
    }

    var tradeKind: SecurityTradeKind? {
        switch self {
        case .buy: .buy
        case .sell: .sell
        case .dividend: .dividend
        case .expense, .income, .transfer: nil
        }
    }
}

/// Choix Dépense / Revenu / Virement en pastilles colorées.
private struct KindToggle: View {
    @Binding var mode: EntryKind
    /// Compte Placements : seconde rangée Achat / Vente / Dividende.
    var showsTrades = false
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 4) {
                pill("Dépense", "arrow.up.right", selected: mode == .expense, color: theme.palette.debit.color) { mode = .expense }
                pill("Revenu", "arrow.down.left", selected: mode == .income, color: theme.palette.credit.color) { mode = .income }
                pill("Virement", "arrow.left.arrow.right", selected: mode == .transfer, color: theme.accent.color) { mode = .transfer }
            }
            if showsTrades {
                HStack(spacing: 4) {
                    pill("Achat", "cart", selected: mode == .buy, color: theme.palette.debit.color) { mode = .buy }
                    pill("Vente", "arrow.uturn.left", selected: mode == .sell, color: theme.palette.credit.color) { mode = .sell }
                    pill("Dividende", "giftcard", selected: mode == .dividend, color: theme.palette.credit.color) { mode = .dividend }
                }
            }
        }
    }

    private func pill(_ title: String, _ symbol: String, selected: Bool, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .labelStyle(.titleOnly)
                .font(theme.font(11.5, weight: .semibold))
                .lineLimit(1)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
                .foregroundStyle(selected ? Color.white : theme.palette.registerSecondaryText.color)
                .background(Capsule().fill(selected ? color : theme.palette.paper.color))
                .overlay(Capsule().strokeBorder(selected ? color : theme.palette.fieldBorder.color))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// Sens d'un virement : vers un autre compte (sortie) ou depuis un autre compte (entrée).
private struct DirectionToggle: View {
    @Binding var incoming: Bool
    var color: Color
    @Environment(\.theme) private var theme

    var body: some View {
        HStack(spacing: 4) {
            pill("Vers →", selected: !incoming) { incoming = false }
            pill("← Depuis", selected: incoming) { incoming = true }
        }
    }

    private func pill(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(theme.font(11, weight: selected ? .semibold : .regular))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 2)
                .foregroundStyle(selected ? color : theme.palette.registerSecondaryText.color)
                .background(RoundedRectangle(cornerRadius: 5).fill(selected ? color.opacity(0.15) : Color.clear))
                .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(selected ? color : theme.palette.fieldBorder.color))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(title.contains("Vers") ? "L'argent sort de ce compte vers l'autre" : "L'argent arrive dans ce compte depuis l'autre")
    }
}

/// Statut en pastilles : Non pointée, Pointée, Rapprochée (seulement pour une opération déjà rapprochée).
private struct StatusPills: View {
    @Binding var status: TransactionStatus
    var showsReconciled: Bool
    @Environment(\.theme) private var theme

    var body: some View {
        HStack(spacing: 4) {
            pill("Non pointée", "circle", .none)
            pill("Pointée", "checkmark.circle.fill", .cleared)
            if showsReconciled { pill("Rapprochée", "lock.fill", .reconciled) }
        }
    }

    private func pill(_ title: String, _ symbol: String, _ value: TransactionStatus) -> some View {
        let selected = status == value
        let color = value == .none ? theme.palette.registerSecondaryText.color : theme.palette.credit.color
        return Button { status = value } label: {
            Label(title, systemImage: symbol)
                .font(theme.font(11, weight: selected ? .semibold : .regular))
                .padding(.horizontal, 9).padding(.vertical, 3)
                .foregroundStyle(selected ? Color.white : theme.palette.registerSecondaryText.color)
                .background(Capsule().fill(selected ? color : Color.clear))
                .overlay(Capsule().strokeBorder(selected ? color : theme.palette.fieldBorder.color))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}
