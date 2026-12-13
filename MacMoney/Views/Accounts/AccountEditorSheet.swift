import SwiftData
import SwiftUI

struct AccountEditorSheet: View {
    var account: Account?
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme
    @Environment(AppPreferences.self) private var prefs
    @Query(sort: \AccountGroup.order) private var groups: [AccountGroup]
    @State private var name = ""
    @State private var kind = AccountKind.checking
    @State private var group: AccountGroup?
    @State private var hidden = false
    @State private var includedInTotal = true
    @State private var opening = "0,00"
    @State private var number = ""
    @State private var warning = ""
    @State private var colorHex: UInt32?
    @State private var symbolName: String?
    @State private var iconImageData: Data?
    @State private var confirmDelete = false
    @State private var deleteMessage = ""
    @State private var error: String?
    @State private var editingLoanTerms = false
    @State private var hasLoanEnd = false
    @State private var loanEndMonth = 1
    @State private var loanEndYear = Calendar.current.component(.year, from: Date()) + 1
    private static let monthNames = DateFormatter().standaloneMonthSymbols.map { $0.capitalized }

    /// Calculé une seule fois, à l'appui sur « Supprimer… » (pas à chaque rendu).
    private func makeDeleteMessage() -> String {
        guard let account else { return "" }
        return AccountStore.deleteConfirmation(account, context: context)
    }

