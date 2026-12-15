import SwiftData
import SwiftUI

struct SplitEditorSheet: View {
    var transaction: Transaction
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme
    @Query(sort: \Category.name) private var categories: [Category]
    @Query(sort: \Account.order) private var accounts: [Account]
    @State private var draft: TransactionDraft?
    @State private var amountTexts: [UUID: String] = [:]
    @State private var unlocked = false
    @State private var wasReconciled = false
    @State private var peerBlocked = false
    @State private var confirmDelete = false
    @State private var error: String?
    /// Contrepartie d'une ventilation d'un autre compte : description de l'opération d'origine (modifiable là-bas).
    @State private var parentInfo: String?
    @State private var showLoanHelper = false

    var body: some View {
        let p = theme.palette
        VStack(alignment: .leading, spacing: 10) {
            ThemedTitle(text: "Ventilations de l'opération")
            if let binding = Binding($draft) {
                if wasReconciled || peerBlocked {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(wasReconciled
                             ? "Cette opération est rapprochée : la modifier peut fausser le rapprochement."
                             : "L'autre côté de ce virement est rapproché : le modifier peut fausser son rapprochement.")
                            .foregroundStyle(p.debit.color)
                        Toggle("Modifier quand même", isOn: $unlocked)
                    }
                }
                Text("\(binding.wrappedValue.payee) — \(Day.format(binding.wrappedValue.date))").foregroundStyle(p.registerSecondaryText.color)
                if let parentInfo {
                    Label(parentInfo, systemImage: "link")
                        .foregroundStyle(theme.accent.color)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let other = binding.wrappedValue.transferAccount {
                    Text("Virement avec « \(other.name) » — montant (négatif = sortie) :")
                    ThemedField(placeholder: "Montant", text: amountBinding(binding.wrappedValue.splits[0].id), alignment: .trailing)
                        .frame(width: 140).disabled(locked)
                } else {
                    Text("Montant négatif = dépense ; une ligne vers un [Compte] tient l'opération en face dans ce compte (capital d'un prêt…)")
                        .font(theme.font(11)).foregroundStyle(p.registerSecondaryText.color)
                    VStack(spacing: 4) {
                        ForEach(binding.splits) { $part in
                            HStack {
                                Picker("", selection: targetBinding($part)) {
                                    Text("— Aucune —").tag(SplitTarget.none)
                                    Section("Catégories") {
                                        ForEach(sortedCategories) { c in
                                            CategoryMenuLabel(title: c.path, category: c).tag(SplitTarget.category(c.persistentModelID))
                                        }
                                    }
                                    Section("Virement vers un compte") {
                                        ForEach(otherAccounts) { a in
                                            Label("[\(a.name)]", systemImage: a.kind == .loan ? "house.fill" : "arrow.left.arrow.right")
                                                .tag(SplitTarget.account(a.persistentModelID))
                                        }
                                    }
                                }
                                .labelsHidden().frame(width: 240)
                                linkMark($part).frame(width: 20)
                                ThemedField(placeholder: "Mémo", text: $part.memo)
                                ThemedField(placeholder: "Montant", text: amountBinding(part.id), alignment: .trailing).frame(width: 100)
                                Button("−") { removeSplit(part.id) }.buttonStyle(ThemedButtonStyle())
                                    .disabled(binding.wrappedValue.splits.count == 1)
                            }
                        }
                    }
                    .padding(8).background(PaperBackground()).disabled(locked)
                    HStack {
                        Button("Ajouter une ligne") { addSplit() }.buttonStyle(ThemedButtonStyle()).disabled(locked)
                        Button("Mensualité de prêt…") { showLoanHelper = true }
                            .buttonStyle(ThemedButtonStyle()).disabled(locked || loanAccounts.isEmpty)
                            .help("Capital vers le compte de prêt, intérêts et assurance en dépenses (d'après le tableau d'amortissement s'il est saisi).")
                            .popover(isPresented: $showLoanHelper, arrowEdge: .bottom) {
                                LoanSplitPopover(loans: loanAccounts, categories: sortedCategories, totalCents: totalCents,
                                                 date: binding.wrappedValue.date, initial: initialLoan,
                                                 onApply: { applyLoan($0); showLoanHelper = false })
                                    .environment(\.theme, theme)
                            }
                        Spacer()
                        Text("Total : \(Money.format(totalCents, currency: true))").font(theme.font(12, weight: .semibold))
                    }
                }
            }
            if let error { Text(error).foregroundStyle(p.debit.color) }
            HStack {
                Button("Supprimer l'opération", role: .destructive) { confirmDelete = true }
                    .buttonStyle(ThemedButtonStyle()).disabled(locked)
                Spacer()
                Button("Annuler") { dismiss() }.buttonStyle(ThemedButtonStyle()).keyboardShortcut(.cancelAction)
                Button("OK", action: save).buttonStyle(ThemedButtonStyle(prominent: true)).keyboardShortcut(.defaultAction)
            }
        }
        .font(theme.bodyFont)
        .foregroundStyle(p.registerText.color)
        .padding(16)
        .frame(width: 700)
        .themedSurface(.inspector)
        .confirmationDialog("Supprimer cette opération ?", isPresented: $confirmDelete) {
            Button("Supprimer", role: .destructive) {
                do { try TransactionStore.delete(transaction, context: context, allowReconciledPeer: unlocked); dismiss() }
                catch { handle(error) }
            }
            Button("Annuler", role: .cancel) {}
        } message: { Text("Cette action est définitive.") }
        .onAppear {
            let d = TransactionStore.draft(from: transaction, context: context)
            draft = d
            amountTexts = Dictionary(uniqueKeysWithValues: d.splits.map { ($0.id, Money.format($0.amountCents)) })
            wasReconciled = d.status == .reconciled
            if let parent = try? TransactionStore.splitParent(of: transaction, context: context) {
                parentInfo = "Contrepartie de la ventilation « \(parent.payee) » du \(Day.format(parent.date)) dans « \(parent.account?.name ?? "?") » : "
                    + "modifiez-la depuis ce compte."
            }
        }
    }

