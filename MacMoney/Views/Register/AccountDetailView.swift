import SwiftData
import SwiftUI

struct AccountDetailView: View {
    var account: Account
    var commands: RegisterCommands
    @Environment(\.modelContext) private var context
    @Environment(\.theme) private var theme
    @Environment(AppPreferences.self) private var prefs
    @Environment(DataCache.self) private var cache
    @State private var model = RegisterModel()
    @State private var selection: UUID?
    /// Ligne à faire défiler jusqu'à l'écran (opération ouverte depuis les Rapports).
    @State private var scrollTarget: UUID?
    /// Les plus récentes en premier par défaut.
    @State private var sortOrder = [KeyPathComparator(\RegisterRowData.order, order: .reverse)]
    @State private var search = ""
    @State private var customization = TableColumnCustomization<RegisterRowData>()
    @State private var editingSplits: Transaction?
    @State private var logoRequest: PayeeLogoRequest?
    @State private var reconciling = false
    /// Demande à la fiche d'enregistrer ses modifications avant le rapprochement.
    @State private var flushRequest = 0
    @State private var pendingDelete: UUID?
    @State private var reconciledAlert = false
    @State private var errorMessage: String?
    @State private var dragStart: Double?
    /// Hauteur pendant le glissement ; écrite dans les préférences seulement à la fin.
    @State private var dragHeight: Double?
    @State private var cursorPushed = false
    /// Lignes filtrées et triées, recalculées seulement quand les données, la recherche ou le tri changent.
    @State private var visibleRows: [RegisterRowData] = []
    /// Comptes de prêt : onglet « Amortissement » au lieu du registre.
    @State private var showsAmortization = false
    /// Comptes Placements : panneau « Portefeuille » au lieu du registre.
    @State private var showsPortfolio = false
    @State private var countingCash = false

    var body: some View {
        dialogs(reactions(content))
    }

    private var content: some View {
        VStack(spacing: 0) {
            AccountHeaderView(account: account)
            if account.kind == .cash {
                CashHeaderView(account: account, onCount: { countingCash = true }).id(account.key)
            }
            if account.kind == .investment {
                PortfolioHeaderView(account: account)
                Picker("", selection: $showsPortfolio) {
                    Text("Registre").tag(false)
                    Text("Portefeuille").tag(true)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 280)
                .padding(.vertical, 6)
            }
            if account.kind == .loan {
                Picker("", selection: $showsAmortization) {
                    Text("Opérations").tag(false)
                    Text("Amortissement").tag(true)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 280)
                .padding(.vertical, 6)
            }
            if showsAmortization && account.kind == .loan {
                AmortizationView(account: account).id(account.key)
            } else if showsPortfolio && account.kind == .investment {
                PortfolioView(account: account, onOpenTransaction: { uid in
                    showsPortfolio = false
                    commands.reveal = uid
                })
                .id(account.key)
            } else {
                registerContent
            }
        }
    }

    private var registerContent: some View {
        let s = model.summary
        return VStack(spacing: 0) {
            InboxSection(account: account, onChanged: { reload() }).id(account.key)
            plannedBanner
            RegisterTable(rows: visibleRows, selection: $selection, sortOrder: $sortOrder, customization: $customization,
                          onToggleCleared: toggle, onDelete: askDelete, onValidate: validate,
                          onCopy: copy, onPaste: paste, onDuplicate: duplicate,
                          canPaste: { TransactionClipboard.pending() != nil }, onMove: move,
                          onPayeeLogo: { id in logoRequest = visibleRows.first { $0.id == id }.map { PayeeLogoRequest(payee: $0.payee) } },
                          scrollTarget: $scrollTarget)
                .overlay {
                    if model.rows.isEmpty && account.pendingCount == 0 {
                        EmptyStateView(title: "Aucune opération",
                                       message: "⌘N (menu « Opérations ») pour saisir la première.",
                                       value: account.kind == .cash ? 5 : 10)
                            .allowsHitTesting(false)
                    }
                }
            if prefs.inspectorVisible {
                resizeHandle
                TransactionInspector(account: account, transaction: selection.flatMap { model.byID[$0] },
                                     revision: model.revision,
                                     onSaved: { _ in reload() },
                                     onEditSplits: { editingSplits = $0 },
                                     onError: { errorMessage = $0 },
                                     flushRequest: flushRequest,
                                     onFlushed: { saved in if saved { reconciling = true } })
                    // Fiche neuve pour chaque compte (saisie en cours jamais reportée sur un autre compte).
                    .id(account.key)
                    .frame(height: dragHeight ?? prefs.inspectorHeight)
            }
            ThemedStatusBar(cells: [
                "Pointé : \(Money.format(s.cleared, currency: true))",
                "\(s.unclearedCount) à pointer",
                "Aujourd'hui : \(Money.format(s.today, currency: true))",
                "Solde final : \(Money.format(s.final, currency: true))",
            ] + loanCells, trailing: AnyView(HStack {
                Toggle("Échéances (\(plannedCount))", isOn: Binding(get: { prefs.showPlannedInRegister },
                                                                    set: { prefs.showPlannedInRegister = $0 }))
                    .toggleStyle(.checkbox)
                    .help("Afficher les opérations prévues (échéances non encore validées)")
                Button(prefs.inspectorVisible ? "Masquer la fiche" : "Afficher la fiche") { prefs.inspectorVisible.toggle() }
                    .buttonStyle(ThemedButtonStyle())
                Button("Rapprocher…", action: startReconcile).buttonStyle(ThemedButtonStyle())
            }))
        }
    }

