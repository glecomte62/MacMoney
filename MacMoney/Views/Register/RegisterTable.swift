import SwiftUI

/// Registre : colonnes affichables, déplaçables et redimensionnables (clic droit sur l'en-tête),
/// réglages mémorisés par compte via `customization`.
struct RegisterTable: View {
    var rows: [RegisterRowData]
    @Binding var selection: UUID?
    @Binding var sortOrder: [KeyPathComparator<RegisterRowData>]
    @Binding var customization: TableColumnCustomization<RegisterRowData>
    var onToggleCleared: (UUID) -> Void
    var onDelete: (UUID) -> Void
    var onValidate: (UUID) -> Void = { _ in }
    var onCopy: (UUID) -> Void = { _ in }
    var onPaste: () -> Void = {}
    var onDuplicate: (UUID) -> Void = { _ in }
    var canPaste: () -> Bool = { false }
    /// Opération déposée avant la ligne `offset` des lignes affichées.
    var onMove: (UUID, Int) -> Void = { _, _ in }
    /// Ligne à amener à l'écran ; remise à nil une fois faite.
    var scrollTarget: Binding<UUID?> = .constant(nil)
    @Environment(\.theme) private var theme

    var body: some View {
        ScrollViewReader { proxy in
            table
                .onChange(of: scrollTarget.wrappedValue, initial: true) {
                    guard let id = scrollTarget.wrappedValue else { return }
                    DispatchQueue.main.async {
                        proxy.scrollTo(id, anchor: .center)
                        scrollTarget.wrappedValue = nil
                    }
                }
        }
    }

    private var table: some View {
        Table(of: RegisterRowData.self, selection: $selection, sortOrder: $sortOrder, columnCustomization: $customization) {
            Group {
                TableColumn("Date", value: \.date) { text(Day.format($0.date), $0) }
                    .width(min: 56, ideal: 66, max: 90).customizationID("date")
                TableColumn("Valeur") { text($0.valueDate.map(Day.format) ?? "", $0) }
                    .width(min: 56, ideal: 66, max: 90).customizationID("valueDate").defaultVisibility(.hidden)
                TableColumn("N°", value: \.number) { text($0.number, $0) }
                    .width(min: 30, ideal: 60, max: 120).customizationID("number")
                TableColumn("Bénéficiaire", value: \.payee) { text($0.payee, $0) }
                    .width(min: 120, ideal: 220).customizationID("payee")
                TableColumn("Catégorie", value: \.category) { r in categoryCell(r) }
                .width(min: 100, ideal: 190).customizationID("category")
            }
            Group {
                TableColumn("Mémo", value: \.memo) { text($0.memo, $0, color: theme.palette.registerSecondaryText) }
                    .width(min: 60, ideal: 160).customizationID("memo")
                TableColumn("Débit", value: \.amountCents) { r in
                    amount(r.amountCents < 0 ? Money.format(-r.amountCents) : "", theme.palette.debit, r, bold: true)
                }
                .width(min: 60, ideal: 84, max: 120).customizationID("debit")
                TableColumn("Crédit", value: \.amountCents) { r in
                    amount(r.amountCents > 0 ? Money.format(r.amountCents) : "", theme.palette.credit, r, bold: true)
                }
                .width(min: 60, ideal: 84, max: 120).customizationID("credit")
                TableColumn("Montant", value: \.amountCents) { r in
                    amount(Money.format(r.amountCents), r.amountCents < 0 ? theme.palette.debit : theme.palette.credit, r, bold: true)
                }
                .width(min: 60, ideal: 90, max: 130).customizationID("amount").defaultVisibility(.hidden)
                TableColumn("✓") { r in statusButton(r).background(stripe(r)) }
                .width(26).customizationID("status")
                TableColumn("Solde", value: \.balanceCents) { r in
                    amount(Money.format(r.balanceCents), r.balanceCents < 0 ? theme.palette.debit : theme.palette.registerText, r)
                }
                .width(min: 70, ideal: 96, max: 130).customizationID("balance")
            }
        } rows: {
            ForEach(rows) { r in
                TableRow(r).draggable(r.id.uuidString)
            }
            // Glisser-déposer d'une opération entre deux lignes : nouvelle place dans le livre.
            .dropDestination(for: String.self) { offset, items in
                guard let id = items.first.flatMap(UUID.init(uuidString:)), rows.contains(where: { $0.id == id }) else { return }
                onMove(id, offset)
            }
        }
        .font(theme.bodyFont)
        // Bandes dessinées par les cellules (`stripe`), plus marquées que celles du système.
        .alternatingRowBackgrounds(.disabled)
        .scrollContentBackground(.hidden)
        .background(PaperBackground())
        .contextMenu(forSelectionType: UUID.self) { ids in
            if let id = ids.first {
                Button("Copier") { onCopy(id) }
                Button("Coller") { onPaste() }.disabled(!canPaste())
                Button("Dupliquer") { onDuplicate(id) }
                Divider()
                if rows.first(where: { $0.id == id })?.isPlanned == true {
                    Button("Valider l'échéance") { onValidate(id) }
                    Divider()
                    Button("Supprimer l'échéance…", role: .destructive) { onDelete(id) }
                } else {
                    Button("Pointer / dépointer") { onToggleCleared(id) }
                    Divider()
                    Button("Supprimer…", role: .destructive) { onDelete(id) }
                }
            } else {
                Button("Coller") { onPaste() }.disabled(!canPaste())
            }
        }

    }

