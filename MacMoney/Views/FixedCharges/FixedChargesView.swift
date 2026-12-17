import AppKit
import SwiftData
import SwiftUI

/// Écran Charges fixes (remplace FFMO) : grille charges × mois, montant à verser, soldes prévus et réels.
struct FixedChargesView: View {
    var storeURL: URL?
    @Environment(\.modelContext) private var context
    @Environment(\.theme) private var theme
    @Environment(DataCache.self) private var cache
    // Requêtes observées : l'écran se recalcule quand charges, saisies ou réglages changent ; les opérations
    // passent par le cache, vidé à chaque enregistrement (une requête sur toutes les opérations relisait les
    // ~10 000 opérations à chaque affichage de l'écran).
    @Query private var charges: [FixedCharge]
    @Query private var overrides: [FixedChargeMonth]
    @Query private var setups: [FixedChargeYear]
    @Query(sort: [SortDescriptor(\Account.order), SortDescriptor(\Account.name)]) private var accounts: [Account]
    @State private var year = Calendar.current.component(.year, from: Date())
    @State private var editing: EditRequest?
    @State private var selectedCell: CellRef?
    @State private var selectedSummary: SummaryRef?
    @State private var error: String?
    @State private var info: String?
    /// « Réessayer » après un échec de calcul (les échecs ne sont pas gardés : redessiner suffit).
    @State private var retry = 0

    struct EditRequest: Identifiable { var charge: FixedCharge?; let id = UUID() }
    struct CellRef: Hashable { var charge: UUID; var month: Int }
    struct SummaryRef: Hashable { var kind: String; var month: Int }

    static let monthNames = ["janv.", "févr.", "mars", "avr.", "mai", "juin", "juil.", "août", "sept.", "oct.", "nov.", "déc."]
    static let nameWidth: CGFloat = 210
    static let cellWidth: CGFloat = 76

    private var currentMonth: Int? {
        let now = ReportMonth(containing: Date())
        return now.year == year ? now.month : nil
    }

