import SwiftData
import SwiftUI

struct SidebarView: View {
    @Binding var destination: Destination
    var onEditAccount: (Account) -> Void
    var onNewAccount: () -> Void
    @Environment(\.modelContext) private var context
    @Environment(\.theme) private var theme
    @Environment(AppPreferences.self) private var prefs
    @Query(sort: [SortDescriptor(\Account.order), SortDescriptor(\Account.name)]) private var accounts: [Account]
    @Query(sort: \AccountGroup.order) private var groups: [AccountGroup]
    @State private var renaming: AccountGroup?
    @State private var newName = ""
    @State private var error: String?
    @State private var iconAccount: Account?
    @State private var deletingAccount: Account?
    @State private var deleteMessage = ""

    var body: some View {
        let p = theme.palette
        ScrollView {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(Destination.navigation, id: \.self) { d in navRow(d) }
                Divider().overlay(p.sidebarSecondaryText.color.opacity(0.4)).padding(.vertical, 6)
                ForEach(SidebarModel.sections(accounts: accounts, groups: groups, showHidden: prefs.showHiddenAccounts)) { section in
                    sectionView(section)
                }
                if let error { Text(error).font(theme.font(11)).foregroundStyle(p.debit.color).padding(6) }
            }
            .padding(8)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if prefs.showSidebarBalances {
                HStack {
                    Text("Tous les comptes").font(theme.font(12, weight: .semibold)).foregroundStyle(p.sidebarText.color)
                    Spacer()
                    totalBadge(SidebarModel.grandTotal(accounts: accounts))
                }
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(p.sidebarBottom.color)
                .overlay(alignment: .top) { Divider().overlay(p.sidebarSecondaryText.color.opacity(0.4)) }
            }
        }
        .background(theme.sidebarGradient)
        .sheet(item: $iconAccount) { AccountIconSheet(account: $0) }
        .confirmationDialog(deleteMessage, isPresented: Binding(get: { deletingAccount != nil }, set: { if !$0 { deletingAccount = nil } }),
                            titleVisibility: .visible) {
            Button("Supprimer le compte", role: .destructive) {
                guard let a = deletingAccount else { return }
                deletingAccount = nil
                do { try AccountStore.deleteAfterBackup(a, context: context, prefs: prefs); error = nil }
                catch { self.error = error.localizedDescription }
            }
            Button("Annuler", role: .cancel) { deletingAccount = nil }
        } message: {
            Text("Une sauvegarde de la base est faite avant la suppression.")
        }
        .contextMenu {
            Button("Nouveau compte…", action: onNewAccount)
            Button("Nouveau groupe") { addGroup() }
        }
        .alert("Renommer le groupe", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Nom", text: $newName)
            Button("Annuler", role: .cancel) { renaming = nil }
            Button("Renommer") { rename() }
        }
    }

    private func navRow(_ d: Destination) -> some View {
        let p = theme.palette
        let selected = destination == d
        return Button { destination = d } label: {
            HStack(spacing: 8) {
                Image(systemName: d.symbol).frame(width: 18)
                Text(d.title)
                Spacer()
            }
            .font(theme.font(13, weight: selected ? .semibold : .regular))
            .foregroundStyle((selected ? p.sidebarSelectionText : p.sidebarText).color)
            .padding(.vertical, 3 + theme.rowPadding).padding(.horizontal, 8)
            .background(selectionBackground(selected))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!d.isAvailable)
        .opacity(d.isAvailable ? 1 : 0.45)
        .help(d.isAvailable ? d.title : "\(d.title) : arrive dans une prochaine étape")
    }

    @ViewBuilder private func sectionView(_ section: SidebarModel.Section) -> some View {
        let p = theme.palette
        let collapsed = prefs.collapsedGroups.contains(section.title)
        Button {
            if collapsed { prefs.collapsedGroups.remove(section.title) } else { prefs.collapsedGroups.insert(section.title) }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: collapsed ? "chevron.right" : "chevron.down").font(.system(size: 9, weight: .bold))
                Text(section.title.uppercased()).font(theme.font(10, weight: .semibold))
                Spacer()
                if prefs.showSidebarBalances { totalBadge(section.total) }
            }
            .foregroundStyle(p.sidebarSecondaryText.color)
            .padding(.top, 8).padding(.horizontal, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .dropDestination(for: String.self) { keys, _ in drop(keys, before: nil, into: section.group) }
        .contextMenu {
            if let g = section.group {
                Button("Renommer…") { newName = g.name; renaming = g }
                Toggle("Afficher dans l'Accueil", isOn: Binding(
                    get: { !prefs.isHiddenOnHome(g.name) },
                    set: { prefs.setHiddenOnHome(g.name, !$0, allGroups: groups.map(\.name)) }))
                Button("Supprimer le groupe", role: .destructive) { deleteGroup(g) }
            }
            Button("Nouveau groupe") { addGroup() }
        }
        if !collapsed {
            ForEach(section.accounts) { a in accountRow(a, group: section.group) }
        }
    }

    private func accountRow(_ a: Account, group: AccountGroup?) -> some View {
        let p = theme.palette
        let selected = destination == .account(a.key)
        let balance = prefs.showSidebarBalances ? SidebarModel.balance(a) : 0
        return Button { destination = .account(a.key) } label: {
            HStack(spacing: 7) {
                Circle().fill(a.displayColorHex.color).frame(width: 9, height: 9)
                AccountIconView(account: a, size: 16)
                Text(a.name).lineLimit(1).italic(a.hidden)
                Spacer(minLength: 4)
                if a.pendingCount > 0 {
                    Text("\(a.pendingCount)").font(theme.font(10, weight: .bold)).monospacedDigit()
                        .padding(.horizontal, 5).padding(.vertical, 1)
                        .background(Capsule().fill(theme.accent.color)).foregroundStyle(.white)
                        .accessibilityLabel("\(a.pendingCount) à valider")
                }
                if prefs.showSidebarBalances {
                    Text(Money.format(balance)).monospacedDigit()
                        .foregroundStyle((selected ? p.sidebarSelectionText : (balance < 0 ? p.sidebarNegative : p.sidebarSecondaryText)).color)
                }
            }
            .font(theme.font(12, weight: selected ? .semibold : .regular))
            .foregroundStyle((selected ? p.sidebarSelectionText : p.sidebarText).color)
            .padding(.vertical, 2 + theme.rowPadding).padding(.horizontal, 8)
            .background(selectionBackground(selected))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .draggable(a.key)
        .dropDestination(for: String.self) { keys, _ in drop(keys, before: a, into: group) }
        .contextMenu {
            Button("Modifier…") { onEditAccount(a) }
            Button("Changer l'icône…") { iconAccount = a }
            Button(a.hidden ? "Afficher" : "Cacher") { a.hidden.toggle(); save() }
            if group != nil {
                Button("Retirer du groupe") { _ = drop([a.key], before: nil, into: nil) }
            }
            Divider()
            Button("Nouveau compte…", action: onNewAccount)
            Divider()
            Button("Supprimer le compte…", role: .destructive) {
                deleteMessage = AccountStore.deleteConfirmation(a, context: context)
                deletingAccount = a
            }
        }
    }

    /// Fond de la ligne sélectionnée, avec le liseré du thème à gauche.
    @ViewBuilder private func selectionBackground(_ selected: Bool) -> some View {
        if selected {
            RoundedRectangle(cornerRadius: min(theme.style.cornerRadius, 6), style: .continuous)
                .fill(theme.palette.sidebarSelection.color)
                .overlay(alignment: .leading) {
                    Rectangle().fill(theme.palette.sidebarMark.color).frame(width: 4)
                }
                .clipShape(RoundedRectangle(cornerRadius: min(theme.style.cornerRadius, 6), style: .continuous))
        }
    }

    private func drop(_ keys: [String], before target: Account?, into group: AccountGroup?) -> Bool {
        guard let key = keys.first, let moving = accounts.first(where: { $0.key == key }) else { return false }
        if target?.key == key { return false }
        do {
            try AccountOrdering.move(moving, before: target, into: group, accounts: accounts, groups: groups, context: context)
            error = nil
            return true
        } catch {
            self.error = error.localizedDescription
            return false
        }
    }

    /// Pastille du total : verte si positif ou nul, rouge si négatif (comme iCompta), chiffres lisibles sur les deux.
    private func totalBadge(_ cents: Int) -> some View {
        Text(Money.format(cents, currency: true))
            .font(theme.font(10.5, weight: .bold)).monospacedDigit()
            .foregroundStyle(.white)
            .padding(.horizontal, 7).padding(.vertical, 2)
            .background(Capsule().fill(cents < 0 ? Color(red: 0.86, green: 0.24, blue: 0.22) : Color(red: 0.24, green: 0.66, blue: 0.32)))
            .lineLimit(1).fixedSize()
    }

    private func addGroup() {
        context.insert(AccountGroup(name: "Nouveau groupe", order: (groups.map(\.order).max() ?? -1) + 1))
        save()
    }

    private func rename() {
        let name = newName.trimmingCharacters(in: .whitespaces)
        if let g = renaming, !name.isEmpty {
            if prefs.collapsedGroups.remove(g.name) != nil { prefs.collapsedGroups.insert(name) }
            if prefs.homeHiddenGroups?.remove(g.name) != nil { prefs.homeHiddenGroups?.insert(name) }
            g.name = name
            save()
        }
        renaming = nil
    }

    /// Les comptes du groupe deviennent « sans groupe » (règle de suppression nullify).
    private func deleteGroup(_ g: AccountGroup) {
        prefs.collapsedGroups.remove(g.name)
        context.delete(g)
        save()
    }

    private func save() {
        do { try context.save(); error = nil } catch { context.rollback(); self.error = error.localizedDescription }
    }
}
