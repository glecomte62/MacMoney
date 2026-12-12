import SwiftData
import SwiftUI

/// Ce qu'affiche la partie droite de la fenêtre.
enum Destination: Hashable {
    case home, account(String), importer, fixedCharges, scheduled, budget, reports

    var title: String {
        switch self {
        case .home: "Accueil"
        case .account: "Compte"
        case .importer: "Importer"
        case .fixedCharges: "Charges fixes"
        case .scheduled: "Échéances"
        case .budget: "Budget"
        case .reports: "Rapports"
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
        }
    }

    /// Écrans construits dans ce plan ; les autres arrivent avec les plans suivants.
    var isAvailable: Bool {
        switch self {
        case .home, .account, .importer: true
        default: false
        }
    }

    static let navigation: [Destination] = [.home, .fixedCharges, .scheduled, .budget, .reports]
}
