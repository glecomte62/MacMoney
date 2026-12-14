import AppKit
import SwiftData
import SwiftUI

/// Écran « Sauvegardes » : sauvegarder maintenant, exporter une copie, restaurer une sauvegarde ou un fichier.
struct BackupsView: View {
    var storeURL: URL
    @Environment(\.modelContext) private var context
    @Environment(\.theme) private var theme
    @State private var entries: [Backup.Entry] = []
    @State private var message: String?
    @State private var error: String?
    @State private var restoring: RestoreChoice?

    /// Ce qui sera restauré (sauvegarde de la liste ou fichier choisi).
    struct RestoreChoice: Identifiable {
        var source: URL
        var title: String
        var id: String { source.path }
    }

    var body: some View {
        let p = theme.palette
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                ThemedTitle(text: "Sauvegardes")
                Text("Mac Money fait une sauvegarde chaque jour (les 30 dernières sont gardées) et avant chaque opération risquée. Les sauvegardes manuelles ne sont jamais effacées automatiquement. Une restauration remplace toute la base : la base actuelle est d'abord sauvegardée (« Avant restauration »), puis Mac Money redémarre.")
                    .foregroundStyle(p.registerSecondaryText.color)
                    .lineLimit(4)
                    .frame(maxWidth: 820, alignment: .leading)
                HStack(spacing: 8) {
                    Button("Sauvegarder maintenant", action: backupNow).buttonStyle(ThemedButtonStyle(prominent: true))
                    Button("Exporter une copie…", action: exportCopy).buttonStyle(ThemedButtonStyle())
                        .help("Enregistre une copie de la base où vous voulez (clé USB, autre disque…)")
                    Button("Restaurer depuis un fichier…", action: chooseFile).buttonStyle(ThemedButtonStyle())
                        .help("Restaure une copie exportée ou un fichier MacMoney.store")
                    Button("Ouvrir le dossier") { NSWorkspace.shared.open(Backup.folderURL(storeURL: storeURL)) }
                        .buttonStyle(ThemedButtonStyle())
                }
                if let message { Text(message).foregroundStyle(p.credit.color) }
                if let error { Text(error).foregroundStyle(p.debit.color) }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            ScrollView {
                Group {
                    if entries.isEmpty {
                        EmptyStateView(title: "Aucune sauvegarde", message: "« Sauvegarder maintenant » en crée une.", value: 50)
                            .frame(minHeight: 300)
                    } else {
                        ReportCard(title: "Sauvegardes (\(entries.count))") {
                            VStack(spacing: 0) {
                                ForEach(Array(entries.enumerated()), id: \.element.id) { i, e in
                                    row(e).background((i % 2 == 1 ? p.paperAlt : p.paper).color)
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 12).padding(.bottom, 12)
                .frame(maxWidth: 900, alignment: .topLeading)
                .frame(maxWidth: .infinity, alignment: .topLeading)
            }
            ThemedStatusBar(cells: ["\(entries.count) sauvegarde\(entries.count > 1 ? "s" : "")",
                                    ByteCountFormatter.string(fromByteCount: entries.reduce(0) { $0 + $1.size }, countStyle: .file)])
        }
        .font(theme.bodyFont)
        .foregroundStyle(p.registerText.color)
        .themedSurface(.window)
        .navigationTitle("Sauvegardes")
        .onAppear(perform: reload)
        .alert(item: $restoring) { choice in
            Alert(title: Text("Restaurer \(choice.title) ?"),
                  message: Text("Toute la base actuelle sera remplacée. Elle est d'abord sauvegardée (« Avant restauration »), vous pourrez donc revenir en arrière. Mac Money va redémarrer."),
                  primaryButton: .destructive(Text("Restaurer et redémarrer")) { restore(choice) },
                  secondaryButton: .cancel(Text("Annuler")))
        }
    }

    private func row(_ e: Backup.Entry) -> some View {
        let p = theme.palette
        return HStack(spacing: 10) {
            Image(systemName: e.reason == "manuelle" ? "hand.raised.fill" : e.reason == "jour" ? "calendar" : "shield.lefthalf.filled")
                .foregroundStyle(theme.accent.color).frame(width: 18)
            Text(Self.dateText(e.date)).monospacedDigit().frame(width: 150, alignment: .leading)
            Text(e.label).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
            Text(ByteCountFormatter.string(fromByteCount: e.size, countStyle: .file)).monospacedDigit()
                .foregroundStyle(p.registerSecondaryText.color).frame(width: 80, alignment: .trailing)
            Button("Restaurer…") { restoring = .init(source: e.folder.appendingPathComponent(storeURL.lastPathComponent),
                                                     title: "la sauvegarde du \(Self.dateText(e.date))") }
                .buttonStyle(ThemedButtonStyle())
            Button { NSWorkspace.shared.activateFileViewerSelecting([e.folder]) } label: { Image(systemName: "folder") }
                .buttonStyle(.borderless).help("Afficher dans le Finder")
            Button { delete(e) } label: { Image(systemName: "trash") }
                .buttonStyle(.borderless).help("Supprimer cette sauvegarde")
        }
        .padding(.horizontal, 10).padding(.vertical, 5 + theme.rowPadding)
    }

    static func dateText(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "fr_FR")
        f.dateFormat = "dd/MM/yyyy 'à' HH:mm"
        return f.string(from: date)
    }

    private func reload() { entries = Backup.list(storeURL: storeURL) }

    /// Enregistre les modifications en cours pour qu'elles soient dans la copie.
    private func saveContext() throws { if context.hasChanges { try context.save() } }

    private func backupNow() {
        do {
            try saveContext()
            try Backup.run(storeURL: storeURL, reason: "manuelle")
            message = "Sauvegarde faite."; error = nil
        } catch { self.error = error.localizedDescription; message = nil }
        reload()
    }

    private func exportCopy() {
        let panel = NSSavePanel()
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"
        panel.nameFieldStringValue = "Mac Money \(f.string(from: Date())).store"
        panel.canCreateDirectories = true
        panel.prompt = "Exporter"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try saveContext()
            try Backup.export(storeURL: storeURL, to: url)
            message = "Copie exportée : \(url.lastPathComponent)"; error = nil
        } catch { self.error = error.localizedDescription; message = nil }
    }

    private func chooseFile() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Restaurer…"
        panel.message = "Choisissez une copie de la base Mac Money (fichier .store)"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        restoring = .init(source: url, title: "« \(url.lastPathComponent) »")
    }

