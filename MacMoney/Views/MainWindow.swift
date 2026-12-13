import SwiftData
import SwiftUI

/// Ce qu'affiche la partie droite de la fenêtre.
enum Destination: Hashable {
    case home, account(String), importer, fixedCharges, scheduled, budget, reports, categories, rules

    var title: String {
        switch self {
        case .home: "Accueil"
        case .account: "Compte"
        case .importer: "Importer"
        case .fixedCharges: "Charges fixes"
        case .scheduled: "Échéances"
        case .budget: "Budget"
        case .reports: "Rapports"
        case .categories: "Catégories"
        case .rules: "Règles"
        }
    }

    var symbol: String {
        switch self {
        case .home: "house.fill"
        case .account: "building.columns.fill"
        case .importer: "tray.and.arrow.down.fill"
        case .fixedCharges: "pin.fill"
        case .scheduled: "calendar"
        case .budget: "chart.bar.fill"
        case .reports: "chart.pie.fill"
        case .categories: "tag.fill"
        case .rules: "wand.and.stars"
        }
    }

    /// Écrans construits dans ce plan ; les autres arrivent avec les plans suivants.
    var isAvailable: Bool {
        switch self {
        case .home, .account, .importer, .categories, .rules, .reports, .scheduled, .fixedCharges: true
        default: false
        }
    }

    static let navigation: [Destination] = [.home, .fixedCharges, .scheduled, .budget, .reports, .categories, .rules]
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

    private var showsAccount: Bool { if case .account = destination { true } else { false } }

    var body: some View {
        NavigationSplitView(columnVisibility: $columns) {
            SidebarView(destination: $destination, onEditAccount: { editingAccount = $0 }, onNewAccount: { creatingAccount = true })
                .id(dataVersion)
                .navigationSplitViewColumnWidth(min: 210, ideal: 260, max: 380)
                // Bouton système remplacé (ci-dessous) : le sien garde un fond clair illisible sur une barre sombre.
                .toolbar(removing: .sidebarToggle)
        } detail: {
            detail.id(dataVersion)
        }
        .toolbar(id: "main") {
            ToolbarItem(id: "colonne", placement: .navigation) {
                Button {
                    withAnimation { columns = columns == .detailOnly ? .all : .detailOnly }
                } label: { Label("Afficher ou masquer la barre latérale", systemImage: "sidebar.left") }
                    .help("Afficher ou masquer la barre latérale")
            }
            ToolbarItem(id: "nouvelle", placement: .primaryAction) {
                // Raccourcis portés par le menu « Opérations » : ils restent actifs si le bouton est retiré.
                Button { commands.newTransaction += 1 } label: { Label("Nouvelle opération", systemImage: "plus.circle.fill") }
                    .disabled(!showsAccount)
            }
            ToolbarItem(id: "pointer", placement: .primaryAction) {
                Button { commands.toggleCleared += 1 } label: { Label("Pointer", systemImage: "checkmark.circle") }
                    .disabled(!showsAccount)
            }
            ToolbarItem(id: "rapprocher", placement: .primaryAction) {
                Button { commands.reconcile += 1 } label: { Label("Rapprocher", systemImage: "scale.3d") }
                    .disabled(!showsAccount)
            }
            ToolbarItem(id: "importer", placement: .primaryAction) {
                Button { destination = .importer } label: { Label("Importer", systemImage: "tray.and.arrow.down.fill") }
            }
            ToolbarItem(id: "banques", placement: .primaryAction) {
                Button { showingBanks = true } label: { Label("Banques", systemImage: "arrow.triangle.2.circlepath") }
                    .help("Synchroniser les comptes bancaires (Enable Banking)")
            }
            ToolbarItem(id: "compte", placement: .primaryAction, showsByDefault: false) {
                Button { creatingAccount = true } label: { Label("Nouveau compte", systemImage: "folder.badge.plus") }
            }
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
        // Le gestionnaire d'annulation peut ne pas être encore fourni à la première apparition : réessayé à chaque changement.
        .onChange(of: undoManager.map(ObjectIdentifier.init), initial: true) { context.undoManager = undoManager }
        // Échéances : opérations prévues créées à l'ouverture (jusqu'à l'horizon choisi).
        .task { try? ScheduleEngine.generateAll(context: context) }
        // Compte affiché supprimé : retour à l'accueil plutôt qu'un écran sur un objet disparu.
        .onChange(of: accounts.filter { !$0.isDeleted }.map(\.key)) { _, keys in
            if case .account(let key) = destination, !keys.contains(key) { destination = .home }
        }
    }

    @ViewBuilder private var detail: some View {
        switch destination {
        case .home:
            HomeView(onOpenAccount: { destination = .account($0) }, onOpenSchedules: { destination = .scheduled }, onOpenFixedCharges: { destination = .fixedCharges }, onOpenBanks: { showingBanks = true })
        case .account(let key):
            // Résolu à chaque rendu depuis la requête vivante : jamais un compte supprimé.
            if let a = accounts.first(where: { !$0.isDeleted && $0.key == key }) {
                AccountDetailView(account: a, commands: commands).id(a.key)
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
        case .reports:
            ReportsView(storeURL: storeURL)
        case .scheduled:
            SchedulesView()
        case .fixedCharges:
            FixedChargesView(storeURL: storeURL)
        default:
            ContentUnavailableView(destination.title, systemImage: destination.symbol,
                                   description: Text("Arrive dans une prochaine étape."))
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
