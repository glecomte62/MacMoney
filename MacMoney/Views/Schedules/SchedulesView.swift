import AppKit
import SwiftData
import SwiftUI

/// Écran Échéances : opérations prévues arrivées à échéance, puis la liste des échéances.
struct SchedulesView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.theme) private var theme
    @Environment(DataCache.self) private var cache
    @Query private var schedules: [ScheduledTransaction]
    @Query(filter: #Predicate<Transaction> { $0.isPlanned }, sort: \Transaction.date) private var planned: [Transaction]
    @AppStorage(ScheduleEngine.horizonKey) private var horizon = 31
    @State private var editing: EditRequest?
    @State private var deleting: ScheduledTransaction?
    @State private var error: String?
    @State private var info: String?

    struct EditRequest: Identifiable {
        var schedule: ScheduledTransaction?
        let id = UUID()
    }

    private var arrived: [Transaction] {
        let today = Day.normalize(Date())
        var groups = Set<UUID>()
        return planned.filter { t in
            guard t.date <= today, !t.isDeleted else { return false }
            guard let g = t.transferGroupID else { return true }
            return groups.insert(g).inserted
        }
    }

    private var sorted: [(schedule: ScheduledTransaction, next: Date?)] {
        // Prochaine date : une requête par échéance, gardée jusqu'au prochain enregistrement.
        let next = cache.value("schedules.next") {
            Dictionary(schedules.filter { !$0.isDeleted }.map { ($0.persistentModelID, ScheduleEngine.nextDate($0, context: context)) },
                       uniquingKeysWith: { a, _ in a })
        }
        return schedules.filter { !$0.isDeleted }
            .map { s in (s, next[s.persistentModelID] ?? ScheduleEngine.nextDate(s, context: context)) }
            .sorted { ($0.next ?? .distantFuture, $0.schedule.payee) < ($1.next ?? .distantFuture, $1.schedule.payee) }
    }

    var body: some View {
        let p = theme.palette
        let items = sorted
        let active = items.filter { $0.next != nil }
        let finished = items.filter { $0.next == nil }
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                ThemedTitle(text: "Échéances")
                Spacer()
                Text("Opérations prévues créées").font(theme.font(11)).foregroundStyle(p.registerSecondaryText.color)
                Picker("", selection: $horizon) {
                    ForEach(ScheduleEngine.horizonChoices, id: \.days) { Text($0.days == 0 ? $0.label : "\($0.label) à l'avance").tag($0.days) }
                }
                .labelsHidden().frame(width: 170)
                .onChange(of: horizon) { generate() }
                Button("Reprendre les échéances d'iCompta…", action: importFromICompta)
                    .buttonStyle(ThemedButtonStyle(prominent: schedules.isEmpty))
                    .help("Ajoute les échéances d'iCompta des comptes présents dans Mac Money. Reprenez d'abord les catégories.")
                Button("Nouvelle échéance…") { editing = EditRequest(schedule: nil) }
                    .buttonStyle(ThemedButtonStyle(prominent: !schedules.isEmpty))
            }
            .padding(12)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if let info { Text(info).font(theme.font(11)).foregroundStyle(p.registerText.color) }
                    if !arrived.isEmpty { arrivedCard }
                    if items.isEmpty {
                        EmptyStateView(title: "Aucune échéance",
                                       message: "Créez vos opérations récurrentes (loyer, abonnements, salaire…) ou reprenez celles d'iCompta.",
                                       value: 50)
                            .frame(minHeight: 300)
                    } else {
                        ReportCard(title: "Échéances (\(active.count))") {
                            VStack(spacing: 0) {
                                ForEach(Array(active.enumerated()), id: \.element.schedule.uid) { i, item in
                                    row(item.schedule, next: item.next, odd: i % 2 == 1)
                                }
                            }
                        }
                        if !finished.isEmpty {
                            ReportCard(title: "Terminées (\(finished.count))") {
                                VStack(spacing: 0) {
                                    ForEach(Array(finished.enumerated()), id: \.element.schedule.uid) { i, item in
                                        row(item.schedule, next: nil, odd: i % 2 == 1)
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 12).padding(.bottom, 12)
                .frame(maxWidth: 1100, alignment: .topLeading)
                .frame(maxWidth: .infinity, alignment: .topLeading)
            }
            ThemedStatusBar(cells: ["\(schedules.count) échéance\(schedules.count > 1 ? "s" : "")",
                                    "\(arrived.count) arrivée\(arrived.count > 1 ? "s" : "") à échéance"])
        }
        .themedSurface(.window)
        .navigationTitle("Échéances")
        .onAppear(perform: generate)
        .sheet(item: $editing) { ScheduleEditorSheet(schedule: $0.schedule) }
        .confirmationDialog("Supprimer l'échéance « \(deleting?.payee ?? "") » ?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } })) {
            Button("Supprimer", role: .destructive) {
                if let s = deleting { run { try ScheduleEngine.delete(s, context: context) } }
                deleting = nil
            }
        } message: {
            Text("Ses opérations prévues sont supprimées ; les opérations déjà validées restent dans les comptes.")
        }
        .alert("Échéances", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK") { error = nil }
        } message: { Text(error ?? "") }
    }

    // MARK: - Arrivées à échéance

    private var arrivedCard: some View {
        let p = theme.palette
        return ReportCard(title: "Arrivées à échéance (\(arrived.count))") {
            Text("Ces opérations prévues ont atteint leur date. Validez-les quand elles sont passées sur le compte.")
                .font(theme.font(11)).foregroundStyle(p.registerSecondaryText.color)
            VStack(spacing: 0) {
                ForEach(Array(arrived.enumerated()), id: \.element.uid) { i, t in
                    HStack(spacing: 8) {
                        Text(Day.format(t.date)).monospacedDigit().foregroundStyle(p.registerSecondaryText.color).frame(width: 64, alignment: .leading)
                        categoryIcon(t.orderedSplits.first?.category, transfer: t.transferGroupID != nil)
                        Text(t.payee).lineLimit(1)
                        Text(describe(t)).foregroundStyle(p.registerSecondaryText.color).lineLimit(1)
                        Spacer(minLength: 8)
                        amount(t.amountCents)
                        Button("Valider") { run { try ScheduleEngine.validate(t, context: context) } }
                            .buttonStyle(ThemedButtonStyle(prominent: true))
                        Button("Supprimer") { run { try TransactionStore.delete(t, context: context) } }
                            .buttonStyle(ThemedButtonStyle(prominent: false))
                    }
                    .padding(.horizontal, 6).padding(.vertical, 3)
                    .background((theme.alternatingRows && i % 2 == 1 ? p.paperAlt : p.paper).color)
                }
            }
            HStack {
                Spacer()
                Button("Tout valider (\(arrived.count))") { run { _ = try ScheduleEngine.validateAll(context: context) } }
                    .buttonStyle(ThemedButtonStyle(prominent: false))
            }
        }
        .font(theme.font(12)).foregroundStyle(p.registerText.color)
    }

    private func describe(_ t: Transaction) -> String {
        let account = t.account?.name ?? ""
        if t.transferGroupID != nil, let peer = try? TransactionStore.peer(of: t, context: context), let other = peer.account {
            return t.amountCents < 0 ? "\(account) → \(other.name)" : "\(other.name) → \(account)"
        }
        if t.splits.count > 1 { return "\(account) · ventilée" }
        return [account, t.orderedSplits.first?.category?.path].compactMap { $0 }.joined(separator: " · ")
    }

    // MARK: - Ligne d'échéance

    private func row(_ s: ScheduledTransaction, next: Date?, odd: Bool) -> some View {
        let p = theme.palette
        let r = s.recurrence
        return HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(next.map(Day.format) ?? "—").monospacedDigit()
                if let next { Text(relative(next)).font(theme.font(10)).foregroundStyle(p.registerSecondaryText.color) }
            }
            .frame(width: 78, alignment: .leading)
            categoryIcon(s.orderedSplits.first?.category, transfer: s.transferAccount != nil)
            VStack(alignment: .leading, spacing: 1) {
                Text(s.payee.isEmpty ? "Sans bénéficiaire" : s.payee).lineLimit(1)
                Text(scheduleDetail(s)).font(theme.font(10)).foregroundStyle(p.registerSecondaryText.color).lineLimit(1)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 1) {
                Text(r.label)
                Text(r.remainingLabel(next: s.nextIndex)).font(theme.font(10)).foregroundStyle(p.registerSecondaryText.color)
            }
            amount(s.amountCents).frame(width: 110, alignment: .trailing)
            Button("Saisir maintenant") { run { try ScheduleEngine.enterNow(s, context: context) } }
                .buttonStyle(ThemedButtonStyle(prominent: false)).disabled(next == nil)
                .help("Passe la prochaine occurrence dans le compte, à sa date.")
            Button("Sauter") { run { try ScheduleEngine.skip(s, context: context) } }
                .buttonStyle(ThemedButtonStyle(prominent: false)).disabled(next == nil)
                .help("Ignore la prochaine occurrence.")
            Menu {
                Button("Modifier…") { editing = EditRequest(schedule: s) }
                Divider()
                Button("Supprimer…", role: .destructive) { deleting = s }
            } label: { Image(systemName: "ellipsis.circle") }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).frame(width: 24)
        }
        .font(theme.font(12)).foregroundStyle(p.registerText.color)
        .padding(.horizontal, 6).padding(.vertical, 4)
        .background((theme.alternatingRows && odd ? p.paperAlt : p.paper).color)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { editing = EditRequest(schedule: s) }
    }

    private func scheduleDetail(_ s: ScheduledTransaction) -> String {
        let account = s.account?.name ?? "Compte supprimé"
        if let other = s.transferAccount {
            return s.amountCents < 0 ? "Virement \(account) → \(other.name)" : "Virement \(other.name) → \(account)"
        }
        if s.splits.count > 1 { return "\(account) · ventilée (\(s.splits.count) lignes)" }
        return [account, s.orderedSplits.first?.category?.path ?? "Sans catégorie"].joined(separator: " · ")
    }

    private func relative(_ d: Date) -> String {
        let days = Day.calendar.dateComponents([.day], from: Day.normalize(Date()), to: d).day ?? 0
        switch days {
        case ..<(-1): return "il y a \(-days) jours"
        case -1: return "hier"
        case 0: return "aujourd'hui"
        case 1: return "demain"
        default: return "dans \(days) jours"
        }
    }

    @ViewBuilder private func categoryIcon(_ c: Category?, transfer: Bool) -> some View {
        if transfer {
            CategoryIconView(symbol: "arrow.left.arrow.right", colorHex: nil)
        } else if let c {
            CategoryIconView(category: c)
        } else {
            CategoryIconView(symbol: CategoryIcons.neutral, colorHex: nil).opacity(0.4)
        }
    }

    private func amount(_ cents: Int) -> some View {
        Text(Money.format(cents, currency: true)).monospacedDigit()
            .foregroundStyle((cents < 0 ? theme.palette.debit : theme.palette.credit).color)
    }

    // MARK: - Actions

    private func run(_ action: () throws -> Void) {
        do { try action() } catch { self.error = error.localizedDescription }
    }

    private func generate() {
        run { try ScheduleEngine.generateAll(context: context, horizonDays: horizon) }
    }

    private func importFromICompta() {
        var source = IComptaCategoryImport.defaultSource
        if !FileManager.default.fileExists(atPath: source.path) {
            let panel = NSOpenPanel()
            panel.message = "Choisissez le fichier iCompta (.cdb)"
            panel.allowedContentTypes = [.init(filenameExtension: "cdb") ?? .data]
            guard panel.runModal() == .OK, let url = panel.url else { return }
            source = url
        }
        do {
            try context.save()
            try ImportInbox.backup(context: context, reason: "avant-import-echeances-icompta")
            info = IComptaScheduleImport.message(try IComptaScheduleImport.merge(source: source, context: context))
        } catch {
            self.error = "Échéances non reprises : \(error.localizedDescription)"
        }
    }
}