    private var locked: Bool { (wasReconciled && !unlocked) || parentInfo != nil }

    private enum SplitTarget: Hashable {
        case none
        case category(PersistentIdentifier)
        case account(PersistentIdentifier)
    }

    private var otherAccounts: [Account] {
        accounts.filter { $0.persistentModelID != transaction.account?.persistentModelID && (!$0.hidden || isTargeted($0)) }
    }

    private func isTargeted(_ a: Account) -> Bool {
        draft?.splits.contains { $0.transferAccount?.persistentModelID == a.persistentModelID } ?? false
    }

    private var loanAccounts: [Account] { otherAccounts.filter { $0.kind == .loan } }

    /// Prêt déjà visé par une ligne, sinon celui dont le nom rappelle le bénéficiaire, sinon le premier.
    private var initialLoan: Account? {
        if let a = draft?.splits.lazy.compactMap(\.transferAccount).first(where: { $0.kind == .loan }) { return a }
        let payee = ImportPipeline.normalize(draft?.payee ?? "")
        let byName = loanAccounts.first { a in
            ImportPipeline.normalize(a.name).split(separator: " ").contains { $0.count >= 4 && payee.contains($0) }
        }
        return byName ?? loanAccounts.first
    }

    private func targetBinding(_ part: Binding<TransactionDraft.Part>) -> Binding<SplitTarget> {
        Binding(
            get: {
                if let c = part.wrappedValue.category { return .category(c.persistentModelID) }
                if let a = part.wrappedValue.transferAccount { return .account(a.persistentModelID) }
                return .none
            },
            set: { target in
                switch target {
                case .none:
                    part.wrappedValue.category = nil
                    part.wrappedValue.transferAccount = nil
                    part.wrappedValue.linkPeer = false
                case .category(let id):
                    part.wrappedValue.category = categories.first { $0.persistentModelID == id }
                    part.wrappedValue.transferAccount = nil
                    part.wrappedValue.linkPeer = false
                case .account(let id):
                    part.wrappedValue.category = nil
                    part.wrappedValue.transferAccount = accounts.first { $0.persistentModelID == id }
                    part.wrappedValue.linkPeer = true
                }
            })
    }

    /// État du lien d'une ligne vers un compte : opération en face tenue, à créer, ou compte seulement mémorisé.
    @ViewBuilder private func linkMark(_ part: Binding<TransactionDraft.Part>) -> some View {
        if let a = part.wrappedValue.transferAccount {
            if parentInfo != nil {
                Image(systemName: "link").foregroundStyle(theme.accent.color)
                    .help("Tenue par la ventilation de « \(a.name) ».")
            } else if part.wrappedValue.linkedUID != nil {
                Image(systemName: "link").foregroundStyle(theme.accent.color)
                    .help("Opération tenue en face dans « \(a.name) » : elle suit cette ligne.")
            } else if part.wrappedValue.linkPeer {
                Image(systemName: "link.badge.plus").foregroundStyle(theme.accent.color)
                    .help("À l'enregistrement, l'opération en face est reprise dans « \(a.name) » (même montant à \(TransactionStore.splitPeerMatchDays) jours près) ou créée.")
            } else {
                Button { part.wrappedValue.linkPeer = true } label: { Image(systemName: "link.badge.plus") }
                    .buttonStyle(.borderless)
                    .help("Compte seulement mémorisé (reprise d'iCompta) : cliquer pour relier l'opération en face dans « \(a.name) » (reprise si elle existe, sinon créée).")
            }
        } else {
            Color.clear.frame(width: 1, height: 1)
        }
    }

