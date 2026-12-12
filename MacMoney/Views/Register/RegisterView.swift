import SwiftData
import SwiftUI

/// Onglets des comptes + registre du compte choisi.
struct RegisterContainer: View {
    @Binding var selectedAccount: PersistentIdentifier?
    @Query(sort: [SortDescriptor(\Account.order), SortDescriptor(\Account.name)]) private var accounts: [Account]
    static let visibleTabs = 6

    /// Les premiers comptes ; l'onglet du compte courant reste visible même s'il est au-delà.
    static func tabs(visible: [Account], current: Account?) -> [Account] {
        var tabs = Array(visible.prefix(visibleTabs))
        if let current, !tabs.contains(where: { $0.persistentModelID == current.persistentModelID }), !tabs.isEmpty {
            tabs[tabs.count - 1] = current
        }
        return tabs
    }

    var body: some View {
        let visible = accounts.filter { !$0.hidden }
        let current = visible.first { $0.persistentModelID == selectedAccount } ?? visible.first
        VStack(spacing: 0) {
            if visible.isEmpty {
                Text("Aucun compte. Créez-en un dans « Comptes » ou importez iCompta.")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                let tabs = Self.tabs(visible: visible, current: current)
                let others = visible.filter { a in !tabs.contains { $0.persistentModelID == a.persistentModelID } }
                Win95Tabs(titles: tabs.map(\.name),
                          selection: Binding(get: { tabs.firstIndex { $0.persistentModelID == current?.persistentModelID } ?? 0 },
                                             set: { selectedAccount = tabs[$0].persistentModelID }),
                          overflow: others.map(\.name),
                          onOverflow: { selectedAccount = others[$0].persistentModelID })
                if let current {
                    RegisterView(account: current).id(current.persistentModelID)
                }
            }
        }
    }
}

struct RegisterView: View {
    var account: Account
    @Environment(\.modelContext) private var context
    @State private var selection: UUID?
    @State private var editing: Transaction?
    @State private var reconciling = false
    @State private var errorMessage: String?
    @State private var pendingDelete: UUID?
    @State private var reconciledAlert = false

    @State private var rows: [RegisterRowData] = []
    @State private var byID: [UUID: Transaction] = [:]
    @State private var summary = Ledger.Summary(final: 0, today: 0, cleared: 0, unclearedCount: 0)