    /// Chargement, recherche, tri, commandes du menu et annulation.
    private func reactions(_ view: some View) -> some View {
        view
        .navigationTitle(account.name)
        // Le nom est déjà en tête du registre (avec le logo) : pas de second titre dans la barre d'outils.
        // Le titre reste celui de la fenêtre (menu Fenêtre, Mission Control).
        .toolbar(removing: .title)
        .searchable(text: $search, placement: .toolbar, prompt: "Rechercher dans le compte")
        .onAppear {
            customization = prefs.columnCustomization(forAccount: account.key)
            reload(fresh: false)
        }
        .onChange(of: account.key) { switchedAccount() }
        .onChange(of: search) { updateVisibleRows() }
        .onChange(of: sortOrder) { updateVisibleRows() }
        .onChange(of: prefs.showPlannedInRegister) { updateVisibleRows() }
        .onChange(of: customization) { prefs.setColumnCustomization(customization, forAccount: account.key) }
        // Opérations modifiées ailleurs (synchro, import, autre fenêtre) : vérifié à chaque enregistrement de la base.
        // Le registre est relu depuis le cache : recalculé une fois par enregistrement, y compris quand l'autre côté
        // d'un virement ou une catégorie a changé ailleurs.
        .onChange(of: cache.generation) { reload(fresh: false) }
        // ⌘Z / ⇧⌘Z : le registre est un instantané, relu après chaque annulation ou rétablissement.
        // Seulement le gestionnaire des données (pas l'annulation de frappe dans un champ).
        .onReceive(NotificationCenter.default.publisher(for: .NSUndoManagerDidUndoChange)) { reloadAfterUndo($0) }
        .onReceive(NotificationCenter.default.publisher(for: .NSUndoManagerDidRedoChange)) { reloadAfterUndo($0) }
        .onChange(of: commands.newTransaction) { selection = nil; prefs.inspectorVisible = true }
        .onChange(of: commands.toggleCleared) { if let id = selection { toggle(id) } }
        .onChange(of: commands.reconcile) { startReconcile() }
        .onChange(of: commands.duplicate) { if let id = selection { duplicate(id) } }
        // ⌘C / ⌘V quand le registre a le focus (menu Édition, voir `EditRouting`).
        .onChange(of: commands.copy) { if let id = selection { copy(id) } }
        .onChange(of: commands.paste) { paste() }
        .onChange(of: commands.print) { printRegister() }
        // Opération demandée depuis les Rapports : recherche effacée, échéances affichées si besoin, sélectionnée.
        .onChange(of: commands.reveal, initial: true) { revealRequested() }
    }

