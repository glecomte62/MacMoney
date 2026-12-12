import Foundation
import Observation

/// Adresse de retour reçue par l'app (schéma macmoney://) après l'autorisation à la banque.
@MainActor @Observable
final class BankCallback {
    static let shared = BankCallback()
    var url: URL?
}
