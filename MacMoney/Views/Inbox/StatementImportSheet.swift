import SwiftData
import SwiftUI

/// Import d'un relevé CSV : compte, colonnes (devinées, modifiables), aperçu, puis mise dans « À valider ».
struct StatementImportSheet: View {
    var fileURL: URL
    var onDone: (String) -> Void
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme
    @Query(sort: [SortDescriptor(\Account.order), SortDescriptor(\Account.name)]) private var accounts: [Account]
    @State private var text = ""
    @State private var rows: [[String]] = []
    @State private var profile = StatementProfile()
    @State private var accountKey = ""
    @State private var error: String?
    @State private var loaded = false

    private var parsed: (lines: [ImportLine], skipped: Int) { StatementProfile.lines(rows, profile: profile) }
    private var width: Int { rows.prefix(30).map(\.count).max() ?? 0 }
    private var selectableAccounts: [Account] { accounts.filter { !$0.hidden && $0.kind != .loan } }

    var body: some View {
        let p = theme.palette
        let result = parsed
        VStack(alignment: .leading, spacing: 10) {
            ThemedTitle(text: "Relevé : \(fileURL.lastPathComponent)")
            settings
            Divider()
            Text("Aperçu — \(result.lines.count) ligne(s) lisible(s)" + (result.skipped > 0 ? ", \(result.skipped) écartée(s) (date ou montant illisible)" : ""))
                .font(theme.font(12, weight: .semibold))
            preview(result.lines)
            if let error { Text(error).foregroundStyle(p.debit.color) }
            HStack {
                Text("Les lignes vont dans « À valider » du compte : rien n'entre au registre sans votre accord.")
                    .font(theme.font(11)).foregroundStyle(p.registerSecondaryText.color)
                Spacer()
                Button("Annuler") { dismiss() }.keyboardShortcut(.cancelAction).buttonStyle(ThemedButtonStyle())
                Button("Mettre dans « À valider »") { start(result.lines) }.keyboardShortcut(.defaultAction)
                    .buttonStyle(ThemedButtonStyle(prominent: true))
                    .disabled(result.lines.isEmpty || account == nil)
            }
        }
        .font(theme.bodyFont)
        .foregroundStyle(p.registerText.color)
        .padding(16).frame(width: 800)
        .themedSurface(.inspector)
        .onAppear(perform: load)
        .onChange(of: accountKey) { applySavedProfile() }
    }

    private var account: Account? { accounts.first { $0.key == accountKey } }

