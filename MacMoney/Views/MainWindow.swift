import SwiftData
import SwiftUI

/// Ce qu'affiche la partie droite de la fenêtre.
enum Destination: Hashable {
    case home, account(String), importer, fixedCharges, scheduled, paymentPlans, budget, reports, categories, rules, backups

    var title: String {
        switch self {
        case .home: "Accueil"
        case .account: "Compte"
        case .importer: "Importer"
        case .fixedCharges: "Charges fixes"
        case .scheduled: "Échéances"
        case .paymentPlans: "Plans de paiement"
        case .budget: "Budget"
        case .reports: "Rapports"
        case .categories: "Catégories"
        case .rules: "Règles"
        case .backups: "Sauvegardes"
        }
    }

    var symbol: String {
        switch self {
        case .home: "house.fill"
        case .account: "building.columns.fill"
        case .importer: "tray.and.arrow.down.fill"
        case .fixedCharges: "pin.fill"
        case .scheduled: "calendar"
        case .paymentPlans: "calendar.badge.clock"
        case .budget: "chart.bar.fill"
        case .reports: "chart.pie.fill"
        case .categories: "tag.fill"
        case .rules: "wand.and.stars"
        case .backups: "externaldrive.fill.badge.timemachine"
        }
    }

    /// Tous les écrans sont construits.
    var isAvailable: Bool { true }

    static let navigation: [Destination] = [.home, .fixedCharges, .scheduled, .paymentPlans, .budget, .reports, .categories, .rules, .backups]
}

struct MainWindow: View {
    var storeURL: URL
    var backupWarning: String?
    @Environment(\.modelContext) private var context
    @Environment(\.undoManager) private var undoManager
    @Environment(\.theme) private var theme
    @Query(sort: [SortDescriptor(\Account.order), SortDescriptor(\Account.name)]) private var accounts: [Account]
    @State private var destination: Destination = .home
    @State private var commands = RegisterCommands()
    /// Incrémenté quand les données sont remplacées (import) : recrée les écrans qui affichent des objets.
    @State private var dataVersion = 0
    @State private var editingAccount: Account?
    @State private var creatingAccount = false
    @State private var showingBanks = false
    @State private var columns = NavigationSplitViewVisibility.all
    /// Feuille de création d'un plan de paiement (Fichier › Nouveau plan de paiement… ou bouton de l'écran).
    @State private var creatingPlan = false

    private var showsAccount: Bool { if case .account = destination { true } else { false } }

    var body: some View {
        NavigationSplitView(columnVisibility: $columns) {
            SidebarView(destination: $destination, onEditAccount: { editingAccount = $0 }, onNewAccount: { creatingAccount = true })
                .id(dataVersion)
                .navigationSplitViewColumnWidth(min: 210, ideal: 300, max: 640)
                // Bouton système remplacé (ci-dessous) : le sien garde un fond clair illisible sur une barre sombre.
                .toolbar(removing: .sidebarToggle)
        } detail: {
            detail.id(dataVersion)
        }
        .toolbar(id: "main") {
            ToolbarItem(id: "colonne", placement: .navigation) {
                tile("Comptes", "sidebar.left", ToolbarTile.Tint.neutral) {
                    withAnimation { columns = columns == .detailOnly ? .all : .detailOnly }
                }
                .help("Afficher ou masquer la barre latérale")
            }
            .sharedBackgroundVisibility(.hidden)
            ToolbarItem(id: "nouvelle", placement: .primaryAction) {
                // Raccourcis portés par le menu « Opérations » : ils restent actifs si le bouton est retiré.
                tile("Nouvelle", "plus.circle.fill", ToolbarTile.Tint.add) { commands.newTransaction += 1 }
                    .help("Nouvelle opération").disabled(!showsAccount)
            }
            .sharedBackgroundVisibility(.hidden)
            ToolbarItem(id: "pointer", placement: .primaryAction) {
                tile("Pointer", "checkmark.circle.fill", ToolbarTile.Tint.check) { commands.toggleCleared += 1 }
                    .help("Pointer l'opération").disabled(!showsAccount)
            }
            .sharedBackgroundVisibility(.hidden)
            ToolbarItem(id: "rapprocher", placement: .primaryAction) {
                tile("Rapprocher", "scale.3d", ToolbarTile.Tint.reconcile) { commands.reconcile += 1 }
                    .help("Rapprocher le compte avec un relevé").disabled(!showsAccount)
            }
            .sharedBackgroundVisibility(.hidden)
            ToolbarItem(id: "importer", placement: .primaryAction) {
                tile("Importer", "tray.and.arrow.down.fill", ToolbarTile.Tint.importer) { destination = .importer }
                    .help("Importer un relevé ou la base iCompta")
            }
            .sharedBackgroundVisibility(.hidden)
            ToolbarItem(id: "banques", placement: .primaryAction) {
                tile("Banques", "building.columns.fill", ToolbarTile.Tint.bank) { showingBanks = true }
                    .help("Synchroniser les comptes bancaires (Enable Banking)")
            }
            .sharedBackgroundVisibility(.hidden)
            ToolbarItem(id: "compte", placement: .primaryAction, showsByDefault: false) {
                tile("Compte", "folder.fill.badge.plus", ToolbarTile.Tint.account) { creatingAccount = true }
                    .help("Nouveau compte")
            }
            .sharedBackgroundVisibility(.hidden)
        }
        .toolbarBackground(theme.toolbarGradient, for: .windowToolbar)
        .toolbarBackground(.visible, for: .windowToolbar)
        .toolbarColorScheme(theme.palette.toolbarIsDark ? .dark : .light, for: .windowToolbar)
        .background(TitlebarAppearance(dark: theme.palette.toolbarIsDark))
        .background(TitlebarDoubleClick())
        .safeAreaInset(edge: .top, spacing: 0) {
            if let backupWarning {
                Text(backupWarning).font(theme.font(11)).foregroundStyle(theme.palette.debit.color)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(6)
                    .background(theme.palette.paper.color)
            }
        }
        .sheet(item: $editingAccount) { AccountEditorSheet(account: $0) }
        .sheet(isPresented: $creatingAccount) { AccountEditorSheet(account: nil) }
        .sheet(isPresented: $showingBanks) { BanksSheet() }
        // Retour de l'autorisation bancaire (macmoney://enablebanking?code=…) : ouvre « Banques » si besoin.
        .onOpenURL { url in BankCallback.shared.url = url; showingBanks = true }
        // Menu « Opérations » : disponible seulement quand un compte est affiché.
        .focusedSceneValue(\.registerCommands, showsAccount ? commands : nil)
        .focusedSceneValue(\.newPaymentPlan, NewPaymentPlanAction { destination = .paymentPlans; creatingPlan = true })

        // Le gestionnaire d'annulation peut ne pas être encore fourni à la première apparition : réessayé à chaque changement.
        .onChange(of: undoManager.map(ObjectIdentifier.init), initial: true) { context.undoManager = undoManager }
        // Échéances : opérations prévues créées à l'ouverture (jusqu'à l'horizon choisi).
        .task { try? ScheduleEngine.generateAll(context: context) }
        // Compte affiché supprimé : retour à l'accueil plutôt qu'un écran sur un objet disparu.
        .onChange(of: accounts.filter { !$0.isDeleted }.map(\.key)) { _, keys in
            if case .account(let key) = destination, !keys.contains(key) { destination = .home }
        }
    }

