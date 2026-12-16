import SwiftUI

/// Feuille « Mettre de côté » (complétée à la tâche 8).
struct SaveAsideSheet: View {
    var month: ReportMonth
    var amountCents: Int
    @Environment(\.dismiss) private var dismiss
    var body: some View { Button("Fermer") { dismiss() }.padding(20) }
}