    private var settings: some View {
        Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 6) {
            GridRow {
                Text("Compte")
                Picker("", selection: $accountKey) {
                    ForEach(selectableAccounts) { Text($0.name).tag($0.key) }
                }
                .labelsHidden().frame(width: 260)
                Text("Séparateur")
                Picker("", selection: Binding(get: { profile.separator }, set: { profile.separator = $0; reparse() })) {
                    Text("point-virgule").tag(";")
                    Text("virgule").tag(",")
                    Text("tabulation").tag("\t")
                }
                .labelsHidden().frame(width: 150)
            }
            GridRow {
                Text("Date")
                columnPicker($profile.dateColumn)
                Text("Format")
                Picker("", selection: $profile.dateOrder) {
                    ForEach(StatementProfile.DateOrder.allCases) { Text($0.label).tag($0) }
                }
                .labelsHidden().frame(width: 150)
            }
            GridRow {
                Text("Montant")
                Picker("", selection: Binding(get: { profile.amountColumn != nil }, set: { signed in
                    if signed { profile.amountColumn = profile.amountColumn ?? profile.debitColumn ?? 0; profile.debitColumn = nil; profile.creditColumn = nil }
                    else { profile.debitColumn = profile.amountColumn; profile.amountColumn = nil }
                })) {
                    Text("une colonne signée").tag(true)
                    Text("débit et crédit").tag(false)
                }
                .labelsHidden().frame(width: 260)
                Toggle("Première ligne = titres", isOn: $profile.hasHeader).gridCellColumns(2)
            }
            GridRow {
                if profile.amountColumn != nil {
                    Text("Colonne")
                    optionalColumnPicker($profile.amountColumn, allowsNone: false)
                    Color.clear.frame(height: 1).gridCellColumns(2)
                } else {
                    Text("Débit")
                    optionalColumnPicker($profile.debitColumn, allowsNone: true)
                    Text("Crédit")
                    optionalColumnPicker($profile.creditColumn, allowsNone: true)
                }
            }
            GridRow {
                Text("Bénéficiaire")
                optionalColumnPicker(listBinding(\.payeeColumns, at: 0), allowsNone: true)
                Text("Complément")
                optionalColumnPicker(listBinding(\.payeeColumns, at: 1), allowsNone: true)
            }
            GridRow {
                Text("Communication")
                optionalColumnPicker(listBinding(\.memoColumns, at: 0), allowsNone: true)
                Text("Référence")
                optionalColumnPicker($profile.referenceColumn, allowsNone: true)
            }
        }
    }

    private func columnName(_ i: Int) -> String {
        let head = profile.hasHeader ? (rows.first.flatMap { i < $0.count ? $0[i] : nil } ?? "") : ""
        let sampleRow = rows.dropFirst(profile.hasHeader ? 1 : 0).first
        let sample = sampleRow.flatMap { i < $0.count ? $0[i] : nil } ?? ""
        let title = head.isEmpty ? "Colonne \(i + 1)" : head
        return sample.isEmpty ? title : "\(title) — \(sample.prefix(24))"
    }

    private func columnPicker(_ binding: Binding<Int>) -> some View {
        Picker("", selection: binding) {
            ForEach(0..<max(width, 1), id: \.self) { Text(columnName($0)).tag($0) }
        }
        .labelsHidden().frame(width: 260)
    }

    private func optionalColumnPicker(_ binding: Binding<Int?>, allowsNone: Bool) -> some View {
        Picker("", selection: binding) {
            if allowsNone { Text("—").tag(Int?.none) }
            ForEach(0..<max(width, 1), id: \.self) { Text(columnName($0)).tag(Int?.some($0)) }
        }
        .labelsHidden().frame(width: 260)
    }

    /// Élément `index` d'une liste de colonnes, vu comme une colonne facultative.
    private func listBinding(_ path: WritableKeyPath<StatementProfile, [Int]>, at index: Int) -> Binding<Int?> {
        Binding(get: { index < profile[keyPath: path].count ? profile[keyPath: path][index] : nil },
                set: { value in
                    var list = profile[keyPath: path]
                    while list.count <= index { list.append(-1) }
                    list[index] = value ?? -1
                    profile[keyPath: path] = list.filter { $0 >= 0 }
                })
    }

    private func preview(_ lines: [ImportLine]) -> some View {
        let p = theme.palette
        return VStack(spacing: 0) {
            ForEach(Array(lines.prefix(8).enumerated()), id: \.offset) { i, l in
                HStack {
                    Text(Day.format(l.date)).monospacedDigit().frame(width: 70, alignment: .leading)
                    Text(l.payee).lineLimit(1).frame(width: 260, alignment: .leading)
                    Text(l.memo).lineLimit(1).foregroundStyle(p.registerSecondaryText.color).frame(maxWidth: .infinity, alignment: .leading)
                    Text(Money.format(l.amountCents, currency: true)).monospacedDigit()
                        .foregroundStyle((l.amountCents < 0 ? p.debit : p.credit).color).frame(width: 110, alignment: .trailing)
                }
                .font(theme.font(12))
                .padding(.horizontal, 8).padding(.vertical, 3)
                .background((i % 2 == 0 ? p.paperAlt : p.paper).color)
            }
            if lines.isEmpty {
                Text("Aucune ligne lisible avec ces colonnes.").foregroundStyle(p.registerSecondaryText.color).padding(12)
            }
        }
        .background(PaperBackground())
        .frame(minHeight: 120, alignment: .top)
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        guard let data = try? Data(contentsOf: fileURL), let decoded = CSVText.decode(data) else {
            error = "Fichier illisible."
            return
        }
        text = decoded
        let sep = CSVText.guessSeparator(decoded)
        rows = CSVText.parse(decoded, separator: sep)
        profile = StatementProfile.guess(rows, separator: sep)
        accountKey = selectableAccounts.first?.key ?? ""
        applySavedProfile()
    }

    /// Profil mémorisé du compte, s'il convient à ce fichier (même séparateur, colonnes présentes, lignes lisibles).
    private func applySavedProfile() {
        guard let saved = StatementProfile.load(forAccount: accountKey), saved.separator == profile.separator,
              saved.dateColumn < width, !StatementProfile.lines(rows, profile: saved).lines.isEmpty else { return }
        profile = saved
    }

    private func reparse() {
        rows = CSVText.parse(text, separator: profile.separatorCharacter)
    }

    private func start(_ lines: [ImportLine]) {
        guard let account else { return }
        do {
            try context.save()
            try ImportInbox.backup(context: context, reason: "avant-import-releve")
            let r = try ImportInbox.stage(lines, into: account, origin: .file, context: context)
            profile.save(forAccount: account.key)
            var parts = ["\(r.added) ligne(s) ajoutée(s) dans « À valider » de \(account.name)"]
            if r.alreadyKnown > 0 { parts.append("\(r.alreadyKnown) déjà connue(s)") }
            if r.recognized > 0 { parts.append("\(r.recognized) déjà au registre (reliée(s))") }
            if r.matches > 0 { parts.append("\(r.matches) à rapprocher d'une saisie") }
            if r.duplicates > 0 { parts.append("\(r.duplicates) doublon(s) probable(s)") }
            onDone(parts.joined(separator: ", ") + ".")
            dismiss()
        } catch {
            self.error = "Rien n'a été importé : \(error.localizedDescription)"
        }
    }
}
