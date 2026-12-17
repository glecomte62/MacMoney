import AppKit
import Observation
import SwiftUI

/// Ordres envoyés par la barre d'outils et le menu « Opérations » au registre affiché
/// (chaque compteur incrémenté = un ordre).
@MainActor @Observable
final class RegisterCommands {
    var newTransaction = 0
    var toggleCleared = 0
    var reconcile = 0
    var duplicate = 0
    var copy = 0
    var paste = 0
    /// Fichier › Imprimer… (⌘P) : imprime le registre affiché.
    var print = 0
    /// Opération à montrer (sélectionnée) dans le registre de son compte, demandée depuis un autre écran (Rapports).
    var reveal: UUID?
}

/// Copier / Coller du menu Édition : sur l'opération quand le registre (un tableau) a le focus, sinon l'action
/// habituelle envoyée au champ actif (texte de la fiche, d'une feuille…).
@MainActor
enum EditRouting {
    static func targetsRegister(firstResponder: NSResponder?, registerShown: Bool) -> Bool {
        registerShown && firstResponder is NSTableView
    }

    static func perform(_ action: Selector, register: (RegisterCommands) -> Void, commands: RegisterCommands?) {
        if let commands, targetsRegister(firstResponder: NSApp.keyWindow?.firstResponder, registerShown: true) {
            register(commands)
        } else {
            NSApp.sendAction(action, to: nil, from: nil)
        }
    }
}

extension FocusedValues {
    /// Ordres du registre de la fenêtre active ; nil quand aucun compte n'est affiché.
    @Entry var registerCommands: RegisterCommands?
}

/// Fichier › Nouveau plan de paiement… : ouvre l'écran des plans et la feuille de création.
struct NewPaymentPlanAction {
    var run: () -> Void
    func callAsFunction() { run() }
}

extension FocusedValues {
    @Entry var newPaymentPlan: NewPaymentPlanAction?
}

/// Menu « Opérations » : porte les raccourcis clavier, qui restent actifs même si l'utilisateur retire les
/// boutons de la barre d'outils. Grisé quand aucun compte n'est affiché.
struct RegisterMenuCommands: Commands {
    @FocusedValue(\.registerCommands) private var commands
    @FocusedValue(\.newPaymentPlan) private var newPaymentPlan

    var body: some Commands {
        CommandGroup(after: .newItem) {
            Button("Nouveau plan de paiement…") { newPaymentPlan?() }
                .disabled(newPaymentPlan == nil)
        }
        CommandGroup(replacing: .printItem) {
            Button("Imprimer le registre…") { commands?.print += 1 }
                .keyboardShortcut("p", modifiers: .command)
                .disabled(commands == nil)
        }
        CommandGroup(replacing: .pasteboard) {
            Button("Couper") { NSApp.sendAction(#selector(NSText.cut(_:)), to: nil, from: nil) }
                .keyboardShortcut("x", modifiers: .command)
            Button("Copier") { EditRouting.perform(#selector(NSText.copy(_:)), register: { $0.copy += 1 }, commands: commands) }
                .keyboardShortcut("c", modifiers: .command)
            Button("Coller") { EditRouting.perform(#selector(NSText.paste(_:)), register: { $0.paste += 1 }, commands: commands) }
                .keyboardShortcut("v", modifiers: .command)
            Button("Supprimer") { NSApp.sendAction(#selector(NSText.delete(_:)), to: nil, from: nil) }
            Button("Tout sélectionner") { NSApp.sendAction(#selector(NSText.selectAll(_:)), to: nil, from: nil) }
                .keyboardShortcut("a", modifiers: .command)
        }
        CommandMenu("Opérations") {
            Button("Nouvelle opération") { commands?.newTransaction += 1 }
                .keyboardShortcut("n", modifiers: .command)
                .disabled(commands == nil)
            Button("Pointer / dépointer") { commands?.toggleCleared += 1 }
                .keyboardShortcut("k", modifiers: .command)
                .disabled(commands == nil)
            Button("Dupliquer l'opération") { commands?.duplicate += 1 }
                .keyboardShortcut("d", modifiers: .command)
                .disabled(commands == nil)
            Divider()
            Button("Rapprocher…") { commands?.reconcile += 1 }
                .disabled(commands == nil)
        }
    }
}
