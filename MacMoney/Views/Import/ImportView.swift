import SwiftData
import SwiftUI

struct ImportView: View {
    var storeURL: URL
    /// Appelé après un import réussi pour que le reste de l'application se rafraîchisse.
    var onDataReplaced: () -> Void = {}
    @Environment(\.modelContext) private var context
    @Environment(\.theme) private var theme
    @Query private var accounts: [Account]
    @State private var source = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs/Documents/COMPTES/2023.cdb")
    @State private var report: IComptaImporter.Report?
    @State private var error: String?
    @State private var running = false
    @State private var progress = ""
    @State private var confirmReplace = false
    @State private var statementURL: URL?
    @State private var statementResult: String?
    @State private var categoriesResult: String?

    var body: some View {
        let p = theme.palette
        VStack(alignment: .leading, spacing: 12) {
            ThemedTitle(text: "Importer un relevé bancaire")
            Text("Fichier CSV exporté depuis le site ou l'application de votre banque. Les lignes vont dans « À valider » du compte choisi ; les lignes déjà importées sont reconnues.")
            HStack {
                Button("Choisir un relevé…", action: chooseStatement).buttonStyle(ThemedButtonStyle(prominent: true))
                    .disabled(running || accounts.isEmpty)
                if let statementResult { Text(statementResult).foregroundStyle(p.credit.color) }
            }
            Divider().padding(.vertical, 6)
            ThemedTitle(text: "Reprendre les données d'iCompta")
            Text("Le fichier est copié puis lu ; l'original n'est jamais modifié. Une sauvegarde de la base est faite avant l'import.")
            HStack {
                Text("Fichier :")
                Text(source.path).lineLimit(1).truncationMode(.middle)
                    .padding(.horizontal, 5).padding(.vertical, 3).themedFieldBackground()
                Button("Choisir…", action: choose).buttonStyle(ThemedButtonStyle()).disabled(running)
            }
            HStack {
                Button(running ? "Import en cours…" : "Importer") { start(replace: false) }
                    .buttonStyle(ThemedButtonStyle(prominent: true)).disabled(running || !accounts.isEmpty)
                if !accounts.isEmpty {
                    Button("Tout remplacer…") { confirmReplace = true }.buttonStyle(ThemedButtonStyle()).disabled(running)
                    Text("La base contient déjà \(accounts.count) compte(s).").foregroundStyle(p.registerSecondaryText.color)
                }
            }
            HStack {
                Button("Reprendre seulement les catégories", action: importCategories).buttonStyle(ThemedButtonStyle())
                    .disabled(running)
                    .help("Ajoute les catégories d'iCompta qui manquent (hiérarchie, type, couleur), sans toucher aux comptes ni aux opérations.")
                if let categoriesResult { Text(categoriesResult).foregroundStyle(p.credit.color) }
            }
            if running { Text(progress).font(theme.font(12, weight: .semibold)) }
            if let error { Text(error).foregroundStyle(p.debit.color) }
            if let report { ReportTable(report: report) }
            Spacer()
        }
        .font(theme.bodyFont)
        .foregroundStyle(p.registerText.color)
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .themedSurface(.window)
        .navigationTitle("Importer")
        .confirmationDialog("Effacer toutes les données de Mac Money et réimporter iCompta ?", isPresented: $confirmReplace) {
            Button("Tout remplacer", role: .destructive) { start(replace: true) }
        }
        .sheet(item: Binding(get: { statementURL.map(IdentifiedURL.init) }, set: { statementURL = $0?.url })) {
            StatementImportSheet(fileURL: $0.url, onDone: { statementResult = $0 })
        }
    }

    private func chooseStatement() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.commaSeparatedText, .plainText, .init(filenameExtension: "csv") ?? .data]
        panel.allowsOtherFileTypes = true
        if panel.runModal() == .OK, let url = panel.url { statementResult = nil; statementURL = url }
    }

    private func importCategories() {
        error = nil
        categoriesResult = nil
        do {
            try context.save()
            try ImportInbox.backup(context: context, reason: "avant-import-categories-icompta")
            let r = try IComptaCategoryImport.merge(source: source, context: context)
            categoriesResult = r.created == 0
                ? "Toutes les catégories d'iCompta sont déjà là (\(r.alreadyPresent))."
                : "\(r.created) catégorie(s) ajoutée(s), \(r.alreadyPresent) déjà présente(s)."
        } catch {
            self.error = "Catégories non reprises : \(error.localizedDescription)"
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
                try AccountStore.assignMissingKeys(context: context)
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
    @Environment(\.theme) private var theme

    var body: some View {
        let p = theme.palette
        VStack(alignment: .leading, spacing: 4) {
            Text(report.isConsistent ? "Contrôle réussi — comparez les soldes avec ceux d'iCompta."
                                     : "Écarts trouvés — rien n'a été importé.")
                .font(theme.font(12, weight: .semibold)).foregroundStyle((report.isConsistent ? p.credit : p.debit).color)
            if report.droppedRows > 0 {
                Text("\(report.droppedRows) opération(s) non importée(s) (compte inconnu ou date illisible).").foregroundStyle(p.debit.color)
            }
            if report.unparseableAmounts > 0 {
                Text("\(report.unparseableAmounts) montant(s) illisible(s).").foregroundStyle(p.debit.color)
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
            Text("Ventilations : \(report.importedSplitCount) importée(s) / \(report.sourceSplitCount) dans le fichier.")
            Text("\(report.categories) catégories, \(report.payees) bénéficiaires, \(report.skippedCanceled) opération(s) annulée(s) ignorée(s).")
            ScrollView {
                VStack(spacing: 0) {
                    HStack {
                        Text("Compte").frame(maxWidth: .infinity, alignment: .leading)
                        Text("Opérations").frame(width: 120, alignment: .trailing)
                        Text("Solde du jour").frame(width: 130, alignment: .trailing)
                        Text("État").frame(width: 60)
                    }
                    .font(theme.font(12, weight: .semibold)).padding(6)
                    ForEach(Array(report.lines.enumerated()), id: \.element.id) { i, l in
                        HStack {
                            Text(l.accountName).frame(maxWidth: .infinity, alignment: .leading)
                            Text("\(l.importedCount) / \(l.sourceCount)").frame(width: 120, alignment: .trailing)
                            Text(Money.format(l.balanceTodayCents, currency: true)).frame(width: 130, alignment: .trailing)
                            Text(l.isConsistent ? "OK" : "ÉCART").foregroundStyle((l.isConsistent ? p.credit : p.debit).color).frame(width: 60)
                        }
                        .monospacedDigit().padding(.horizontal, 6).padding(.vertical, 3)
                        .background((i % 2 == 0 ? p.paperAlt : p.paper).color)
                    }
                }
            }
            .background(PaperBackground())
            .frame(maxHeight: 420)
        }
    }
}

private struct IdentifiedURL: Identifiable {
    var url: URL
    var id: String { url.path }
}