    /// Recalcule les lignes et la barre d'état (appelé à l'apparition et après chaque modification).
    private func reload() {
        let txs = account.transactions
        let entries = txs.map(\.ledgerEntry)
        let balances = Ledger.runningBalances(opening: account.openingBalanceCents, entries: entries)
        let lookup = Dictionary(txs.map { ($0.uid, $0) }, uniquingKeysWith: { a, _ in a })
        byID = lookup
        // Un seul chargement, limité aux groupes de virement de ce compte, pour trouver l'autre côté.
        let groupIDs = Set(txs.compactMap(\.transferGroupID))
        var peers: [UUID: [Transaction]] = [:]
        if !groupIDs.isEmpty {
            let ids = Array(groupIDs)
            let d = FetchDescriptor<Transaction>(predicate: #Predicate { t in
                t.transferGroupID != nil && ids.contains(t.transferGroupID!)
            })
            for t in (try? context.fetch(d)) ?? [] {
                if let g = t.transferGroupID { peers[g, default: []].append(t) }
            }
        }
        rows = Ledger.sorted(entries).compactMap { e in
            guard let t = lookup[e.id] else { return nil }
            return RegisterRowData(id: t.uid, date: t.date, number: t.number.isEmpty ? t.method : t.number,
                                   payee: t.payee, category: Self.categoryLabel(t, peers: peers), memo: t.memo,
                                   amountCents: t.amountCents, status: t.status,
                                   balanceCents: balances[t.uid] ?? 0, isPlanned: t.isPlanned)
        }
        summary = Ledger.summary(opening: account.openingBalanceCents, entries: entries, today: Date())
    }

    /// « [Compte] » pour un virement (opération liée, ou ventilation unique dont l'autre côté est connu),
    /// « — Ventilée (n) — » pour plusieurs ventilations, sinon la catégorie.
    static func categoryLabel(_ t: Transaction, peers: [UUID: [Transaction]]) -> String {
        if let g = t.transferGroupID, let peer = peers[g]?.first(where: { $0.uid != t.uid }) {
            return "[\(peer.account?.name ?? "?")]"
        }
        let splits = t.orderedSplits
        if splits.count > 1 { return "— Ventilée (\(splits.count)) —" }
        if let other = splits.first?.transferAccount { return "[\(other.name)]" }
        return splits.first?.category?.path ?? ""
    }

    var body: some View {
        let data = rows
        VStack(spacing: 0) {
            Win95Panel(style: .sunken) {
                VStack(spacing: 0) {
                    RegisterHeader()
                    ScrollViewReader { proxy in
                        ScrollView {
                            LazyVStack(spacing: 0) {
                                ForEach(Array(data.enumerated()), id: \.element.id) { i, row in
                                    RegisterRow(row: row, index: i, selected: selection == row.id) {
                                        if let t = byID[row.id] {
                                            TransactionStore.toggleCleared(t)
                                            do { try context.save() } catch { context.rollback(); errorMessage = error.localizedDescription }
                                            reload()
                                        }
                                    }
                                    .id(row.id)
                                    .contentShape(Rectangle())
                                    .onTapGesture { selection = row.id }
                                    .simultaneousGesture(TapGesture(count: 2).onEnded {
                                        editing = byID[row.id]
                                    })
                                    .contextMenu {
                                        Button("Modifier…") { editing = byID[row.id] }
                                        Button("Supprimer", role: .destructive) { askDelete(row.id) }
                                    }
                                }
                            }
                        }
                        .onAppear { if let last = data.last?.id { proxy.scrollTo(last, anchor: .bottom) } }
                        .onChange(of: data.last?.id) { _, id in if let id { proxy.scrollTo(id, anchor: .bottom) } }
                    }
                    EntryLine(account: account) { newID in selection = newID; reload() }
                        .zIndex(1)
                }
            }
            .padding(6)
            Win95StatusBar(cells: [
                "Pointé : \(Money.format(summary.cleared, currency: true))",
                "\(summary.unclearedCount) à pointer",
                "Aujourd'hui : \(Money.format(summary.today, currency: true))",
                "Solde final : \(Money.format(summary.final, currency: true))",
            ])
            .overlay(alignment: .trailing) {
                Button("Rapprocher…") { reconciling = true }.buttonStyle(Win95ButtonStyle()).padding(.trailing, 6)
            }
        }
        .onAppear(perform: reload)
        .onChange(of: account.transactions.count) { reload() }
        .sheet(item: $editing, onDismiss: reload) { t in TransactionEditor(transaction: t) }
        .sheet(isPresented: $reconciling, onDismiss: reload) { ReconcileSheet(account: account, clearedCents: summary.cleared) }
        .confirmationDialog("Supprimer cette opération ?", isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } })) {
            Button("Supprimer", role: .destructive) { if let id = pendingDelete { delete(id) }; pendingDelete = nil }
            Button("Annuler", role: .cancel) { pendingDelete = nil }
        } message: { Text("Cette action est définitive.") }
        .alert("Opération rapprochée", isPresented: $reconciledAlert) {
            Button("OK") {}
        } message: { Text("Cette opération est rapprochée : ouvrez-la avec « Modifier… » et cochez « Modifier quand même » pour la supprimer.") }
        .alert("Erreur", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("OK") {}
        } message: { Text(errorMessage ?? "") }
    }

    private func askDelete(_ id: UUID) {
        guard let t = byID[id] else { return }
        if t.status == .reconciled { reconciledAlert = true } else { pendingDelete = id }
    }

    private func delete(_ id: UUID) {
        guard let t = byID[id] else { return }
        do { try TransactionStore.delete(t, context: context); reload() } catch { errorMessage = error.localizedDescription }
    }
}