    var body: some View {
        let p = theme.palette
        // Même clé que la carte de l'Accueil : un seul calcul par état de la base.
        let _ = retry
        let attempt = cache.attempt("fixed|\(year)") { try FixedChargeSource.compute(year: year, context: context) }
        let result = try? attempt.get()
        VStack(spacing: 0) {
            header(result)
            if let info { Text(info).font(theme.font(11)).foregroundStyle(p.registerText.color).padding(.horizontal, 12).padding(.bottom, 6).frame(maxWidth: .infinity, alignment: .leading) }
            if let result, !result.charges.isEmpty {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        summaryCards(result)
                        ScrollView(.horizontal) { grid(result).padding(1) }
                        legend
                    }
                    .padding(.horizontal, 12).padding(.bottom, 12)
                }
            } else if case .failure(let failure) = attempt {
                VStack(spacing: 10) {
                    Text("Les charges fixes n'ont pas pu être calculées.").font(theme.font(14, weight: .semibold))
                    Text(failure.localizedDescription).font(theme.font(11)).foregroundStyle(p.registerSecondaryText.color)
                        .textSelection(.enabled)
                    Button("Réessayer") { retry += 1 }.buttonStyle(ThemedButtonStyle())
                }
                .foregroundStyle(p.registerText.color)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                EmptyStateView(title: "Aucune charge fixe",
                               message: "Importez votre feuille FFMO ou créez vos charges (loyer, énergie, assurances…).", value: 100)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            ThemedStatusBar(cells: statusCells(result))
        }
        .themedSurface(.window)
        .navigationTitle("Charges fixes")
        .sheet(item: $editing) { FixedChargeEditorSheet(charge: $0.charge) }
        .alert("Charges fixes", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK") { error = nil }
        } message: { Text(error ?? "") }
    }

    // MARK: - En-tête

    private func header(_ result: FixedChargeSource.Result?) -> some View {
        let p = theme.palette
        return HStack(spacing: 10) {
            ThemedTitle(text: "Charges fixes")
            HStack(spacing: 2) {
                Button { year -= 1 } label: { Image(systemName: "chevron.left") }.buttonStyle(.borderless)
                Text(String(year)).font(theme.font(15, weight: .semibold)).monospacedDigit().frame(width: 48)
                Button { year += 1 } label: { Image(systemName: "chevron.right") }.buttonStyle(.borderless)
            }
            .foregroundStyle(p.registerText.color)
            Spacer()
            Text("Compte des frais fixes").font(theme.font(11)).foregroundStyle(p.registerSecondaryText.color)
            Picker("", selection: Binding(get: { result?.account?.key ?? "" }, set: setAccount)) {
                Text("Aucun").tag("")
                ForEach(accounts) { Text($0.name).tag($0.key) }
            }
            .labelsHidden().frame(width: 190)
            .help("Les opérations de ce compte sont rapprochées des charges ; son solde donne le début de chaque mois.")
            Button("Importer FFMO…", action: importFFMO)
                .buttonStyle(ThemedButtonStyle(prominent: charges.isEmpty))
            Button("Nouvelle charge…") { editing = EditRequest(charge: nil) }
                .buttonStyle(ThemedButtonStyle(prominent: !charges.isEmpty))
        }
        .padding(12)
    }

    private func summaryCards(_ r: FixedChargeSource.Result) -> some View {
        let month = currentMonth ?? 12
        let due = r.charges.compactMap { r.grid[.init(charge: $0.uid.uuidString, month: month)] }.filter { $0.state != .notDue }
        let paid = due.filter { $0.state == .paid || $0.state == .mismatch }.count
        let s = r.summaries[month - 1]
        return HStack(spacing: 10) {
            ReportCard(title: "À verser chaque mois") {
                Text(Money.format(r.monthlyDeposit, currency: true)).font(theme.font(22, weight: .semibold)).monospacedDigit()
                    .foregroundStyle(theme.palette.registerText.color)
                Text("mensuelles + annuelles ÷ 12").font(theme.font(10)).foregroundStyle(theme.palette.registerSecondaryText.color)
            }
            ReportCard(title: "\(Self.monthNames[month - 1].capitalized) \(String(year)) : charges passées") {
                Text("\(paid) / \(due.count)").font(theme.font(22, weight: .semibold)).monospacedDigit()
                    .foregroundStyle(theme.palette.registerText.color)
                Text("Payé \(Money.format(s.paid, currency: true)) sur \(Money.format(s.toPay, currency: true)) prévus")
                    .font(theme.font(10)).foregroundStyle(theme.palette.registerSecondaryText.color)
            }
            ReportCard(title: "Fin de \(Self.monthNames[month - 1])") {
                let end = s.realEnd ?? s.plannedEnd
                Text(Money.format(end, currency: true)).font(theme.font(22, weight: .semibold)).monospacedDigit()
                    .foregroundStyle((end < 0 ? theme.palette.debit : theme.palette.registerText).color)
                Text(s.realEnd == nil ? "prévu" : "réel · prévu \(Money.format(s.plannedEnd, currency: true))")
                    .font(theme.font(10)).foregroundStyle(theme.palette.registerSecondaryText.color)
            }
        }
    }

    // MARK: - Grille

    private func grid(_ r: FixedChargeSource.Result) -> some View {
        let p = theme.palette
        let monthly = r.charges.filter { $0.kind == .monthly }
        let annual = r.charges.filter { $0.kind == .annual }
        return VStack(alignment: .leading, spacing: 0) {
            headerRow
            sectionRow("Mensuelles")
            ForEach(Array(monthly.enumerated()), id: \.element.uid) { i, c in chargeRow(c, r, odd: i % 2 == 1) }
            if !annual.isEmpty {
                sectionRow("Annuelles")
                ForEach(Array(annual.enumerated()), id: \.element.uid) { i, c in chargeRow(c, r, odd: i % 2 == 1) }
            }
            sectionRow("Compte des frais fixes")
            summaryRow("Début du mois", r.summaries.map(\.start), kind: "start", editable: r.account == nil)
            summaryRow("Versement", r.summaries.map(\.deposit), kind: "deposit", editable: true)
            summaryRow("À payer (prévu)", r.summaries.map { -$0.toPay }, kind: "", editable: false)
            summaryRow("Payé (réel)", r.summaries.map { -$0.paid }, kind: "", editable: false)
            summaryRow("Fin de mois prévue", r.summaries.map(\.plannedEnd), kind: "", editable: false)
            summaryRow("Fin de mois réelle", r.summaries.map { $0.realEnd }, kind: "", editable: false, bold: true)
        }
        .font(theme.font(11))
        .foregroundStyle(p.registerText.color)
        .background(p.paper.color)
        .clipShape(RoundedRectangle(cornerRadius: theme.style.cornerRadius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: theme.style.cornerRadius, style: .continuous).strokeBorder(p.fieldBorder.color))
    }

    private var headerRow: some View {
        let p = theme.palette
        return HStack(spacing: 0) {
            Text("Charge").frame(width: Self.nameWidth, alignment: .leading).padding(.leading, 8)
            Text("Prévu").frame(width: Self.cellWidth, alignment: .trailing)
            ForEach(1...12, id: \.self) { m in
                Text(Self.monthNames[m - 1]).frame(width: Self.cellWidth, alignment: .center)
                    .fontWeight(m == currentMonth ? .bold : .regular)
            }
        }
        .padding(.vertical, 5)
        .foregroundStyle(p.registerSecondaryText.color)
        .background(p.paperAlt.color)
    }

    private func sectionRow(_ title: String) -> some View {
        Text(title).font(theme.font(11, weight: .semibold))
            .foregroundStyle(theme.palette.registerSecondaryText.color)
            .padding(.leading, 8).padding(.top, 8).padding(.bottom, 2)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func chargeRow(_ c: FixedCharge, _ r: FixedChargeSource.Result, odd: Bool) -> some View {
        let p = theme.palette
        let planned = c.kind == .monthly ? c.amountCents : c.monthAmounts.values.reduce(0, +)
        return HStack(spacing: 0) {
            HStack(spacing: 5) {
                if let cat = c.category { CategoryIconView(category: cat, size: 10) }
                Text(c.name).lineLimit(1)
            }
            .opacity(c.active ? 1 : 0.45)
            .frame(width: Self.nameWidth, alignment: .leading).padding(.leading, 8)
            Text(Money.format(planned)).monospacedDigit().foregroundStyle(p.registerSecondaryText.color)
                .frame(width: Self.cellWidth, alignment: .trailing)
            ForEach(1...12, id: \.self) { m in
                let cell = r.grid[.init(charge: c.uid.uuidString, month: m)]
                let ref = CellRef(charge: c.uid, month: m)
                cellView(cell)
                    .onTapGesture { selectedCell = ref }
                    .popover(isPresented: Binding(get: { selectedCell == ref }, set: { if !$0 { selectedCell = nil } })) {
                        FixedChargeCellEditor(charge: c, year: year, month: m, cell: cell,
                                              movement: cell?.movementID.flatMap { r.movements[$0] })
                    }
            }
        }
        .padding(.vertical, 2)
        .background((theme.alternatingRows && odd ? p.paperAlt : p.paper).color)
        .contentShape(Rectangle())
        .contextMenu {
            Button("Modifier…") { editing = EditRequest(charge: c) }
            Button(c.active ? "Désactiver" : "Activer") { c.active.toggle(); try? context.save() }
            Divider()
            Button("Supprimer", role: .destructive) { context.delete(c); try? context.save() }
        }
        .onTapGesture(count: 2) { editing = EditRequest(charge: c) }
    }

    static func color(_ state: FixedChargeState?) -> UInt32? {
        switch state {
        case .paid: 0x2E9E4F
        case .mismatch, .missing: 0xD64541
        case .expected: 0xE8B21E
        default: nil
        }
    }

    private func cellView(_ cell: FixedCharges.Cell?) -> some View {
        let p = theme.palette
        let color = Self.color(cell?.state)
        let value = cell?.actual ?? (cell?.state == .notDue ? nil : cell?.planned)
        return HStack(spacing: 2) {
            if cell?.manual == true { Image(systemName: "pencil").font(.system(size: 7)).foregroundStyle(p.registerSecondaryText.color) }
            if cell?.linked == true { Image(systemName: "link").font(.system(size: 7)).foregroundStyle(p.registerSecondaryText.color) }
            Text(value.map { Money.format($0) } ?? (cell?.manual == true ? "non due" : "")).monospacedDigit()
                .foregroundStyle(cell?.actual == nil ? p.registerSecondaryText.color : p.registerText.color)
        }
        .font(theme.font(10.5))
        .frame(width: Self.cellWidth - 4, height: 20)
        .background(RoundedRectangle(cornerRadius: 3).fill((color ?? p.paper).color.opacity(color == nil ? 0 : (theme.isDark ? 0.35 : 0.22))))
        .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder((color ?? p.paper).color.opacity(color == nil ? 0 : 0.7), lineWidth: 1))
        .frame(width: Self.cellWidth)
        .contentShape(Rectangle())
        .help(cell.map { "\($0.state.label)" + ($0.planned.map { " · prévu \(Money.format($0, currency: true))" } ?? "")
            + ($0.elsewhere ? " · payée depuis un autre compte" : $0.linked ? " · reliée à la main" : "") } ?? "")
    }

    private func summaryRow(_ title: String, _ values: [Int?], kind: String, editable: Bool, bold: Bool = false) -> some View {
        let p = theme.palette
        return HStack(spacing: 0) {
            Text(title).fontWeight(bold ? .semibold : .regular).frame(width: Self.nameWidth, alignment: .leading).padding(.leading, 8)
            Text("").frame(width: Self.cellWidth)
            ForEach(1...12, id: \.self) { m in
                let v = values[m - 1]
                let ref = SummaryRef(kind: kind, month: m)
                let canEdit = editable && (kind == "deposit" || m == 1)
                Text(v.map { Money.format($0) } ?? "—").monospacedDigit()
                    .fontWeight(bold ? .semibold : .regular)
                    .foregroundStyle((v ?? 0) < 0 ? p.debit.color : (v == nil ? p.registerSecondaryText.color : p.registerText.color))
                    .frame(width: Self.cellWidth - 6, alignment: .trailing).frame(width: Self.cellWidth)
                    .background(m == currentMonth ? theme.accent.color.opacity(0.08) : .clear)
                    .underline(canEdit, pattern: .dot)
                    .contentShape(Rectangle())
                    .onTapGesture { if canEdit { selectedSummary = ref } }
                    .popover(isPresented: Binding(get: { selectedSummary == ref }, set: { if !$0 { selectedSummary = nil } })) {
                        FixedChargeAmountPopover(title: kind == "deposit" ? "Versement de \(Self.monthNames[m - 1])" : "Solde au 1er janvier",
                                                 initial: v ?? 0, resettable: kind == "deposit") { value in
                            setSummary(kind: kind, month: m, value: value)
                            selectedSummary = nil
                        }
                    }
            }
        }
        .padding(.vertical, 3)
        .overlay(alignment: .top) { if bold { Rectangle().fill(p.paperLine.color).frame(height: 1) } }
    }

    private var legend: some View {
        let p = theme.palette
        return HStack(spacing: 14) {
            ForEach([(FixedChargeState.paid, "payée"), (.mismatch, "écart ou non passée"), (.expected, "attendue")], id: \.1) { state, label in
                HStack(spacing: 4) {
                    RoundedRectangle(cornerRadius: 2).fill((Self.color(state) ?? 0).color.opacity(0.6)).frame(width: 12, height: 10)
                    Text(label)
                }
            }
            HStack(spacing: 4) { Image(systemName: "pencil").font(.system(size: 8)); Text("montant saisi ou importé") }
            HStack(spacing: 4) { Image(systemName: "link").font(.system(size: 8)); Text("opération reliée à la main") }
            Spacer()
            Text("Cliquez une case pour la détailler ; double-cliquez une charge pour la modifier.")
        }
        .font(theme.font(10)).foregroundStyle(p.registerSecondaryText.color)
    }

    private func statusCells(_ r: FixedChargeSource.Result?) -> [String] {
        guard let r else { return [] }
        let active = r.charges.filter(\.active)
        return ["\(active.count) charge\(active.count > 1 ? "s" : "") active\(active.count > 1 ? "s" : "")",
                "À verser : \(Money.format(r.monthlyDeposit, currency: true)) / mois",
                r.account.map { "Compte : \($0.name)" } ?? "Aucun compte de frais fixes choisi"]
    }

    // MARK: - Actions

    private func setAccount(_ key: String) {
        do {
            let s = try FixedChargeSource.setup(year: year, context: context, create: true)
            s?.accountKey = key
            try context.save()
        } catch { self.error = error.localizedDescription }
    }

    private func setSummary(kind: String, month: Int, value: Int?) {
        do {
            guard let s = try FixedChargeSource.setup(year: year, context: context, create: true) else { return }
            if kind == "deposit" {
                var d = s.deposits
                d[month] = value
                s.deposits = d
            } else if let value {
                s.openingCents = value
            }
            try context.save()
        } catch { self.error = error.localizedDescription }
    }

    private func importFFMO() {
        let panel = NSOpenPanel()
        panel.message = "Choisissez la feuille FFMO (.xlsm ou .xlsx)"
        panel.allowedContentTypes = ["xlsm", "xlsx"].compactMap { .init(filenameExtension: $0) }
        let folder = IComptaCategoryImport.defaultSource.deletingLastPathComponent()
        if FileManager.default.fileExists(atPath: folder.path) { panel.directoryURL = folder }
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try context.save()
            try ImportInbox.backup(context: context, reason: "avant-import-ffmo")
            let report = try FFMOImporter.run(source: url, context: context)
            year = report.year
            info = FFMOImporter.message(report)
        } catch {
            self.error = "FFMO non importé : \(error.localizedDescription)"
        }
    }
}

