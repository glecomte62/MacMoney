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
    @State private var entry = RegisterEntry.empty()
    @State private var original: RegisterEntry?
    @State private var loaded: Transaction?
    /// Identifiant de l'opération chargée : elle est relue par lui avant chaque usage (jamais d'objet supprimé).
    @State private var loadedID: UUID?
    @State private var complex = false
    @State private var wasReconciled = false
    @State private var unlocked = false
    @State private var error: String?
    @FocusState private var focus: Field?

    enum Field: Hashable { case debit }

    private var locked: Bool { wasReconciled && !unlocked }
    private var dirty: Bool {
        guard loaded != nil, let original else { return false }
        return entry.differs(from: original)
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
            HStack {
                Text(title).font(theme.font(14, weight: .semibold, title: true)).foregroundStyle(p.registerText.color)
                if dirty { Text("modifiée").font(theme.font(11)).foregroundStyle(p.registerSecondaryText.color) }
                Spacer()
                if wasReconciled {
                    Toggle("Modifier quand même", isOn: unlockBinding).font(theme.font(11))
                        .help("Cette opération est rapprochée : la modifier peut fausser le rapprochement.")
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
        let p = theme.palette
        return Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 6) {
            GridRow {
                label("Date")
                DatePicker("", selection: $entry.date, displayedComponents: .date).labelsHidden().datePickerStyle(.field)
                label("Valeur")
                Text(loaded?.valueDate.map(Day.format) ?? "—").foregroundStyle(p.registerSecondaryText.color)
                label("N°")
                ThemedField(placeholder: "", text: $entry.number).frame(width: 90)
                label("Statut")
                Picker("", selection: $entry.status) {
                    Text("Non pointée").tag(TransactionStatus.none)
                    Text("Pointée").tag(TransactionStatus.cleared)
                    if wasReconciled { Text("Rapprochée").tag(TransactionStatus.reconciled) }
                }
                .labelsHidden().fixedSize()
            }
            GridRow {
                label("Bénéficiaire")
                PayeeField(text: $entry.payee) { payee in
                    if entry.category.isEmpty, let c = payee.lastCategory { entry.category = c.path }
                    focus = .debit
                }
                .gridCellColumns(3)
                label("Catégorie")
                CategoryField(text: $entry.category, excluding: account).gridCellColumns(3)
            }
            GridRow {
                label("Débit")
                ThemedField(placeholder: "0,00", text: $entry.debit, alignment: .trailing).frame(width: 110)
                    .focused($focus, equals: .debit)
                label("Crédit")
                ThemedField(placeholder: "0,00", text: $entry.credit, alignment: .trailing).frame(width: 110)
                label("Mémo")
                ThemedField(placeholder: "", text: $entry.memo).gridCellColumns(3)
            }
            GridRow {
                Color.clear.gridCellUnsizedAxes([.horizontal, .vertical])
                HStack {
                    if let t = loaded {
                        Button("Ventiler…") { if !dirty || save() { onEditSplits(t) } }.buttonStyle(ThemedButtonStyle())
                    }
                    Spacer()
                    if dirty { Button("Annuler les modifications") { load(liveLoaded()) }.buttonStyle(ThemedButtonStyle()) }
                    Button("Enregistrer") { save() }
                        .buttonStyle(ThemedButtonStyle(prominent: true))
                        .keyboardShortcut(.defaultAction)
                }
                .gridCellColumns(7)
            }
        }
        .font(theme.bodyFont)
        .disabled(locked)
    }

    private func label(_ s: String) -> some View {
        Text(s).font(theme.font(11)).foregroundStyle(theme.palette.registerSecondaryText.color)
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
            original = nil
            complex = false
            wasReconciled = false
            return
        }
        wasReconciled = t.status == .reconciled
        if let e = RegisterEntry.from(t, context: context) {
            entry = e
            original = e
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
            let draft = try toSave.draft(account: t.account ?? account, context: context)
            try TransactionStore.update(t, with: draft, context: context, allowReconciledPeer: unlocked)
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
            let draft = try entry.draft(account: account, context: context)
            let t = try TransactionStore.create(draft, in: account, context: context)
            entry = RegisterEntry.empty(date: entry.date)
            error = nil
            onSaved(t.uid)
            return true
        } catch {
            self.error = error.localizedDescription
            return false
        }
    }
}
