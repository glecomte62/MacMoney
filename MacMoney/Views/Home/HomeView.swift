import SwiftData
import SwiftUI

struct HomeView: View {
    /// Clé du compte à ouvrir.
    var onOpenAccount: (String) -> Void
    var onOpenSchedules: () -> Void = {}
    var onOpenFixedCharges: () -> Void = {}
    var onOpenBanks: () -> Void = {}
    @Query(sort: \BankLink.createdAt) private var bankLinks: [BankLink]
    @Environment(\.modelContext) private var context
    @Query private var fixedCharges: [FixedCharge]
    @Query private var fixedChargeMonths: [FixedChargeMonth]
    @Environment(\.theme) private var theme
    @Query(sort: [SortDescriptor(\Account.order), SortDescriptor(\Account.name)]) private var accounts: [Account]
    @Query(filter: #Predicate<Transaction> { $0.isPlanned }, sort: \Transaction.date) private var planned: [Transaction]
    @Query private var schedules: [ScheduledTransaction]

    var body: some View {
        let p = theme.palette
        let visible = accounts.filter { !$0.hidden }
        let balances = Dictionary(visible.map { ($0.key, SidebarModel.balance($0)) }, uniquingKeysWith: { x, _ in x })
        let total = visible.filter(\.includedInTotal).reduce(0) { $0 + (balances[$1.key] ?? 0) }
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if visible.isEmpty {
                    EmptyStateView(title: "Aucun compte",
                                   message: "Clic droit dans la barre latérale, « Nouveau compte… », ou importez vos données d'iCompta.",
                                   value: 20)
                        .frame(minHeight: 320)
                } else {
                    HStack(alignment: .center, spacing: 24) {
                        BanknoteStackView(tier: Banknotes.tier(totalCents: total), width: 150)
                        VStack(alignment: .leading, spacing: 4) {
                            ThemedTitle(text: "Soldes au \(Day.format(Date()))")
                            Text(Money.format(total, currency: true))
                                .font(theme.font(28, weight: .semibold)).monospacedDigit()
                                .foregroundStyle((total < 0 ? p.debit : p.registerText).color)
                            Text("Total des comptes inclus").font(theme.font(11)).foregroundStyle(p.registerSecondaryText.color)
                        }
                    }
                    .padding(.bottom, 4)
                }
                if !visible.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(visible.enumerated()), id: \.element.key) { i, a in
                        let b = balances[a.key] ?? 0
                        Button { onOpenAccount(a.key) } label: {
                            HStack(spacing: 8) {
                                Circle().fill(a.displayColorHex.color).frame(width: 10, height: 10)
                                AccountIconView(account: a, size: 18)
                                Text(a.name)
                                Spacer()
                                Text(Money.format(b, currency: true)).monospacedDigit()
                                    .foregroundStyle((b < 0 ? p.debit : p.registerText).color)
                            }
                            .padding(.horizontal, 10).padding(.vertical, 4 + theme.rowPadding)
                            .background((theme.alternatingRows && i % 2 == 1 ? p.paperAlt : p.paper).color)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    HStack {
                        Text("Total").font(theme.font(13, weight: .semibold))
                        Spacer()
                        Text(Money.format(total, currency: true)).font(theme.font(13, weight: .semibold)).monospacedDigit()
                            .foregroundStyle((total < 0 ? p.debit : p.registerText).color)
                    }
                    .padding(10)
                    .background(p.paper.color)
                    .overlay(alignment: .top) { Rectangle().fill(p.paperLine.color).frame(height: 1) }
                }
                .font(theme.font(13))
                .foregroundStyle(p.registerText.color)
                .background(PaperBackground())
                .clipShape(RoundedRectangle(cornerRadius: theme.style.cornerRadius, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: theme.style.cornerRadius, style: .continuous).strokeBorder(p.fieldBorder.color))
                .shadow(color: .black.opacity(theme.style.relief ? 0.2 : 0), radius: 3, y: 2)
                .frame(maxWidth: 560)
                Text("Cliquez sur un compte pour ouvrir son registre.")
                    .font(theme.font(11)).foregroundStyle(p.registerSecondaryText.color)
                UpcomingSchedulesCard(planned: planned, schedules: schedules, onOpen: onOpenSchedules)
                    .frame(maxWidth: 560)
                if !bankLinks.isEmpty {
                    BanksHomeCard(links: bankLinks, onOpen: onOpenBanks).frame(maxWidth: 560)
                }
                if !fixedCharges.isEmpty, let r = try? FixedChargeSource.compute(year: Calendar.current.component(.year, from: Date()), context: context) {
                    FixedChargesHomeCard(result: r, onOpen: onOpenFixedCharges).frame(maxWidth: 560)
                }
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .themedSurface(.window)
        .navigationTitle("Accueil")
    }
}

/// Accueil : opérations prévues arrivées à échéance et échéances des 10 prochains jours.
struct UpcomingSchedulesCard: View {
    var planned: [Transaction]
    var schedules: [ScheduledTransaction]
    var onOpen: () -> Void
    var today: Date = Date()
    @Environment(\.theme) private var theme

    struct Item: Identifiable {
        var date: Date
        var payee: String
        var account: String
        var amountCents: Int
        var id: String
    }

