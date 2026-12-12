import Observation
import SwiftUI

/// Ordres envoyés par la barre d'outils et le menu « Opérations » au registre affiché
/// (chaque compteur incrémenté = un ordre).
@MainActor @Observable
final class RegisterCommands {
    var newTransaction = 0
    var toggleCleared = 0
    var reconcile = 0
}

extension FocusedValues {
    /// Ordres du registre de la fenêtre active ; nil quand aucun compte n'est affiché.
    @Entry var registerCommands: RegisterCommands?
}

/// Menu « Opérations » : porte les raccourcis clavier, qui restent actifs même si l'utilisateur retire les
/// boutons de la barre d'outils. Grisé quand aucun compte n'est affiché.
struct RegisterMenuCommands: Commands {
    @FocusedValue(\.registerCommands) private var commands

    var body: some Commands {
        CommandMenu("Opérations") {
            Button("Nouvelle opération") { commands?.newTransaction += 1 }
                .keyboardShortcut("n", modifiers: .command)
                .disabled(commands == nil)
            Button("Pointer / dépointer") { commands?.toggleCleared += 1 }
                .keyboardShortcut("k", modifiers: .command)
                .disabled(commands == nil)
            Divider()
            Button("Rapprocher…") { commands?.reconcile += 1 }
                .disabled(commands == nil)
        }
    }
}