    var body: some View {
        let p = theme.palette
        VStack(alignment: .leading, spacing: 10) {
            ThemedTitle(text: account == nil ? "Nouveau compte" : "Modifier le compte")
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 8) {
                GridRow { Text("Nom"); ThemedField(placeholder: "", text: $name) }
                GridRow {
                    Text("Type")
                    Picker("", selection: $kind) { ForEach(AccountKind.allCases) { Text($0.label).tag($0) } }.labelsHidden()
                }
                GridRow {
                    Text("Groupe")
                    Picker("", selection: $group) {
                        Text("— Aucun —").tag(AccountGroup?.none)
                        ForEach(groups) { Text($0.name).tag(Optional($0)) }
                    }.labelsHidden()
                }
                GridRow {
                    Text("Couleur")
                    HStack(spacing: 5) {
                        swatch(nil)
                        ForEach(AccountPalette.defaults, id: \.self) { swatch($0) }
                    }
                }
                GridRow { Text("Solde initial"); ThemedField(placeholder: "0,00", text: $opening, alignment: .trailing).frame(width: 140) }
                GridRow { Text("Seuil d'alerte"); ThemedField(placeholder: "aucun", text: $warning, alignment: .trailing).frame(width: 140) }
                if kind == .loan, let account {
                    GridRow {
                        Text("Crédit")
                        HStack {
                            Button("Conditions du prêt…") { editingLoanTerms = true }.buttonStyle(ThemedButtonStyle())
                            Text(account.loanTerms == nil ? "non saisies" : "saisies")
                                .foregroundStyle(theme.palette.registerSecondaryText.color)
                        }
                    }
                }
                if kind == .loan {
                    GridRow {
                        Text("Fin du prêt")
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Toggle("Dernière mensualité :", isOn: $hasLoanEnd)
                                Picker("", selection: $loanEndMonth) {
                                    ForEach(1...12, id: \.self) { Text(Self.monthNames[$0 - 1]).tag($0) }
                                }.labelsHidden().frame(width: 120).disabled(!hasLoanEnd)
                                Picker("", selection: $loanEndYear) {
                                    ForEach(loanEndYears, id: \.self) { Text(String($0)).tag($0) }
                                }.labelsHidden().frame(width: 80).disabled(!hasLoanEnd)
                            }
                            Text(account?.loanTerms != nil
                                 ? "Les conditions du prêt sont saisies : leur tableau d'amortissement donne la fin."
                                 : "Les graphiques de l'Accueil répartissent le capital restant dû jusqu'à ce mois.")
                                .font(theme.font(11)).foregroundStyle(p.registerSecondaryText.color)
                        }
                    }
                }
                GridRow { Text("Numéro (IBAN)"); ThemedField(placeholder: "", text: $number) }
                GridRow { Text(""); Toggle("Caché", isOn: $hidden) }
                GridRow { Text(""); Toggle("Inclus dans le total", isOn: $includedInTotal) }
            }
            Text("Icône").font(theme.font(12, weight: .semibold))
            AccountIconPicker(accountName: name, kind: kind, symbolName: $symbolName, imageData: $iconImageData)
            if let error { Text(error).foregroundStyle(p.debit.color) }
            HStack {
                if account != nil {
                    Button("Supprimer…", role: .destructive) { deleteMessage = makeDeleteMessage(); confirmDelete = true }.buttonStyle(ThemedButtonStyle())
                        .confirmationDialog(deleteMessage, isPresented: $confirmDelete) {
                            Button("Supprimer", role: .destructive) {
                                guard let account else { return }
                                do {
                                    try AccountStore.deleteAfterBackup(account, context: context, prefs: prefs)
                                    dismiss()
                                }
                                catch { self.error = error.localizedDescription }
                            }
                        }
                }
                Spacer()
                Button("Annuler") { dismiss() }.buttonStyle(ThemedButtonStyle()).keyboardShortcut(.cancelAction)
                Button("OK", action: save).buttonStyle(ThemedButtonStyle(prominent: true)).keyboardShortcut(.defaultAction)
                    .disabled(!valid)
            }
        }
        .font(theme.bodyFont)
        .foregroundStyle(p.registerText.color)
        .padding(16).frame(width: 600)
        .themedSurface(.inspector)
        .sheet(isPresented: $editingLoanTerms) { if let account { LoanTermsSheet(account: account) } }
        .onAppear {
            guard let a = account else { return }
            name = a.name; kind = a.kind; group = a.group; hidden = a.hidden
            includedInTotal = a.includedInTotal; opening = Money.format(a.openingBalanceCents); number = a.number
            warning = a.warningBalanceCents.map { Money.format($0) } ?? ""
            colorHex = a.colorHex.flatMap(Hex.parse); symbolName = a.symbolName; iconImageData = a.iconImageData
            if let end = a.loanEndMonth {
                let c = Day.calendar.dateComponents([.year, .month], from: end)
                hasLoanEnd = true; loanEndYear = c.year ?? loanEndYear; loanEndMonth = c.month ?? 1
            }
        }
    }

    private var valid: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty && Money.parse(opening) != nil
            && (warning.trimmingCharacters(in: .whitespaces).isEmpty || Money.parse(warning) != nil)
    }

    /// Années proposées : de l'an dernier à 40 ans, plus l'année déjà saisie si elle sort de cette plage.
    private var loanEndYears: [Int] {
        let now = Calendar.current.component(.year, from: Date())
        return Array(Set(Array((now - 1)...(now + 40)) + [loanEndYear])).sorted()
    }

    /// Pastille de couleur ; nil = automatique.
    private func swatch(_ hex: UInt32?) -> some View {
        Button { colorHex = hex } label: {
            Circle()
                .fill(hex.map(\.color) ?? Color.gray.opacity(0.3))
                .overlay { if hex == nil { Image(systemName: "wand.and.stars").font(.system(size: 8)) } }
                .frame(width: 16, height: 16)
                .overlay(Circle().strokeBorder(theme.palette.registerText.color, lineWidth: colorHex == hex ? 2 : 0))
        }
        .buttonStyle(.plain)
        .help(hex == nil ? "Couleur automatique" : Hex.format(hex!))
    }

    private func save() {
        guard account == nil || account?.modelContext != nil else { dismiss(); return }
        let a = account ?? {
            let last = (try? context.fetch(FetchDescriptor<Account>()))?.map(\.order).max() ?? -1
            let n = Account(name: name, kind: kind, order: last + 1)
            context.insert(n)
            return n
        }()
        a.name = name.trimmingCharacters(in: .whitespaces)
        a.kind = kind
        a.group = group
        a.hidden = hidden
        a.includedInTotal = includedInTotal
        a.openingBalanceCents = Money.parse(opening) ?? 0
        a.warningBalanceCents = warning.trimmingCharacters(in: .whitespaces).isEmpty ? nil : Money.parse(warning)
        a.number = number
        a.colorHex = colorHex.map(Hex.format)
        a.symbolName = symbolName
        a.iconImageData = iconImageData
        a.loanEndMonth = kind == .loan && hasLoanEnd ? Day.make(loanEndYear, loanEndMonth, 1) : nil
        do { try context.save(); dismiss() }
        catch { context.rollback(); self.error = error.localizedDescription }
    }
}
