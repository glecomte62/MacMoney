import SwiftData
import SwiftUI

struct AccountsView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: [SortDescriptor(\Account.order), SortDescriptor(\Account.name)]) private var accounts: [Account]
    @Query(sort: \AccountGroup.order) private var groups: [AccountGroup]
    @State private var editing: Account?
    @State private var creating = false
    @State private var moveError: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Button("Nouveau compte…") { creating = true }.buttonStyle(Win95ButtonStyle())
                Button("Nouveau groupe") { context.insert(AccountGroup(name: "Nouveau groupe", order: groups.count)); try? context.save() }
                    .buttonStyle(Win95ButtonStyle())
            }
            if let moveError { Text(moveError).font(Win95.font).foregroundStyle(Win95.debit) }
            Win95Panel(style: .sunken) {
                List {
                    ForEach(groups) { g in
                        Section(g.name) { rows(accounts.filter { $0.group?.persistentModelID == g.persistentModelID }, group: g) }
                    }
                    Section("Sans groupe") { rows(accounts.filter { $0.group == nil }, group: nil) }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }
        }
        .padding(8)
        .sheet(item: $editing) { AccountEditor(account: $0, groups: groups) }
        .sheet(isPresented: $creating) { AccountEditor(account: nil, groups: groups) }
    }

    @ViewBuilder private func rows(_ list: [Account], group: AccountGroup?) -> some View {
        ForEach(list) { a in
            HStack {
                Image(systemName: a.kind.symbol).foregroundStyle(Win95.navy)
                Text(a.name).foregroundStyle(a.hidden ? Win95.shadow : .black)
                Text(a.kind.label).foregroundStyle(Win95.darkShadow)
                Spacer()
                if a.hidden { Text("caché").foregroundStyle(Win95.shadow) }
                Button("Modifier…") { editing = a }.buttonStyle(Win95ButtonStyle())
            }
            .font(Win95.font)
        }
        .onMove { from, to in move(list, group: group, from: from, to: to) }
    }

    /// Renumérote tous les comptes (ordre global) dans l'ordre affiché : groupes, puis « Sans groupe ».
    private func move(_ list: [Account], group: AccountGroup?, from: IndexSet, to: Int) {
        var items = list
        items.move(fromOffsets: from, toOffset: to)
        var displayed: [Account] = []
        let target = group?.persistentModelID
        for g in groups {
            displayed += g.persistentModelID == target ? items : accounts.filter { $0.group?.persistentModelID == g.persistentModelID }
        }
        displayed += group == nil ? items : accounts.filter { $0.group == nil }
        for (i, a) in displayed.enumerated() { a.order = i }
        do { try context.save() } catch { context.rollback(); moveError = error.localizedDescription }
    }
}

struct AccountEditor: View {
    var account: Account?
    var groups: [AccountGroup]
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var kind = AccountKind.checking
    @State private var group: AccountGroup?
    @State private var hidden = false
    @State private var includedInTotal = true
    @State private var opening = "0,00"
    @State private var number = ""
    @State private var confirmDelete = false
    @State private var error: String?

    private var deleteMessage: String {
        var text = "Supprimer le compte et toutes ses opérations ?"
        if let account {
            let n = AccountStore.linkedTransferCount(account, context: context)
            if n > 0 { text += " \(n) virement(s) vers d'autres comptes deviendront des opérations simples." }
        }
        return text
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(account == nil ? "Nouveau compte" : "Modifier le compte").font(Win95.fontBold)
            Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 6) {
                GridRow { Text("Nom"); Win95Field(placeholder: "", text: $name) }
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
                GridRow { Text("Solde initial"); Win95Field(placeholder: "0,00", text: $opening, alignment: .trailing).frame(width: 140) }
                GridRow { Text("Numéro (IBAN)"); Win95Field(placeholder: "", text: $number) }
                GridRow { Text(""); Toggle("Caché", isOn: $hidden) }
                GridRow { Text(""); Toggle("Inclus dans le total", isOn: $includedInTotal) }
            }
            if let error { Text(error).foregroundStyle(Win95.debit) }
            HStack {
                if account != nil {
                    Button("Supprimer…", role: .destructive) { confirmDelete = true }.buttonStyle(Win95ButtonStyle())
                        .confirmationDialog(deleteMessage, isPresented: $confirmDelete) {
                            Button("Supprimer", role: .destructive) {
                                guard let account else { return }
                                do { try AccountStore.delete(account, context: context); dismiss() }
                                catch { self.error = error.localizedDescription }
                            }
                        }
                }
                Spacer()
                Button("Annuler") { dismiss() }.buttonStyle(Win95ButtonStyle()).keyboardShortcut(.cancelAction)
                Button("OK", action: save).buttonStyle(Win95ButtonStyle()).keyboardShortcut(.defaultAction)
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || Money.parse(opening) == nil)
            }
        }
        .font(Win95.font).padding(14).frame(width: 460).background(Win95.face)
        .onAppear {
            guard let a = account else { return }
            name = a.name; kind = a.kind; group = a.group; hidden = a.hidden
            includedInTotal = a.includedInTotal; opening = Money.format(a.openingBalanceCents); number = a.number
        }
    }

    private func save() {
        let a = account ?? { let n = Account(name: name, kind: kind); context.insert(n); return n }()
        a.name = name.trimmingCharacters(in: .whitespaces)
        a.kind = kind
        a.group = group
        a.hidden = hidden
        a.includedInTotal = includedInTotal
        a.openingBalanceCents = Money.parse(opening) ?? 0
        a.number = number
        do { try context.save(); dismiss() }
        catch { context.rollback(); self.error = error.localizedDescription }
    }
}
