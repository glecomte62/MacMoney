import SwiftData
import SwiftUI

/// Section repliable « À valider » en tête du registre d'un compte.
struct InboxSection: View {
    /// Une sauvegarde par lancement avant la première liaison automatique.
    @MainActor private static var backedUp = false
    var account: Account
    /// Appelé après chaque action (le registre se recharge).
    var onChanged: () -> Void
    @Environment(\.modelContext) private var context
    @Environment(\.theme) private var theme
    @Environment(DataCache.self) private var cache
    @State private var collapsed = false
    @State private var error: String?
    @State private var ruleFrom: RuleEditorSheet.Prefill?
    /// Ligne dont la liste de suggestions est ouverte : dessinée au-dessus des autres.
    @State private var editing: PersistentIdentifier?

    private var lines: [PendingTransaction] {
        account.pendingTransactions.filter { $0.state == .pending }.sorted { ($0.date, $0.rawPayee) < ($1.date, $1.rawPayee) }
    }

    /// Une ligne compte dans le solde futur sauf doublon probable ou rapprochement (l'opération est déjà au registre).
    static func addsToBalance(_ p: PendingTransaction) -> Bool { p.duplicateUID == nil && p.matchUID == nil }

    /// Solde du compte après chaque ligne (dans l'ordre de la boîte), puis après toutes.
    static func projectedBalances(start: Int, lines: [PendingTransaction]) -> (after: [Int], total: Int) {
        var running = start
        var after: [Int] = []
        for p in lines {
            if addsToBalance(p) { running += p.amountCents }
            after.append(running)
        }
        return (after, running)
    }

    var body: some View {
        content
            // Lignes reçues avant que l'opération ne soit au registre (ou avant la 2.12) : reliées puis retirées.
            .task(id: account.persistentModelID) {
                guard account.pendingTransactions.contains(where: { $0.state == .pending }) else { return }
                if !Self.backedUp {
                    Self.backedUp = true
                    try? ImportInbox.backup(context: context, reason: "avant-liaison-au-registre")
                }
                if (try? ImportInbox.relinkPending(account, context: context)) ?? 0 > 0 { onChanged() }
            }
    }

    @ViewBuilder private var content: some View {
        let items = lines
        if !items.isEmpty {
            let current = cache.balance(account)
            let projection = Self.projectedBalances(start: current, lines: items)
            VStack(spacing: 0) {
                header(items, current: current, future: projection.total)
                if !collapsed {
                    ScrollView {
                        VStack(spacing: 0) {
                            ForEach(Array(items.enumerated()), id: \.element.persistentModelID) { i, p in
                                InboxRow(pending: p, account: account,
                                         balanceAfter: Self.addsToBalance(p) ? projection.after[i] : nil,
                                         onValidate: { act { try ImportInbox.validate(p, context: context) } },
                                         onReconcile: { act { try ImportInbox.reconcile(p, context: context) } },
                                         onIgnore: { act { try ImportInbox.ignore(p, context: context) } },
                                         onRule: { ruleFrom = .init(pattern: suggestedPattern(p.rawPayee), renameTo: p.payee, categoryText: p.categoryText) })
                                    .background((i % 2 == 0 ? theme.palette.paperAlt : theme.palette.paper).color)
                                    .onPreferenceChange(SuggestionsOpenKey.self) { open in
                                        if open { editing = p.persistentModelID } else if editing == p.persistentModelID { editing = nil }
                                    }
                                    .zIndex(editing == p.persistentModelID ? 1 : 0)
                            }
                        }
                    }
                    // Les suggestions de catégorie s'ouvrent sous le champ quand il n'y a pas la place au-dessus.
                    .coordinateSpace(name: SuggestionPlacement.space)
                    .environment(\.suggestionSpace, SuggestionPlacement.space)
                    // Plus de place quand des doublons probables déplient leurs opérations similaires.
                    .frame(maxHeight: items.contains { $0.duplicateUID != nil } ? 380 : 260)
                }
            }
            .background(theme.palette.paper.color)
            .overlay(alignment: .bottom) { Rectangle().fill(theme.palette.fieldBorder.color).frame(height: 1) }
            .sheet(isPresented: Binding(get: { ruleFrom != nil }, set: { if !$0 { ruleFrom = nil } }), onDismiss: onChanged) {
                RuleEditorSheet(rule: nil, prefill: ruleFrom)
            }
        }
    }

