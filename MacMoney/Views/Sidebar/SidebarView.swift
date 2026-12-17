import SwiftData
import SwiftUI

struct SidebarView: View {
    @Binding var destination: Destination
    var onEditAccount: (Account) -> Void
    var onNewAccount: () -> Void
    @Environment(\.modelContext) private var context
    @Environment(\.theme) private var theme
    @Environment(AppPreferences.self) private var prefs
    @Environment(DataCache.self) private var cache
    @Query(sort: [SortDescriptor(\Account.order), SortDescriptor(\Account.name)]) private var accounts: [Account]
    @Query(sort: \AccountGroup.order) private var groups: [AccountGroup]
    @Query private var paymentPlans: [PaymentPlan]
    @State private var renaming: AccountGroup?
    @State private var newName = ""
    @State private var error: String?
    @State private var iconAccount: Account?
    @State private var deletingAccount: Account?
    @State private var deleteMessage = ""
    /// Endroit où le compte glissé sera déposé (ligne visée, avant ou après), pour la ligne repère.
    @State private var dropIndicator: AccountDropIndicator?
    @State private var rowHeight: CGFloat = 26

    var body: some View {
        let p = theme.palette
        ScrollView {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(Destination.navigation.filter(showsInSidebar), id: \.self) { d in navRow(d) }
                Divider().overlay(p.sidebarSecondaryText.color.opacity(0.4)).padding(.vertical, 6)
                ForEach(SidebarModel.sections(accounts: accounts, groups: groups, showHidden: prefs.showHiddenAccounts,
                                                  balance: totalBalance)) { section in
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
                    totalBadge(SidebarModel.grandTotal(accounts: accounts, balance: totalBalance))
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

    /// « Plans de paiement » : seulement tant qu'un plan est en cours (ou si l'écran est affiché).
    private func showsInSidebar(_ d: Destination) -> Bool {
        d != .paymentPlans || destination == .paymentPlans || paymentPlans.contains { $0.state == .open }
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
            ForEach(section.accounts) { a in accountRow(a, group: section.group, list: section.accounts) }
        }
    }

    private func accountRow(_ a: Account, group: AccountGroup?, list: [Account]) -> some View {
        let p = theme.palette
        let selected = destination == .account(a.key)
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
                    switch prefs.sidebarBalance {
                    case .balance: amount(cache.balance(a), selected: selected)
                    case .cleared: amount(cache.clearedBalance(a), selected: selected)
                    case .both:
                        VStack(alignment: .trailing, spacing: 0) {
                            amount(cache.balance(a), selected: selected)
                            HStack(spacing: 2) {
                                Image(systemName: "checkmark").font(.system(size: 7, weight: .bold))
                                amount(cache.clearedBalance(a), selected: selected)
                            }
                            .font(theme.font(10))
                            .help("Solde validé (opérations pointées)")
                        }
                    }
                }
            }
            .font(theme.font(12, weight: selected ? .semibold : .regular))
            .foregroundStyle((selected ? p.sidebarSelectionText : p.sidebarText).color)
            .padding(.vertical, 2 + theme.rowPadding).padding(.horizontal, 8)
            .background(selectionBackground(selected))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { rowHeight = $0 }
        .overlay(alignment: dropIndicator?.after == true ? .bottom : .top) {
            if dropIndicator?.key == a.key { DropLine(color: theme.accent.color) }
        }
        .draggable(a.key)
        .onDrop(of: [.plainText], delegate: AccountRowDropDelegate(
            key: a.key, height: rowHeight, indicator: $dropIndicator,
            perform: { key, after in
                _ = drop([key], before: after ? Self.next(after: a, in: list) : a, into: group)
            }))
        .contextMenu {
            Button("Modifier…") { onEditAccount(a) }
            if let i = list.firstIndex(where: { $0.key == a.key }) {
                Button("Monter") { _ = drop([a.key], before: list[i - 1], into: group) }.disabled(i == 0)
                Button("Descendre") {
                    _ = drop([a.key], before: i + 2 < list.count ? list[i + 2] : nil, into: group)
                }.disabled(i == list.count - 1)
            }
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

    /// Compte suivant dans la liste affichée (nil : le compte est le dernier, dépôt en fin de groupe).
    static func next(after a: Account, in list: [Account]) -> Account? {
        guard let i = list.firstIndex(where: { $0.key == a.key }), i + 1 < list.count else { return nil }
        return list[i + 1]
    }

    /// `target` nil : en fin de groupe.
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
    /// Solde utilisé pour les totaux des groupes et « Tous les comptes » : le validé s'il est seul affiché.
    private func totalBalance(_ a: Account) -> Int {
        prefs.sidebarBalance == .cleared ? cache.clearedBalance(a) : cache.balance(a)
    }

    private func amount(_ cents: Int, selected: Bool) -> some View {
        let p = theme.palette
        return Text(Money.format(cents)).monospacedDigit()
            .foregroundStyle((selected ? p.sidebarSelectionText : (cents < 0 ? p.sidebarNegative : p.sidebarSecondaryText)).color)
    }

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

/// Ligne visée par un glisser de compte, et côté (après si le pointeur est dans la moitié basse).
struct AccountDropIndicator: Equatable {
    var key: String
    var after: Bool
}

/// Repère de dépôt : trait de l'accent avec une pastille à gauche.
private struct DropLine: View {
    var color: Color
    var body: some View {
        HStack(spacing: 0) {
            Circle().stroke(color, lineWidth: 2).frame(width: 7, height: 7)
            Rectangle().fill(color).frame(height: 2)
        }
        .padding(.horizontal, 4)
        .offset(y: 0)
        .allowsHitTesting(false)
    }
}

/// Glisser-déposer d'un compte sur une ligne : position suivie en direct (repère avant / après), puis déplacement.
struct AccountRowDropDelegate: DropDelegate {
    var key: String
    var height: CGFloat
    @Binding var indicator: AccountDropIndicator?
    var perform: (String, Bool) -> Void

    private func after(_ info: DropInfo) -> Bool { info.location.y > height / 2 }

    func validateDrop(info: DropInfo) -> Bool { info.hasItemsConforming(to: [.plainText]) }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        let new = AccountDropIndicator(key: key, after: after(info))
        if indicator != new { indicator = new }
        return DropProposal(operation: .move)
    }

    func dropExited(info: DropInfo) { if indicator?.key == key { indicator = nil } }

    func performDrop(info: DropInfo) -> Bool {
        let after = after(info)
        indicator = nil
        guard let provider = info.itemProviders(for: [.plainText]).first else { return false }
        _ = provider.loadObject(ofClass: NSString.self) { object, _ in
            guard let moved = object as? String else { return }
            DispatchQueue.main.async { perform(moved, after) }
        }
        return true
    }
}
