import SwiftUI

/// Feuille « Modifier les enveloppes… » (complétée à la tâche 7).
struct EnvelopesEditorSheet: View {
    var proposeOnOpen = false
    @Environment(\.dismiss) private var dismiss
    var body: some View { Button("Fermer") { dismiss() }.padding(20) }
}