    static func items(planned: [Transaction], schedules: [ScheduledTransaction], today: Date, days: Int = 10) -> (arrived: Int, upcoming: [Item]) {
        let start = Day.normalize(today)
        let end = Day.calendar.date(byAdding: .day, value: days, to: start) ?? start
        var groups = Set<UUID>()
        let unique = planned.filter { t in
            guard !t.isDeleted else { return false }
            guard let g = t.transferGroupID else { return true }
            return groups.insert(g).inserted
        }
        let arrived = unique.filter { $0.date <= start }.count
        var items = unique.filter { $0.date > start && $0.date <= end }.map {
            Item(date: $0.date, payee: $0.payee, account: $0.account?.name ?? "", amountCents: $0.amountCents, id: $0.uid.uuidString)
        }
        // Occurrences pas encore créées (horizon plus court que 10 jours).
        for s in schedules where !s.isDeleted {
            for i in s.recurrence.indices(from: s.nextIndex, through: end) where s.recurrence.date(at: i) > start {
                items.append(Item(date: s.recurrence.date(at: i), payee: s.payee, account: s.account?.name ?? "",
                                  amountCents: s.amountCents, id: "\(s.uid)#\(i)"))
            }
        }
        return (arrived, items.sorted { ($0.date, $0.payee) < ($1.date, $1.payee) })
    }

    var body: some View {
        let p = theme.palette
        let (arrived, upcoming) = Self.items(planned: planned, schedules: schedules, today: today)
        if arrived > 0 || !upcoming.isEmpty {
            ReportCard(title: "Échéances des 10 prochains jours") {
                if arrived > 0 {
                    Button(action: onOpen) {
                        HStack(spacing: 6) {
                            Image(systemName: "bell.badge.fill").foregroundStyle(theme.accent.color)
                            Text("\(arrived) opération\(arrived > 1 ? "s" : "") prévue\(arrived > 1 ? "s" : "") arrivée\(arrived > 1 ? "s" : "") à échéance : à valider")
                            Spacer()
                            Image(systemName: "chevron.right").foregroundStyle(p.registerSecondaryText.color)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                ForEach(upcoming.prefix(8)) { item in
                    HStack(spacing: 8) {
                        Text(Day.format(item.date)).monospacedDigit().foregroundStyle(p.registerSecondaryText.color)
                        Text(item.payee).lineLimit(1)
                        Text(item.account).foregroundStyle(p.registerSecondaryText.color).lineLimit(1)
                        Spacer()
                        Text(Money.format(item.amountCents, currency: true)).monospacedDigit()
                            .foregroundStyle((item.amountCents < 0 ? p.debit : p.credit).color)
                    }
                }
                if upcoming.isEmpty { Text("Rien de prévu dans les 10 prochains jours.").foregroundStyle(p.registerSecondaryText.color) }
            }
            .font(theme.font(12)).foregroundStyle(p.registerText.color)
        }
    }
}

/// Accueil : charges fixes du mois en cours.
struct FixedChargesHomeCard: View {
    var result: FixedChargeSource.Result
    var onOpen: () -> Void
    @Environment(\.theme) private var theme

    var body: some View {
        let p = theme.palette
        let month = ReportMonth(containing: Date()).month
        let cells = result.charges.compactMap { result.grid[.init(charge: $0.uid.uuidString, month: month)] }.filter { $0.state != .notDue }
        let passed = cells.filter { $0.state == .paid || $0.state == .mismatch }.count
        let late = cells.filter { $0.state == .missing }.count
        let s = result.summaries[month - 1]
        Button(action: onOpen) {
            ReportCard(title: "Charges fixes de \(ReportMonth(containing: Date()).label)") {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("\(passed) / \(cells.count) passées" + (late > 0 ? " · \(late) en retard" : ""))
                        Text("À verser chaque mois : \(Money.format(result.monthlyDeposit, currency: true))")
                            .foregroundStyle(p.registerSecondaryText.color)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 3) {
                        Text("Payé \(Money.format(s.paid, currency: true))").monospacedDigit()
                        Text("sur \(Money.format(s.toPay, currency: true))").monospacedDigit().foregroundStyle(p.registerSecondaryText.color)
                    }
                    Image(systemName: "chevron.right").foregroundStyle(p.registerSecondaryText.color)
                }
                .font(theme.font(12)).foregroundStyle(p.registerText.color)
            }
        }
        .buttonStyle(.plain)
    }
}

/// Accueil : comptes reliés à leur banque, dernière synchronisation et autorisations à renouveler.
struct BanksHomeCard: View {
    var links: [BankLink]
    var onOpen: () -> Void
    @Environment(\.theme) private var theme

    var body: some View {
        let p = theme.palette
        let expired = links.filter { BankSync.consent($0) == .expired }.count
        let soon = links.filter { if case .expiresSoon = BankSync.consent($0) { true } else { false } }.count
        let last = links.compactMap(\.lastSync).max()
        Button(action: onOpen) {
            ReportCard(title: "Banques") {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("\(links.count) compte(s) relié(s)" + (last.map { " · synchronisé le \(Day.format($0))" } ?? " · jamais synchronisé"))
                        if expired > 0 {
                            Text("\(expired) autorisation(s) expirée(s) : reconnectez").foregroundStyle(p.debit.color)
                        } else if soon > 0 {
                            Text("\(soon) autorisation(s) à renouveler bientôt").foregroundStyle(Color(red: 0.80, green: 0.55, blue: 0.05))
                        }
                    }
                    Spacer()
                    Image(systemName: "chevron.right").foregroundStyle(p.registerSecondaryText.color)
                }
                .font(theme.font(12)).foregroundStyle(p.registerText.color)
            }
        }
        .buttonStyle(.plain)
    }
}