/// Détail d'une case : prévu, opération rapprochée, montant saisi, « non due ».
struct FixedChargeCellEditor: View {
    var charge: FixedCharge
    var year: Int
    var month: Int
    var cell: FixedCharges.Cell?
    var movement: Transaction?
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme
    @State private var text = ""
    @State private var error: String?
    /// Liste des opérations de tous les comptes pour relier la charge à la main.
    @State private var picking = false
    @State private var search = ""
    @State private var candidates: [FixedCharges.Movement] = []

    var body: some View {
        if picking { picker } else { detail }
    }

    private var detail: some View {
        let p = theme.palette
        return VStack(alignment: .leading, spacing: 8) {
            Text("\(charge.name) — \(FixedChargesView.monthNames[month - 1]) \(String(year))").font(theme.font(13, weight: .semibold))
            if let cell {
                Text("\(cell.state.label)" + (cell.planned.map { " · prévu \(Money.format($0, currency: true))" } ?? ""))
                    .foregroundStyle((FixedChargesView.color(cell.state) ?? p.registerSecondaryText).color)
                if let movement {
                    Label("\(cell.linked ? "Reliée à la main" : "Opération") : \(Day.format(movement.date)) · \(movement.account?.name ?? "?") · \(movement.payee) · \(Money.format(movement.amountCents, currency: true))",
                          systemImage: cell.linked ? "link" : "checkmark.circle")
                        .foregroundStyle(p.registerSecondaryText.color)
                        .fixedSize(horizontal: false, vertical: true)
                    if cell.elsewhere {
                        Text("Payée depuis un autre compte que celui des frais fixes : comptée payée, sans changer les soldes de ce compte.")
                            .font(theme.font(10.5)).foregroundStyle(p.registerSecondaryText.color)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                } else if cell.manual {
                    Text("Montant saisi ou importé de FFMO.").foregroundStyle(p.registerSecondaryText.color)
                } else if cell.state != .notDue {
                    Text("Aucune opération trouvée (texte cherché : « \(charge.matchText) »).").foregroundStyle(p.registerSecondaryText.color)
                }
            }
            HStack {
                Text("Montant payé")
                ThemedField(placeholder: "0,00", text: $text, alignment: .trailing).frame(width: 110)
                Button("Enregistrer") {
                    guard let v = Money.parse(text) else { error = "Montant illisible."; return }
                    save(actual: abs(v), notDue: false)
                }
                .buttonStyle(ThemedButtonStyle(prominent: true))
            }
            if let error { Text(error).foregroundStyle(p.debit.color) }
            Button {
                candidates = (try? FixedChargeSource.candidates(charge, year: year, month: month, context: context)) ?? []
                picking = true
            } label: { Label("Relier à une opération…", systemImage: "link") }
                .buttonStyle(ThemedButtonStyle(prominent: cell?.state == .missing || cell?.state == .expected))
                .help("Choisir l'opération qui paie cette charge, dans n'importe quel compte.")
            HStack {
                Button("Non due ce mois-ci") { save(actual: nil, notDue: true) }.buttonStyle(ThemedButtonStyle(prominent: false))
                Button(cell?.linked == true ? "Délier" : "Automatique") { save(actual: nil, notDue: false) }
                    .buttonStyle(ThemedButtonStyle(prominent: false))
                    .help("Retire le montant saisi ou l'opération reliée : la case suit à nouveau les opérations du compte des frais fixes.")
            }
        }
        .font(theme.font(12)).foregroundStyle(p.registerText.color)
        .padding(14)
        .frame(width: 440, alignment: .leading)
        .onAppear { text = (cell?.actual ?? cell?.planned).map { Money.format($0) } ?? "" }
    }

    private var filtered: [FixedCharges.Movement] {
        let q = ImportPipeline.normalize(search)
        guard !q.isEmpty else { return candidates }
        return candidates.filter { m in
            ImportPipeline.normalize(m.payee + " " + m.memo + " " + m.account).contains(q)
                || Money.format(-m.amountCents).contains(search.trimmingCharacters(in: .whitespaces))
        }
    }

    /// Opérations de tous les comptes autour du mois ; un clic relie la charge.
    private var picker: some View {
        let p = theme.palette
        let list = filtered
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Button { picking = false } label: { Image(systemName: "chevron.left") }.buttonStyle(.borderless)
                Text("Relier « \(charge.name) » — \(FixedChargesView.monthNames[month - 1]) \(String(year))")
                    .font(theme.font(13, weight: .semibold))
            }
            Text("Débits de tous les comptes, du mois à 10 jours près ; d'abord ceux qui ressemblent à la charge"
                 + (cell?.planned.map { ", puis les plus proches de \(Money.format($0, currency: true))" } ?? "") + ".")
                .font(theme.font(10.5)).foregroundStyle(p.registerSecondaryText.color)
                .fixedSize(horizontal: false, vertical: true)
            ThemedField(placeholder: "Rechercher (bénéficiaire, compte, montant)", text: $search)
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(Array(list.prefix(80).enumerated()), id: \.element.id) { i, m in
                        Button { link(m) } label: { candidateRow(m) }
                            .buttonStyle(.plain)
                            .background((i % 2 == 0 ? p.paperAlt : p.paper).color)
                    }
                    if list.isEmpty {
                        Text("Aucune opération.").foregroundStyle(p.registerSecondaryText.color).padding(8)
                    }
                }
            }
            .frame(height: 300)
            .overlay(Rectangle().strokeBorder(p.fieldBorder.color))
            if let error { Text(error).foregroundStyle(p.debit.color) }
        }
        .font(theme.font(12)).foregroundStyle(p.registerText.color)
        .padding(14)
        .frame(width: 620, alignment: .leading)
    }

    private func candidateRow(_ m: FixedCharges.Movement) -> some View {
        let p = theme.palette
        let likely = FixedCharges.isMatch(charge.data, m)
        return HStack(spacing: 8) {
            Image(systemName: likely ? "star.fill" : "circle").font(.system(size: 8))
                .foregroundStyle(likely ? theme.accent.color : p.registerSecondaryText.color.opacity(0.4)).frame(width: 12)
            Text(Day.format(m.date)).monospacedDigit().frame(width: 64, alignment: .leading)
            Text(m.account).lineLimit(1).foregroundStyle(p.registerSecondaryText.color).frame(width: 150, alignment: .leading)
            Text(m.payee.isEmpty ? "—" : m.payee).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
            Text(Money.format(m.amountCents, currency: true)).monospacedDigit().foregroundStyle(p.debit.color)
                .frame(width: 90, alignment: .trailing)
        }
        .padding(.horizontal, 6).padding(.vertical, 4)
        .contentShape(Rectangle())
        .help(likely ? "Correspond au texte ou à la catégorie de la charge" : "")
    }

    private func link(_ m: FixedCharges.Movement) {
        guard let uid = UUID(uuidString: m.id) else { return }
        do {
            try FixedChargeSource.setLink(charge, year: year, month: month, transactionUID: uid, context: context)
            dismiss()
        } catch { self.error = error.localizedDescription }
    }

    private func save(actual: Int?, notDue: Bool) {
        do {
            try FixedChargeSource.setOverride(charge, year: year, month: month, actualCents: actual, notDue: notDue, context: context)
            dismiss()
        } catch { self.error = error.localizedDescription }
    }
}

/// Petit champ de montant (versement d'un mois, solde de départ).
struct FixedChargeAmountPopover: View {
    var title: String
    var initial: Int
    var resettable: Bool
    var onSave: (Int?) -> Void
    @Environment(\.theme) private var theme
    @State private var text = ""
    @State private var error = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(theme.font(13, weight: .semibold))
            HStack {
                ThemedField(placeholder: "0,00", text: $text, alignment: .trailing).frame(width: 120)
                Button("Enregistrer") {
                    guard let v = Money.parse(text) else { error = true; return }
                    onSave(v)
                }
                .buttonStyle(ThemedButtonStyle(prominent: true))
            }
            if error { Text("Montant illisible.").foregroundStyle(theme.palette.debit.color) }
            if resettable {
                Button("Montant calculé") { onSave(nil) }.buttonStyle(ThemedButtonStyle(prominent: false))
                    .help("Revient au montant à verser calculé (mensuelles + annuelles ÷ 12).")
            }
        }
        .font(theme.font(12)).foregroundStyle(theme.palette.registerText.color)
        .padding(14)
        .onAppear { text = Money.format(initial) }
    }
}
