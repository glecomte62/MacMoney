import Observation

/// Ordres envoyés par la barre d'outils au registre affiché (chaque compteur incrémenté = un ordre).
@MainActor @Observable
final class RegisterCommands {
    var newTransaction = 0
    var toggleCleared = 0
    var reconcile = 0
}