    /// Remplace les lignes par la mensualité : capital vers le prêt (lien gardé s'il existait), intérêts, assurance.
    private func applyLoan(_ r: LoanSplitPopover.Choice) {
        guard var d = draft else { return }
        let previous = d.splits.first { $0.transferAccount?.persistentModelID == r.loan.persistentModelID }
        var parts = [TransactionDraft.Part(amountCents: r.amounts.principalCents, category: nil, memo: "Capital",
                                           transferAccount: r.loan, linkedUID: previous?.linkedUID, linkPeer: true)]
        if r.amounts.interestCents != 0 {
            parts.append(.init(amountCents: r.amounts.interestCents, category: r.interestCategory, memo: "Intérêts"))
        }
        if r.amounts.insuranceCents != 0 {
            parts.append(.init(amountCents: r.amounts.insuranceCents, category: r.insuranceCategory, memo: "Assurance"))
        }
        d.splits = parts
        amountTexts = Dictionary(uniqueKeysWithValues: parts.map { ($0.id, Money.format($0.amountCents)) })
        draft = d
        error = nil
    }
    private var sortedCategories: [Category] { categories.sorted { $0.path < $1.path } }
    private var totalCents: Int { (draft?.splits ?? []).compactMap { Money.parse(amountTexts[$0.id] ?? "") }.reduce(0, +) }

    private func amountBinding(_ id: UUID) -> Binding<String> {
        Binding(get: { amountTexts[id] ?? "" }, set: { amountTexts[id] = $0 })
    }

    private func addSplit() {
        let part = TransactionDraft.Part(amountCents: 0, category: nil, memo: "")
        draft?.splits.append(part)
        amountTexts[part.id] = ""
    }

    private func removeSplit(_ id: UUID) {
        guard var d = draft, d.splits.count > 1 else { return }
        d.splits.removeAll { $0.id == id }
        amountTexts[id] = nil
        draft = d
    }

    private func save() {
        if parentInfo != nil { dismiss(); return }
        guard var d = draft else { return }
        var parts: [TransactionDraft.Part] = []
        for (i, part) in d.splits.enumerated() {
            guard let cents = Money.parse(amountTexts[part.id] ?? "") else { error = "Montant illisible à la ligne \(i + 1)."; return }
            if cents == 0 { error = "Montant nul à la ligne \(i + 1)."; return }
            parts.append(.init(amountCents: cents, category: part.category, memo: part.memo,
                               transferAccount: part.category == nil ? part.transferAccount : nil,
                               linkedUID: part.linkedUID, linkPeer: part.linkPeer))
        }
        d.splits = parts
        do { try TransactionStore.update(transaction, with: d, context: context, allowReconciledPeer: unlocked); dismiss() }
        catch { handle(error) }
    }

    private func handle(_ error: Error) {
        if let e = error as? TransactionStore.StoreError, e == .peerReconciled { peerBlocked = true }
        self.error = error.localizedDescription
    }
}

/// Aide « Mensualité de prêt » : choix du prêt, intérêts et assurance (préremplis d'après le tableau
/// d'amortissement), capital calculé pour garder le total de l'opération.
struct LoanSplitPopover: View {
    struct Choice {
        var loan: Account
        var amounts: LoanSplit.Amounts
        var interestCategory: Category?
        var insuranceCategory: Category?
    }

    var loans: [Account]
    var categories: [Category]
    var totalCents: Int
    var date: Date
    var initial: Account?
    var onApply: (Choice) -> Void
    @Environment(\.theme) private var theme
    @State private var loanID: PersistentIdentifier?
    @State private var interestText = ""
    @State private var insuranceText = ""
    @State private var interestCategoryID: PersistentIdentifier?
    @State private var insuranceCategoryID: PersistentIdentifier?
    @State private var info = ""

    private var loan: Account? { loans.first { $0.persistentModelID == loanID } }
    private var interest: Int? { interestText.trimmingCharacters(in: .whitespaces).isEmpty ? 0 : Money.parse(interestText).map(abs) }
    private var insurance: Int? { insuranceText.trimmingCharacters(in: .whitespaces).isEmpty ? 0 : Money.parse(insuranceText).map(abs) }
    private var amounts: LoanSplit.Amounts? {
        guard let interest, let insurance else { return nil }
        return LoanSplit.amounts(totalCents: totalCents, interestCents: interest, insuranceCents: insurance)
    }
    /// Le capital garde le sens de l'opération et n'est pas nul.
    private var valid: Bool {
        guard loan != nil, let a = amounts, a.principalCents != 0 else { return false }
        return (a.principalCents < 0) == (totalCents < 0)
    }