    private func header(_ items: [PendingTransaction], current: Int, future: Int) -> some View {
        let p = theme.palette
        let ready = items.filter { $0.duplicateUID == nil && $0.matchUID == nil }.count
        return HStack(spacing: 8) {
            Button { collapsed.toggle() } label: {
                Image(systemName: collapsed ? "chevron.right" : "chevron.down").frame(width: 14)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(collapsed ? "Déplier" : "Replier")
            Image(systemName: "tray.full.fill").foregroundStyle(theme.accent.color)
            Text("À valider").font(theme.font(13, weight: .semibold))
            Text("\(items.count)").font(theme.font(11, weight: .bold)).monospacedDigit()
                .padding(.horizontal, 6).padding(.vertical, 1)
                .background(Capsule().fill(theme.accent.color)).foregroundStyle(.white)
            if let error { Text(error).font(theme.font(11)).foregroundStyle(p.debit.color).lineLimit(2) }
            Spacer()
            HStack(spacing: 6) {
                Text("Solde").foregroundStyle(p.registerSecondaryText.color)
                Text(Money.format(current, currency: true)).monospacedDigit()
                Image(systemName: "arrow.right").foregroundStyle(p.registerSecondaryText.color)
                Text(Money.format(future, currency: true)).monospacedDigit().fontWeight(.semibold)
                    .foregroundStyle((future < 0 ? p.debit : p.registerText).color)
            }
            .font(theme.font(12))
            .help("Solde actuel du compte → solde une fois toutes les lignes validées (doublons probables et rapprochements non comptés).")
            Button("Tout valider (\(ready))") { act { try ImportInbox.validateAll(account, context: context) } }
                .buttonStyle(ThemedButtonStyle(prominent: true)).disabled(ready == 0)
                .help("Valide les lignes sans doublon probable ni rapprochement proposé.")
        }
        .foregroundStyle(p.registerText.color)
        .padding(.horizontal, 12).padding(.vertical, 6)
        .background(p.paperAlt.color)
    }

    private func act(_ work: () throws -> Void) {
        do { try work(); error = nil } catch { self.error = error.localizedDescription }
        onChanged()
    }

    /// Premier mot significatif du libellé, pour préremplir une règle.
    private func suggestedPattern(_ raw: String) -> String {
        let words = ImportPipeline.normalize(raw).split(separator: " ").map(String.init)
        let generic: Set<String> = ["paiement", "virement", "achat", "retrait", "domiciliation", "carte", "bancontact", "maestro",
                                    "visa", "par", "de", "du", "la", "le", "en", "sepa", "europeen", "payment", "betaling"]
        return words.first { $0.count >= 3 && !generic.contains($0) && !$0.allSatisfy(\.isNumber) } ?? words.first ?? ""
    }
}

/// Une ligne de la boîte : bénéficiaire et catégorie modifiables, alerte doublon ou rapprochement, actions.
private struct InboxRow: View {
    @Bindable var pending: PendingTransaction
    var account: Account
    /// Solde du compte une fois cette ligne et celles du dessus validées ; nil si la ligne ne le change pas.
    var balanceAfter: Int?
    var onValidate: () -> Void
    var onReconcile: () -> Void
    var onIgnore: () -> Void
    var onRule: () -> Void
    @Environment(\.modelContext) private var context
    @State private var logoRequest: PayeeLogoRequest?
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            row
                .contextMenu {
                    Button("Logo du bénéficiaire…") {
                        logoRequest = PayeeLogoRequest(payee: pending.rawPayee.isEmpty ? pending.payee : pending.rawPayee)
                    }
                }
            if pending.duplicateUID != nil {
                SimilarOperationsZone(pending: pending, account: account)
            }
        }
        .sheet(item: $logoRequest) { PayeeLogoSheet(payee: $0.payee) }
    }

    private var row: some View {
        let p = theme.palette
        return HStack(alignment: .center, spacing: 10) {
            Text(Day.format(pending.date)).monospacedDigit().frame(width: 64, alignment: .leading)
            PayeeLogoView(payees: [pending.payee, pending.rawPayee], size: 18).frame(width: 18)
            VStack(alignment: .leading, spacing: 2) {
                ThemedField(placeholder: "Bénéficiaire", text: $pending.payee)
                Text(details).font(theme.font(10)).foregroundStyle(p.registerSecondaryText.color).lineLimit(1)
            }
            .frame(minWidth: 220)
            CategoryField(text: $pending.categoryText, excluding: account).frame(width: 220)
            VStack(alignment: .trailing, spacing: 2) {
                Text(Money.format(pending.amountCents, currency: true)).monospacedDigit()
                    .foregroundStyle((pending.amountCents < 0 ? p.debit : p.credit).color)
                if let balanceAfter {
                    Text("→ " + Money.format(balanceAfter, currency: true)).monospacedDigit()
                        .font(theme.font(10)).foregroundStyle(p.registerSecondaryText.color)
                        .help("Solde du compte après validation de cette ligne et des précédentes")
                }
            }
            .frame(width: 110, alignment: .trailing)
            notice.frame(width: 190, alignment: .leading)
            actions
        }
        .font(theme.font(12))
        .foregroundStyle(p.registerText.color)
        .padding(.horizontal, 12).padding(.vertical, 4 + theme.rowPadding)
        .contextMenu {
            Button("Créer une règle à partir de cette ligne…", action: onRule)
            Button("Ignorer cette ligne", action: onIgnore)
        }
    }

    private var details: String {
        [pending.rawPayee == pending.payee ? "" : pending.rawPayee, pending.memo].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    @ViewBuilder private var notice: some View {
        let p = theme.palette
        if let uid = pending.matchUID, let t = try? TransactionStore.live(uid: uid, context: context) {
            Label("Saisie du \(Day.format(t.date)) : \(t.payee)", systemImage: "link")
                .foregroundStyle(theme.accent.color).lineLimit(2).font(theme.font(11))
        } else if let uid = pending.duplicateUID, let t = try? TransactionStore.live(uid: uid, context: context) {
            Label("Doublon probable du \(Day.format(t.date)) : \(t.payee)", systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(p.debit.color).lineLimit(2).font(theme.font(11))
        } else if ImportPipeline.isInProgressFingerprint(pending.fingerprint) {
            Label("En cours à la banque : pas encore comptabilisée", systemImage: "hourglass")
                .foregroundStyle(p.registerSecondaryText.color).lineLimit(2).font(theme.font(11))
                .help("Une fois validée, elle sera reliée à l'opération comptabilisée quand la banque l'enverra.")
        } else {
            Color.clear.frame(height: 1)
        }
    }

    private var actions: some View {
        let hasMatch = pending.matchUID != nil
        let isDuplicate = pending.duplicateUID != nil
        return HStack(spacing: 6) {
            if hasMatch {
                Button("Rapprocher", action: onReconcile).buttonStyle(ThemedButtonStyle(prominent: true))
                    .help("Pointe l'opération déjà saisie au lieu d'en créer une nouvelle.")
                Button("Valider", action: onValidate).buttonStyle(ThemedButtonStyle())
            } else {
                Button("Valider", action: onValidate).buttonStyle(ThemedButtonStyle(prominent: !isDuplicate))
            }
            Button("Ignorer", action: onIgnore).buttonStyle(ThemedButtonStyle())
        }
    }
}

/// Sous un doublon probable : les opérations récentes du registre qui lui ressemblent (même montant ou bénéficiaire
/// proche), pour décider en connaissance de cause entre Valider et Ignorer.
private struct SimilarOperationsZone: View {
    var pending: PendingTransaction
    var account: Account
    @Environment(\.modelContext) private var context
    @Environment(\.theme) private var theme
    @State private var expanded = true

    private struct Item: Identifiable {
        var id: UUID { t.uid }
        var t: Transaction
        var category: String
        var isDetected: Bool
    }

    private var items: [Item] {
        let found = ImportPipeline.similarRecent(date: pending.date, amountCents: pending.amountCents,
                                                 payees: [pending.rawPayee, pending.payee],
                                                 existing: ImportInbox.existingEntries(account), keep: pending.duplicateUID)
        let byUID = Dictionary(account.transactions.map { ($0.uid, $0) }, uniquingKeysWith: { a, _ in a })
        return found.compactMap { e in
            guard let t = byUID[e.uid] else { return nil }
            return Item(t: t, category: category(t), isDetected: e.uid == pending.duplicateUID)
        }
    }

    private func category(_ t: Transaction) -> String {
        if t.transferGroupID != nil, let peer = try? TransactionStore.peer(of: t, context: context) {
            return "[\(peer.account?.name ?? "?")]"
        }
        return RegisterModel.categoryLabel(t, peers: [:])
    }

    var body: some View {
        let p = theme.palette
        let list = items
        VStack(alignment: .leading, spacing: 2) {
            Button { expanded.toggle() } label: {
                HStack(spacing: 4) {
                    Image(systemName: expanded ? "chevron.down" : "chevron.right").frame(width: 10)
                    Image(systemName: "doc.on.doc")
                    Text("Opérations récentes similaires (\(list.count))").fontWeight(.semibold)
                    Text("· même montant ou même bénéficiaire, \(ImportPipeline.similarDaysBefore) derniers jours")
                        .foregroundStyle(p.registerSecondaryText.color)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(expanded ? "Masquer les opérations similaires" : "Afficher les opérations similaires")
            if expanded {
                if list.isEmpty {
                    Text("Aucune opération similaire au registre.").foregroundStyle(p.registerSecondaryText.color)
                } else {
                    ForEach(list) { item in line(item) }
                }
            }
        }
        .font(theme.font(11))
        .foregroundStyle(p.registerText.color)
        .padding(.horizontal, 8).padding(.vertical, 5)
        .background(RoundedRectangle(cornerRadius: 6).fill(p.debit.color.opacity(0.06)))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(p.debit.color.opacity(0.25)))
        .padding(.leading, 12 + 64 + 10).padding(.trailing, 12).padding(.bottom, 6)
    }

    private func line(_ item: Item) -> some View {
        let p = theme.palette
        let t = item.t
        let sameAmount = t.amountCents == pending.amountCents
        return HStack(spacing: 10) {
            Text(Day.format(t.date)).monospacedDigit().frame(width: 64, alignment: .leading)
            Text(t.payee.isEmpty ? "—" : t.payee).lineLimit(1).frame(minWidth: 160, alignment: .leading)
            Text(item.category).foregroundStyle(p.registerSecondaryText.color).lineLimit(1)
                .frame(width: 200, alignment: .leading)
            Text(t.status.mark).frame(width: 14)
                .help(t.status == .none ? "Non pointée" : t.status == .cleared ? "Pointée" : "Rapprochée")
            Text(Money.format(t.amountCents, currency: true)).monospacedDigit()
                .fontWeight(sameAmount ? .semibold : .regular)
                .foregroundStyle((t.amountCents < 0 ? p.debit : p.credit).color)
                .frame(width: 96, alignment: .trailing)
            if item.isDetected {
                Label("Doublon probable", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(p.debit.color)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 1)
        .padding(.horizontal, 4)
        .background(RoundedRectangle(cornerRadius: 4).fill(item.isDetected ? p.debit.color.opacity(0.12) : Color.clear))
    }
}