    private func tile(_ title: String, _ symbol: String, _ color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) { ToolbarTile(title: title, symbol: symbol, color: color) }
            .buttonStyle(ToolbarTileButtonStyle())
    }

    @ViewBuilder private var detail: some View {
        switch destination {
        case .home:
            HomeView(onOpenAccount: { destination = .account($0) }, onOpenSchedules: { destination = .scheduled }, onOpenFixedCharges: { destination = .fixedCharges }, onOpenBudget: { destination = .budget }, onOpenBanks: { showingBanks = true })
        case .account(let key):
            // Résolu à chaque rendu depuis la requête vivante : jamais un compte supprimé.
            if let a = accounts.first(where: { !$0.isDeleted && $0.key == key }) {
                // Même vue d'un compte à l'autre : le tableau du registre est gardé et seules ses lignes changent
                // (le reconstruire entièrement coûtait l'essentiel du temps d'un changement de compte).
                AccountDetailView(account: a, commands: commands)
            } else {
                ContentUnavailableView("Compte introuvable", systemImage: "questionmark.folder")
            }
        case .importer:
            ImportView(storeURL: storeURL, onDataReplaced: {
                // Les objets d'avant l'import n'existent plus : annuler vers eux corromprait les données.
                context.undoManager?.removeAllActions()
                destination = .home
                dataVersion += 1
            })
        case .categories:
            CategoriesView()
        case .rules:
            RulesView()
        case .backups:
            BackupsView(storeURL: storeURL)
        case .reports:
            ReportsView(storeURL: storeURL, onOpenTransaction: { account, uid in
                commands.reveal = uid
                destination = .account(account.key)
            })
        case .scheduled:
            SchedulesView()
        case .paymentPlans:
            PaymentPlansView(creating: $creatingPlan, onOpenTransaction: { account, uid in
                commands.reveal = uid
                destination = .account(account.key)
            })
        case .fixedCharges:
            FixedChargesView(storeURL: storeURL)
        case .budget:
            BudgetView(onOpenTransaction: { account, uid in
                commands.reveal = uid
                destination = .account(account.key)
            })
        }
    }
}

/// Sur macOS, `toolbarColorScheme` est sans effet : le titre et les boutons « verre » de la barre d'outils suivent
/// l'apparence de la fenêtre (titre sombre, verre pâle sur la barre brune du Livre coloré). On donne donc à la seule
/// barre de titre (qui contient la barre d'outils) l'apparence claire ou sombre qui contraste avec le dégradé du
/// thème ; le contenu de la fenêtre garde l'apparence de l'application. Réappliqué à chaque changement de thème.
private struct TitlebarAppearance: NSViewRepresentable {
    var dark: Bool

    func makeNSView(context: Context) -> NSView { NSView() }

    func updateNSView(_ view: NSView, context: Context) {
        let dark = dark
        // La fenêtre n'est connue qu'une fois la vue installée.
        DispatchQueue.main.async {
            guard let titlebar = view.window?.standardWindowButton(.closeButton)?.superview else { return }
            let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            titlebar.appearance = appearance
            titlebar.superview?.appearance = appearance
        }
    }
}