    /// Feuilles, confirmation de suppression et alertes.
    private func dialogs(_ view: some View) -> some View {
        view
        .sheet(isPresented: $countingCash) { WalletCountSheet(account: account) }
        .sheet(item: $editingSplits, onDismiss: { reload() }) { SplitEditorSheet(transaction: $0) }
        .sheet(item: $logoRequest) { PayeeLogoSheet(payee: $0.payee) }
        .sheet(isPresented: $reconciling, onDismiss: { reload() }) { ReconcileSheet(account: account, clearedCents: model.summary.cleared) }
        .confirmationDialog("Supprimer cette opération ?",
                            isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } })) {
            Button("Supprimer", role: .destructive) { if let id = pendingDelete { delete(id) }; pendingDelete = nil }
            Button("Annuler", role: .cancel) { pendingDelete = nil }
        } message: { Text("Cette action est définitive.") }
        .alert("Opération rapprochée", isPresented: $reconciledAlert) {
            Button("OK") {}
        } message: { Text("Cette opération est rapprochée : cochez « Modifier quand même » dans la fiche, puis « Ventiler… » pour la supprimer.") }
        .alert("Erreur", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("OK") {}
        } message: { Text(errorMessage ?? "") }
    }

    private var plannedCount: Int { model.rows.filter(\.isPlanned).count }

    /// Échéances arrivées à date et non validées : signalées même quand les échéances sont masquées.
    @ViewBuilder private var plannedBanner: some View {
        let arrived = RegisterModel.arrivedPlanned(model.rows)
        if !arrived.isEmpty {
            HStack(spacing: 10) {
                Image(systemName: "calendar.badge.exclamationmark").foregroundStyle(Color(red: 0.85, green: 0.55, blue: 0.10))
                Text("\(arrived.count) échéance(s) arrivée(s), non comptée(s) dans le solde tant qu'elle(s) ne sont pas validée(s).")
                    .font(theme.font(12)).foregroundStyle(theme.palette.registerText.color)
                Spacer()
                if !prefs.showPlannedInRegister {
                    Button("Afficher") { prefs.showPlannedInRegister = true }.buttonStyle(ThemedButtonStyle())
                }
                Button("Tout valider") { arrived.forEach { validate($0.id) } }.buttonStyle(ThemedButtonStyle())
            }
            .padding(.horizontal, 12).padding(.vertical, 6)
            .background(Color(red: 0.98, green: 0.90, blue: 0.70).opacity(0.55))
        }
    }

    private func validate(_ id: UUID) {
        guard let t = model.byID[id], t.isPlanned else { return }
        do { try ScheduleEngine.validate(t, context: context) } catch { context.rollback(); errorMessage = error.localizedDescription }
        reload()
    }

    /// Cellule « Capital restant dû » d'un prêt dont les conditions sont saisies.
    private var loanCells: [String] {
        AccountBalance.remainingPrincipal(account).map { ["Capital restant dû : \(Money.format($0, currency: true))"] } ?? []
    }

    /// Poignée de redimensionnement de la fiche ; la hauteur est mémorisée dans les préférences.
    private var resizeHandle: some View {
        Rectangle()
            .fill(theme.palette.fieldBorder.color.opacity(0.6))
            .frame(height: 5)
            .contentShape(Rectangle())
            .onHover { inside in
                if inside, !cursorPushed { NSCursor.resizeUpDown.push(); cursorPushed = true }
                else if !inside, cursorPushed { NSCursor.pop(); cursorPushed = false }
            }
            .onDisappear { if cursorPushed { NSCursor.pop(); cursorPushed = false } }
            .gesture(DragGesture(coordinateSpace: .global)
                .onChanged { v in
                    let start = dragStart ?? prefs.inspectorHeight
                    dragStart = start
                    dragHeight = AppPreferences.clampedInspectorHeight(start - v.translation.height)
                }
                .onEnded { _ in
                    if let h = dragHeight { prefs.inspectorHeight = h }
                    dragStart = nil
                    dragHeight = nil
                })
    }

    /// Le rapprochement part des données enregistrées : la fiche enregistre d'abord sa saisie en cours
    /// et le rapprochement ne s'ouvre que si cet enregistrement a réussi.
    private func startReconcile() {
        if prefs.inspectorVisible { flushRequest += 1 } else { reconciling = true }
    }

    private func reloadAfterUndo(_ note: Notification) {
        guard let manager = context.undoManager, (note.object as AnyObject?) === manager else { return }
        reload()
    }

    /// Autre compte affiché dans la même vue : tout ce qui était propre au compte précédent est remis à zéro.
    private func switchedAccount() {
        selection = nil
        scrollTarget = nil
        search = ""
        sortOrder = [KeyPathComparator(\RegisterRowData.order, order: .reverse)]
        customization = prefs.columnCustomization(forAccount: account.key)
        editingSplits = nil
        reconciling = false
        pendingDelete = nil
        reconciledAlert = false
        dragStart = nil
        dragHeight = nil
        showsAmortization = false
        showsPortfolio = false
        countingCash = false
        reload(fresh: false)
        // Le tableau est gardé d'un compte à l'autre : on repart du haut (opérations les plus récentes).
        scrollTarget = visibleRows.first?.id
    }

    /// `fresh` vrai (par défaut) : après une modification faite ici, recalculé même si la base n'a pas encore été
    /// enregistrée ; faux : à l'ouverture du compte, repris du cache si la base n'a pas changé depuis.
    private func reload(fresh: Bool = true) {
        model.reload(account: account, context: context, cache: cache, fresh: fresh)
        updateVisibleRows()
        revealRequested()
    }

    private func revealRequested() {
        guard let uid = commands.reveal, model.byID[uid] != nil else { return }
        commands.reveal = nil
        if !search.isEmpty { search = "" }
        updateVisibleRows()
        selection = uid
        scrollTarget = uid
        prefs.inspectorVisible = true
    }

    private func updateVisibleRows() {
        var rows = RegisterModel.filter(model.rows, query: search, showPlanned: prefs.showPlannedInRegister).sorted(using: sortOrder)
        for i in rows.indices { rows[i].stripe = i % 2 == 1 }
        visibleRows = rows
    }

    /// Imprime les lignes affichées (tri, recherche et échéances comme à l'écran).
    private func printRegister() {
        let header = RegisterPrint.Header(account: account.name, bank: account.bankDisplayName, search: search,
                                          summary: model.summary, printed: Date())
        do { try RegisterPrint.run(header: header, rows: visibleRows, theme: theme) } catch {
            errorMessage = "Impression impossible : \(error.localizedDescription)"
        }
    }

    private func toggle(_ id: UUID) {
        guard let t = model.byID[id] else { return }
        TransactionStore.toggleCleared(t)
        do { try context.save() } catch { context.rollback(); errorMessage = error.localizedDescription }
        reload()
    }

    /// Copie l'opération (mémoire de l'app + texte dans le presse-papiers du système).
    private func copy(_ id: UUID) {
        guard let t = model.byID[id] else { return }
        TransactionClipboard.copy(t, context: context)
    }

    /// Colle la dernière opération copiée dans ce compte, datée d'aujourd'hui (même date pour Dupliquer), et la
    /// sélectionne : la fiche permet aussitôt de changer la date, le montant, la ventilation…
    private func paste() { paste(date: Date()) }

    private func paste(date: Date?) {
        guard let copied = TransactionClipboard.pending() else { return }
        do {
            let t = try TransactionClipboard.paste(copied, into: account, date: date, context: context)
            reload()
            selection = t.uid
            prefs.inspectorVisible = true
        } catch { errorMessage = error.localizedDescription }
    }

    /// Glisser-déposer : seulement dans l'ordre du livre (tri par défaut ou par date), sans recherche.
    private func move(_ id: UUID, to offset: Int) {
        guard let t = model.byID[id] else { return }
        guard search.isEmpty, let sort = sortOrder.first,
              sort.keyPath == \RegisterRowData.order || sort.keyPath == \RegisterRowData.date else {
            errorMessage = "Pour déplacer une opération, triez le registre par date (clic sur l'en-tête Date) et videz la recherche."
            return
        }
        let book = account.transactions.map { RegisterReorder.Item(id: $0.uid, date: $0.date, sortIndex: $0.sortIndex) }
        guard let result = RegisterReorder.move(id, book: book, shown: visibleRows.map(\.id), offset: offset,
                                                descending: sort.order == .reverse) else { return }
        do {
            try TransactionStore.move(t, to: result, context: context)
            reload()
            selection = id
        } catch {
            reload()
            errorMessage = error.localizedDescription
        }
    }

    private func duplicate(_ id: UUID) {
        copy(id)
        paste(date: nil)
    }

    private func askDelete(_ id: UUID) {
        guard let t = model.byID[id] else { return }
        if t.status == .reconciled { reconciledAlert = true } else { pendingDelete = id }
    }

    private func delete(_ id: UUID) {
        guard let t = model.byID[id] else { return }
        do {
            try TransactionStore.delete(t, context: context)
            if selection == id { selection = nil }
            reload()
        } catch { errorMessage = error.localizedDescription }
    }
}
