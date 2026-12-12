import SwiftData
import SwiftUI

enum Screen: String, CaseIterable {
    case home, register, fixedCharges, scheduled, budget, reports, importer, accounts

    var title: String {
        switch self {
        case .home: "Accueil"
        case .register: "Registre"
        case .fixedCharges: "Charges fixes"
        case .scheduled: "Échéances"
        case .budget: "Budget"
        case .reports: "Rapports"
        case .importer: "Importer"
        case .accounts: "Comptes"
        }
    }

    var symbol: String {
        switch self {
        case .home: "house.fill"
        case .register: "book.closed.fill"
        case .fixedCharges: "pin.fill"
        case .scheduled: "calendar"
        case .budget: "chart.bar.fill"
        case .reports: "chart.pie.fill"
        case .importer: "tray.and.arrow.down.fill"
        case .accounts: "building.columns.fill"
        }
    }

    /// Écrans disponibles dans ce plan ; les autres arrivent avec les plans suivants.
    var isAvailable: Bool { [.home, .register, .importer, .accounts].contains(self) }
}

struct MainView: View {
    var storeURL: URL
    var backupWarning: String? = nil
    @State private var screen = Screen.register.rawValue
    @State private var selectedAccount: PersistentIdentifier?
    /// Incrémenté quand les données sont remplacées (import) : recrée les écrans qui affichent des objets.
    @State private var dataVersion = 0

    var body: some View {
        VStack(spacing: 0) {
            Win95Toolbar(items: Screen.allCases.map { .init(id: $0.rawValue, title: $0.title, symbol: $0.symbol, enabled: $0.isAvailable) },
                         selection: $screen)
            if let backupWarning {
                Text(backupWarning).foregroundStyle(Win95.debit)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(4).background(Win95.face)
            }
            Group {
                switch Screen(rawValue: screen) ?? .home {
                case .home: HomeView(onOpenAccount: { selectedAccount = $0; screen = Screen.register.rawValue }).id(dataVersion)
                case .register: RegisterContainer(selectedAccount: $selectedAccount).id(dataVersion)
                case .importer: ImportView(storeURL: storeURL, onDataReplaced: { selectedAccount = nil; dataVersion += 1 })
                case .accounts: AccountsView().id(dataVersion)
                default: Color.clear
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Win95.face)
        }
        .font(Win95.font)
    }
}
