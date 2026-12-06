import SwiftData
import SwiftUI

struct ImportView: View {
    var storeURL: URL
    /// Appelé après un import réussi pour que le reste de l'application se rafraîchisse.
    var onDataReplaced: () -> Void = {}
    @Environment(\.modelContext) private var context
    @Query private var accounts: [Account]
    @State private var source = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs/Documents/COMPTES/2023.cdb")
    @State private var report: IComptaImporter.Report?
    @State private var error: String?
    @State private var running = false
    @State private var progress = ""
    @State private var confirmReplace = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Reprendre les données d'iCompta").font(Win95.fontBold)
            Text("Le fichier est copié puis lu ; l'original n'est jamais modifié. Une sauvegarde de la base est faite avant l'import.")
            HStack {
                Text("Fichier :")
                Text(source.path).lineLimit(1).truncationMode(.middle)
                    .padding(.horizontal, 4).padding(.vertical, 2).background(Color.white).win95Bevel(.sunken)
                Button("Choisir…", action: choose).buttonStyle(Win95ButtonStyle()).disabled(running)
            }
            HStack {
                Button(running ? "Import en cours…" : "Importer") { start(replace: false) }
                    .buttonStyle(Win95ButtonStyle()).disabled(running || !accounts.isEmpty)
                if !accounts.isEmpty {
                    Button("Tout remplacer…") { confirmReplace = true }.buttonStyle(Win95ButtonStyle()).disabled(running)
                    Text("La base contient déjà \(accounts.count) compte(s).").foregroundStyle(Win95.darkShadow)
                }
            }
            if running { Text(progress).font(Win95.fontBold) }
            if let error { Text(error).foregroundStyle(Win95.debit) }
            if let report { ReportTable(report: report) }
            Spacer()
        }
        .font(Win95.font)
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .confirmationDialog("Effacer toutes les données de Comptes 95 et réimporter iCompta ?", isPresented: $confirmReplace) {
            Button("Tout remplacer", role: .destructive) { start(replace: true) }
        }
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.init(filenameExtension: "cdb") ?? .data]
        panel.directoryURL = source.deletingLastPathComponent()
        if panel.runModal() == .OK, let url = panel.url { source = url }
    }

    private func start(replace: Bool) {
        guard !running else { return }
        running = true
        error = nil
        report = nil
        progress = "Sauvegarde de la base…"
        Task {
            defer { running = false; progress = "" }
            do {
                try context.save()
                _ = try Backup.run(storeURL: storeURL, reason: "avant-import-icompta")
                progress = "Import en cours (lecture, conversion et contrôle)… cela peut prendre quelques secondes."
                // Laisse l'interface afficher le message avant le travail synchrone.
                try? await Task.sleep(for: .milliseconds(150))
                report = try IComptaImporter.run(source: source, context: context, replaceExisting: replace)
                onDataReplaced()
            } catch IComptaImporter.ImportError.inconsistent(let r) {
                report = r
                error = IComptaImporter.ImportError.inconsistent(r).localizedDescription
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}

private struct ReportTable: View {
    var report: IComptaImporter.Report

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(report.isConsistent ? "Contrôle réussi — comparez les soldes avec ceux d'iCompta."
                                     : "Écarts trouvés — rien n'a été importé.")
                .font(Win95.fontBold).foregroundStyle(report.isConsistent ? Win95.credit : Win95.debit)
            if report.hasWarnings || report.droppedRows > 0 || report.unparseableAmounts > 0 {
                VStack(alignment: .leading, spacing: 2) {
                    if report.droppedRows > 0 {
                        Text("\(report.droppedRows) opération(s) non importée(s) (compte inconnu ou date illisible).").foregroundStyle(Win95.debit)
                    }
                    if report.unparseableAmounts > 0 {
                        Text("\(report.unparseableAmounts) montant(s) illisible(s).").foregroundStyle(Win95.debit)
                    }
                    if report.unknownCategoryRefs > 0 {
                        Text("Avertissement : \(report.unknownCategoryRefs) ventilation(s) avec une catégorie inconnue (importées sans catégorie).")
                    }
                    if report.unlinkedTransfers > 0 {
                        Text("Avertissement : \(report.unlinkedTransfers) virement(s) vers une opération absente ou annulée (importés comme opérations simples).")
                    }
                    if report.adjustedSplits > 0 {
                        Text("Avertissement : \(report.adjustedSplits) opération(s) dont les ventilations ont été ramenées au montant de l'opération.")
                    }
                    if report.sameAccountTransfers > 0 {
                        Text("Avertissement : \(report.sameAccountTransfers) virement(s) dont les deux côtés sont dans le même compte (importés comme opérations simples).")
                    }
                    if report.splitTransfers > 0 {
                        Text("Avertissement : \(report.splitTransfers) virement(s) impliquant une opération ventilée ou en chaîne (non liés).")
                    }
                }
            }
            Text("Ventilations : \(report.importedSplitCount) importée(s) / \(report.sourceSplitCount) dans le fichier.")
            Text("\(report.categories) catégories, \(report.payees) bénéficiaires, \(report.skippedCanceled) opération(s) annulée(s) ignorée(s).")
            Win95Panel(style: .sunken) {
                ScrollView {
                    VStack(spacing: 0) {
                        HStack {
                            Text("Compte").frame(maxWidth: .infinity, alignment: .leading)
                            Text("Opérations").frame(width: 120, alignment: .trailing)
                            Text("Solde du jour").frame(width: 130, alignment: .trailing)
                            Text("État").frame(width: 60)
                        }.font(Win95.fontBold).padding(4).background(Win95.face)
                        ForEach(Array(report.lines.enumerated()), id: \.element.id) { i, l in
                            HStack {
                                Text(l.accountName).frame(maxWidth: .infinity, alignment: .leading)
                                Text("\(l.importedCount) / \(l.sourceCount)").frame(width: 120, alignment: .trailing)
                                Text(Money.format(l.balanceTodayCents, currency: true)).frame(width: 130, alignment: .trailing)
                                Text(l.isConsistent ? "OK" : "ÉCART").foregroundStyle(l.isConsistent ? Win95.credit : Win95.debit).frame(width: 60)
                            }
                            .monospacedDigit().padding(.horizontal, 4).padding(.vertical, 2)
                            .background(i % 2 == 0 ? Win95.ledgerAlt : .white)
                        }
                    }
                }
            }
            .frame(maxHeight: 420)
        }
        .font(Win95.font)
    }
}