    private func delete(_ e: Backup.Entry) {
        let alert = NSAlert()
        alert.messageText = "Supprimer la sauvegarde du \(Self.dateText(e.date)) ?"
        alert.informativeText = e.label
        alert.addButton(withTitle: "Supprimer")
        alert.addButton(withTitle: "Annuler")
        alert.buttons.first?.hasDestructiveAction = true
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        do { try Backup.delete(e, storeURL: storeURL) } catch { self.error = error.localizedDescription }
        reload()
    }

    private func restore(_ choice: RestoreChoice) {
        do {
            try saveContext()
            try Backup.scheduleRestore(from: choice.source, storeURL: storeURL)
            Relaunch.now()
        } catch {
            self.error = "Restauration impossible : \(error.localizedDescription)"
            message = nil
        }
    }
}

/// Quitte puis relance l'application (la restauration se fait au lancement, base fermée).
enum Relaunch {
    static func now() {
        // Attend la fin de ce processus, puis rouvre l'app avec les mêmes arguments (dossier de données de test, etc.).
        let script = "pid=$1; app=$2; shift 2; while kill -0 \"$pid\" 2>/dev/null; do sleep 0.2; done; "
            + "if [ $# -gt 0 ]; then /usr/bin/open -n \"$app\" --args \"$@\"; else /usr/bin/open \"$app\"; fi"
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", script, "sh", String(ProcessInfo.processInfo.processIdentifier), Bundle.main.bundlePath]
            + CommandLine.arguments.dropFirst()
        try? p.run()
        NSApp.terminate(nil)
    }
}
