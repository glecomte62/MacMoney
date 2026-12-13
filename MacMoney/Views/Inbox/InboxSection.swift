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
    @State private var collapsed = false
    @State private var error: String?
    @State private var ruleFrom: RuleEditorSheet.Prefill?

    private var lines: [PendingTransaction] {
        account.pendingTransactions.filter { $0.state == .pending }.sorted { ($0.date, $0.rawPayee) < ($1.date, $1.rawPayee) }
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
            VStack(spacing: 0) {
                header(items)
                if !collapsed {
                    ScrollView {
                        VStack(spacing: 0) {
                            ForEach(Array(items.enumerated()), id: \.element.persistentModelID) { i, p in
                                InboxRow(pending: p, account: account,
                                         onValidate: { act { try ImportInbox.validate(p, context: context) } },
                                         onReconcile: { act { try ImportInbox.reconcile(p, context: context) } },
                                         onIgnore: { act { try ImportInbox.ignore(p, context: context) } },
                                         onRule: { ruleFrom = .init(pattern: suggestedPattern(p.rawPayee), renameTo: p.payee, categoryText: p.categoryText) })
                                    .background((i % 2 == 0 ? theme.palette.paperAlt : theme.palette.paper).color)
                            }
                        }
                    }
                    .frame(maxHeight: 260)
                }
            }
            .background(theme.palette.paper.color)
            .overlay(alignment: .bottom) { Rectangle().fill(theme.palette.fieldBorder.color).frame(height: 1) }
            .sheet(isPresented: Binding(get: { ruleFrom != nil }, set: { if !$0 { ruleFrom = nil } }), onDismiss: onChanged) {
                RuleEditorSheet(rule: nil, prefill: ruleFrom)
            }
        }
    }

    private func header(_ items: [PendingTransaction]) -> some View {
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
    var onValidate: () -> Void
    var onReconcile: () -> Void
    var onIgnore: () -> Void
    var onRule: () -> Void
    @Environment(\.modelContext) private var context
    @Environment(\.theme) private var theme

    var body: some View {
        let p = theme.palette
        HStack(alignment: .center, spacing: 10) {
            Text(Day.format(pending.date)).monospacedDigit().frame(width: 64, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                ThemedField(placeholder: "Bénéficiaire", text: $pending.payee)
                Text(details).font(theme.font(10)).foregroundStyle(p.registerSecondaryText.color).lineLimit(1)
            }
            .frame(minWidth: 220)
            CategoryField(text: $pending.categoryText, excluding: account).frame(width: 220)
            Text(Money.format(pending.amountCents, currency: true)).monospacedDigit()
                .foregroundStyle((pending.amountCents < 0 ? p.debit : p.credit).color)
                .frame(width: 100, alignment: .trailing)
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