    var body: some View {
        let p = theme.palette
        VStack(alignment: .leading, spacing: 10) {
            Text("Mensualité de prêt").font(theme.font(14, weight: .semibold))
            Text("Opération de \(Money.format(totalCents, currency: true)) : le capital va au compte de prêt, les intérêts et l'assurance en dépenses. Les lignes actuelles sont remplacées.")
                .font(theme.font(11)).foregroundStyle(p.registerSecondaryText.color)
                .fixedSize(horizontal: false, vertical: true)
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 8) {
                GridRow {
                    Text("Prêt")
                    Picker("", selection: $loanID) {
                        ForEach(loans) { a in Text(a.name).tag(Optional(a.persistentModelID)) }
                    }
                    .labelsHidden().gridCellColumns(2)
                }
                GridRow {
                    Text("Intérêts")
                    ThemedField(placeholder: "0,00", text: $interestText, alignment: .trailing).frame(width: 100)
                    categoryPicker($interestCategoryID)
                }
                GridRow {
                    Text("Assurance")
                    ThemedField(placeholder: "0,00", text: $insuranceText, alignment: .trailing).frame(width: 100)
                    categoryPicker($insuranceCategoryID)
                }
                GridRow {
                    Text("Capital")
                    Text(amounts.map { Money.format($0.principalCents, currency: true) } ?? "—")
                        .monospacedDigit().fontWeight(.semibold).frame(width: 100, alignment: .trailing)
                    Text(loan.map { "→ [\($0.name)]" } ?? "").foregroundStyle(p.registerSecondaryText.color)
                }
            }
            if !info.isEmpty {
                Text(info).font(theme.font(11)).foregroundStyle(p.registerSecondaryText.color)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if amounts == nil { Text("Montant illisible.").font(theme.font(11)).foregroundStyle(p.debit.color) }
            else if !valid, loan != nil {
                Text("Les intérêts et l'assurance dépassent la mensualité.").font(theme.font(11)).foregroundStyle(p.debit.color)
            }
            HStack {
                Spacer()
                Button("Remplir les lignes") {
                    guard let loan, let amounts else { return }
                    onApply(Choice(loan: loan, amounts: amounts,
                                   interestCategory: categories.first { $0.persistentModelID == interestCategoryID },
                                   insuranceCategory: categories.first { $0.persistentModelID == insuranceCategoryID }))
                }
                .buttonStyle(ThemedButtonStyle(prominent: true)).disabled(!valid).keyboardShortcut(.defaultAction)
            }
        }
        .font(theme.font(12))
        .foregroundStyle(p.registerText.color)
        .padding(16)
        .frame(width: 480)
        .onAppear {
            loanID = (initial ?? loans.first)?.persistentModelID
            let paths = categories.map(\.path)
            interestCategoryID = LoanSplit.guessInterest(paths: paths).map { categories[$0].persistentModelID }
            insuranceCategoryID = LoanSplit.guessInsurance(paths: paths).map { categories[$0].persistentModelID }
            fillFromSchedule()
        }
        .onChange(of: loanID) { fillFromSchedule() }
    }

    private func categoryPicker(_ selection: Binding<PersistentIdentifier?>) -> some View {
        Picker("", selection: selection) {
            Text("— Aucune —").tag(PersistentIdentifier?.none)
            ForEach(categories) { c in CategoryMenuLabel(title: c.path, category: c).tag(Optional(c.persistentModelID)) }
        }
        .labelsHidden().frame(width: 240)
    }

    /// Intérêts et assurance de l'échéance du mois, si le prêt a un tableau d'amortissement utilisable.
    private func fillFromSchedule() {
        guard let loan else { return }
        guard loan.hasLoanSchedule, let params = loan.loanTerms?.parameters else {
            info = "« \(loan.name) » n'a pas de tableau d'amortissement : saisissez les intérêts (et l'assurance) de la mensualité."
            return
        }
        let result = Amortization.schedule(params)
        guard result.isUsable, let inst = LoanSplit.installment(for: date, in: result.installments) else {
            info = "Le tableau d'amortissement de « \(loan.name) » n'est pas utilisable : saisissez les intérêts."
            return
        }
        interestText = Money.format(inst.interestCents)
        insuranceText = inst.insuranceCents == 0 ? "" : Money.format(inst.insuranceCents)
        var text = "D'après le tableau : échéance n° \(inst.number) du \(Day.format(inst.date)), mensualité \(Money.format(inst.totalCents, currency: true))"
        let gap = abs(totalCents) - inst.totalCents
        if gap != 0 { text += " (écart de \(Money.format(gap, currency: true)) avec l'opération, reporté sur le capital)" }
        info = text + "."
    }
}