    private func statusButton(_ r: RegisterRowData) -> some View {
        let none = r.status == .none
        let color: Color = (none ? theme.palette.registerSecondaryText : theme.palette.credit).color
        let help: String = r.status == .reconciled ? "Rapprochée" : (r.status == .cleared ? "Pointée : cliquer pour dépointer" : "Cliquer pour pointer")
        return Button { onToggleCleared(r.id) } label: {
            Text(none ? "·" : r.status.mark)
                .font(theme.font(12, weight: .bold))
                .foregroundStyle(selected(r) ? Color.white : color)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
    }

    private func text(_ s: String, _ r: RegisterRowData, color: UInt32? = nil) -> some View {
        Text(s).lineLimit(1)
            .foregroundStyle(ink((color ?? theme.palette.registerText).color, r))
            .padding(.vertical, theme.rowPadding)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(stripe(r))
    }

    /// `bold` : montant de l'opération (Débit, Crédit, Montant) ; le solde reste en graisse normale.
    private func amount(_ s: String, _ color: UInt32, _ r: RegisterRowData, bold: Bool = false) -> some View {
        Text(s).monospacedDigit().lineLimit(1).fontWeight(bold ? .bold : nil)
            .foregroundStyle(ink(color.color, r))
            .padding(.vertical, theme.rowPadding)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
            .background(stripe(r))
    }

    /// Catégorie en pastille de sa couleur (virement : couleur du compte en face).
    private func categoryCell(_ r: RegisterRowData) -> some View {
        let p = theme.palette
        let tint = (r.categoryColorHex ?? p.registerSecondaryText).color
        return HStack(spacing: 4) {
            if !r.category.isEmpty {
                HStack(spacing: 4) {
                    if let s = r.categorySymbol { CategoryIconView(symbol: s, colorHex: r.categoryColorHex, size: 11) }
                    Text(r.category).lineLimit(1).foregroundStyle(selected(r) ? Color.white : p.registerText.color)
                }
                .padding(.horizontal, 7).padding(.vertical, 1)
                .background(Capsule().fill(selected(r) ? Color.white.opacity(0.22) : tint.opacity(theme.isDark ? 0.30 : 0.18)))
                .overlay(Capsule().strokeBorder(selected(r) ? Color.white.opacity(0.7) : tint.opacity(0.55), lineWidth: 1))
                .opacity(r.isPlanned ? 0.55 : 1)
            }
        }
        .padding(.vertical, theme.rowPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(stripe(r))
    }

    /// Ligne sélectionnée : fond de sélection du système (foncé), texte en blanc.
    private func selected(_ r: RegisterRowData) -> Bool { selection == r.id }

    private func ink(_ color: Color, _ r: RegisterRowData) -> Color {
        selected(r) ? .white : color.opacity(r.isPlanned ? 0.55 : 1)
    }

    /// Fond de cellule : sélection (couleur d'accent, même quand le tableau n'a pas le focus, ex. saisie dans la
    /// fiche) ou bande d'une ligne sur deux, débordant sur l'espace entre colonnes.
    @ViewBuilder private func stripe(_ r: RegisterRowData) -> some View {
        if selected(r) {
            theme.accent.color.padding(.horizontal, -8).padding(.vertical, -3)
        } else if theme.alternatingRows && r.stripe {
            ZStack {
                theme.palette.paperLine.color
                theme.accent.color.opacity(theme.isDark ? 0.10 : 0.07)
            }
            .padding(.horizontal, -8).padding(.vertical, -3)
        }
    }
}
