import SwiftData
import SwiftUI

struct HomeView: View {
    /// Clé du compte à ouvrir.
    var onOpenAccount: (String) -> Void
    var onOpenSchedules: () -> Void = {}
    var onOpenFixedCharges: () -> Void = {}
    var onOpenBudget: () -> Void = {}
    var onOpenBanks: () -> Void = {}
    @Query(sort: \BankLink.createdAt) private var bankLinks: [BankLink]
    @Environment(\.modelContext) private var context
    @Query private var fixedCharges: [FixedCharge]
    @Query private var fixedChargeMonths: [FixedChargeMonth]
    @Query private var budgetEnvelopes: [BudgetEnvelope]
    @Query private var budgetSetups: [BudgetSetup]
    @Environment(\.theme) private var theme
    @Query(sort: [SortDescriptor(\Account.order), SortDescriptor(\Account.name)]) private var accounts: [Account]
    @Query(filter: #Predicate<Transaction> { $0.isPlanned }, sort: \Transaction.date) private var planned: [Transaction]
    @Query private var schedules: [ScheduledTransaction]
    @State private var contentWidth: CGFloat = 1200
    @Query(sort: \AccountGroup.order) private var groups: [AccountGroup]
    @Environment(AppPreferences.self) private var prefs
    @Environment(DataCache.self) private var cache

    var body: some View {
        let visible = accounts.filter { !$0.hidden }
        let sections = SidebarModel.homeSections(accounts: accounts, groups: groups, hiddenOnHome: prefs.isHiddenOnHome,
                                                 balance: cache.balance)
        let shown = sections.flatMap(\.accounts)
        let balances = Dictionary(shown.map { ($0.key, cache.balance($0)) }, uniquingKeysWith: { x, _ in x })
        // Clé : les comptes affichés (l'ordre fixe les couleurs) ; le reste dépend de la base, donc du cache.
        let projections = cache.value("loans|" + shown.map(\.key).joined(separator: ",")) { LoanOutlook.projections(shown) }
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if visible.isEmpty {
                    EmptyStateView(title: "Aucun compte",
                                   message: "Clic droit dans la barre latérale, « Nouveau compte… », ou importez vos données d'iCompta.",
                                   value: 20)
                        .frame(minHeight: 320)
                } else {
                    header(sections, projections: projections)
                    let wide = contentWidth >= 560 + 24 + 440
                    let left = leftColumn(sections: sections, balances: balances, projections: projections)
                    if wide {
                        HStack(alignment: .top, spacing: 24) {
                            left.frame(width: 560)
                            if !projections.isEmpty { LoanChartsView(projections: projections).frame(maxWidth: 900) }
                        }
                    } else {
                        VStack(alignment: .leading, spacing: 16) {
                            left.frame(maxWidth: 560)
                            if !projections.isEmpty { LoanChartsView(projections: projections).frame(maxWidth: 900) }
                        }
                    }
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        // Largeur disponible : graphiques à droite de la liste si elle le permet, sinon dessous.
        .onGeometryChange(for: CGFloat.self) { $0.size.width - 40 } action: { contentWidth = $0 }
        .themedSurface(.window)
        .navigationTitle("Accueil")
    }

    /// Un chiffre par groupe affiché (comptes, épargne…), les groupes de prêts réunis en « Prêts », puis le net :
    /// une tuile chacun, de même taille, le net mis en avant.
    private func header(_ sections: [SidebarModel.Section], projections: [LoanOutlook.Projection]) -> some View {
        let tiles = Self.tiles(sections: sections, net: SidebarModel.grandTotal(accounts: accounts, balance: cache.balance),
                               projections: projections)
        let debt = cache.value("debtRatio") {
            DebtRatio.compute(ReportSource.entries(accounts: ReportSource.accounts(accounts)))
        }
        let radius = theme.style.cornerRadius + 4
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 16) {
                BanknoteStackView(tier: Banknotes.tier(totalCents: tiles.first?.cents ?? 0), width: 96)
                VStack(alignment: .leading, spacing: 3) {
                    ThemedTitle(text: "Soldes au \(Day.format(Date()))")
                    Text("Comptes inclus dans le total, groupes affichés dans l'Accueil.")
                        .font(theme.font(11)).foregroundStyle(theme.palette.registerSecondaryText.color)
                }
                Spacer(minLength: 12)
                DebtRatioBadge(result: debt)
            }
            // Toutes les tuiles sur une ligne si la largeur le permet, sinon en grille.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(tiles) { HomeTotalTile(tile: $0).frame(minWidth: 165, maxWidth: 300) }
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 190, maximum: 320), spacing: 12, alignment: .top)],
                          alignment: .leading, spacing: 12) {
                    ForEach(tiles) { HomeTotalTile(tile: $0) }
                }
            }
        }
        .padding(16)
        .background {
            RoundedRectangle(cornerRadius: radius, style: .continuous).fill(theme.palette.paperAlt.color)
            EuroNotesBackdrop().clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        }
        .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(theme.palette.fieldBorder.color))
        .padding(.bottom, 4)
    }

    struct Tile: Identifiable, Equatable {
        var id: String { label }
        var label: String
        var symbol: String
        var tint: UInt32
        var cents: Int
        var detail: String
        var emphasized = false
    }

    /// Tuiles de l'en-tête (testable) : groupes non-prêts, puis « Prêts » (capital restant dû, mensualités), puis le net.
    static func tiles(sections: [SidebarModel.Section], net: Int, projections: [LoanOutlook.Projection]) -> [Tile] {
        let isLoans: (SidebarModel.Section) -> Bool = { s in !s.accounts.isEmpty && s.accounts.allSatisfy { $0.kind == .loan } }
        var tiles = sections.filter { !isLoans($0) }.map { s -> Tile in
            let kind = mainKind(s.accounts)
            let n = s.accounts.count
            return Tile(label: label(s.title), symbol: kind.symbol, tint: tint(kind), cents: s.total,
                        detail: "\(n) compte\(n > 1 ? "s" : "")")
        }
        let loanSections = sections.filter(isLoans)
        if !loanSections.isEmpty {
            let n = loanSections.reduce(0) { $0 + $1.accounts.count }
            let monthly = projections.filter { $0.endMonth != nil }.reduce(0) { $0 + $1.monthlyCents }
            var detail = "\(n) prêt\(n > 1 ? "s" : "") · capital restant dû"
            if monthly > 0 { detail = "\(n) prêt\(n > 1 ? "s" : "") · \(Money.format(monthly, currency: true)) / mois" }
            tiles.append(Tile(label: "Prêts", symbol: "house.fill", tint: tint(.loan),
                              cents: loanSections.reduce(0) { $0 + $1.total }, detail: detail))
        }
        tiles.append(Tile(label: "Net", symbol: "scalemass.fill", tint: 0x5B3A22, cents: net,
                          detail: "avoirs moins dettes", emphasized: true))
        return tiles
    }

    /// Type le plus fréquent du groupe (symbole et couleur de sa tuile).
    static func mainKind(_ accounts: [Account]) -> AccountKind {
        let counts = Dictionary(grouping: accounts, by: \.kind).mapValues(\.count)
        return accounts.map(\.kind).max { (counts[$0] ?? 0) < (counts[$1] ?? 0) } ?? .other
    }

    static func tint(_ kind: AccountKind) -> UInt32 {
        switch kind {
        case .checking: 0x257DE0
        case .savings: 0x008A17
        case .creditCard: 0xF47230
        case .loan: 0xEC4647
        case .cash: 0xF2A600
        case .investment: 0x00B894
        case .other: 0x8A8A8A
        }
    }

    /// « EPARGNE » → « Épargne » : titres de groupe lisibles hors de la barre latérale (accents rétablis pour
    /// les mots courants écrits en majuscules sans accent).
    static func label(_ title: String) -> String {
        let s = title.prefix(1).uppercased() + title.dropFirst().lowercased()
        let accents = ["Epargne": "Épargne", "Prets": "Prêts", "Credits": "Crédits", "Especes": "Espèces",
                       "Cartes de credit": "Cartes de crédit", "Credit": "Crédit", "Pret": "Prêt"]
        if let fixed = accents[s] { return fixed }
        for (plain, accented) in accents where s.hasPrefix(plain + " ") {
            return accented + s.dropFirst(plain.count)
        }
        return s
    }

    /// Carte Budget : mois en cours, et mois précédent s'il reste quelque chose à mettre de côté.
    @ViewBuilder private var budgetCard: some View {
        let now = ReportMonth(containing: Date())
        let prev = now.previous
        let entries = cache.value("budget.entries") { BudgetSource.entries(context: context) }
        let current = BudgetSource.cachedMonth(now, cache: cache, context: context)
        let previous = BudgetSource.cachedMonth(prev, cache: cache, context: context)
        let toSave = BudgetSource.previousToSave(now: now, entries: entries, context: context).toSave
        BudgetHomeCard(current: current, previous: previous, previousToSave: toSave, onOpen: onOpenBudget)
    }

    @ViewBuilder
    private func leftColumn(sections: [SidebarModel.Section], balances: [String: Int], projections: [LoanOutlook.Projection]) -> some View {
        let p = theme.palette
        let byKey = Dictionary(projections.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
        VStack(alignment: .leading, spacing: 12) {
            ForEach(sections) { s in
                listCard(title: Self.label(s.title), accounts: s.accounts, balances: balances, total: s.total, loans: byKey)
            }
            Text("Cliquez sur un compte pour ouvrir son registre. Clic droit sur un groupe de la barre latérale : « Afficher dans l'Accueil ».")
                .font(theme.font(11)).foregroundStyle(p.registerSecondaryText.color)
                .fixedSize(horizontal: false, vertical: true)
            UpcomingSchedulesCard(planned: planned, schedules: schedules, onOpen: onOpenSchedules)
            if !bankLinks.isEmpty { BanksHomeCard(links: bankLinks, onOpen: onOpenBanks) }
            if !fixedCharges.isEmpty, let r = fixedChargesThisYear {
                FixedChargesHomeCard(result: r, onOpen: onOpenFixedCharges)
            }
            if budgetEnvelopes.contains(where: { $0.category != nil }) { budgetCard }
        }
    }

    /// Charges fixes de l'année en cours (carte de l'Accueil), gardées jusqu'au prochain enregistrement.
    private var fixedChargesThisYear: FixedChargeSource.Result? {
        let year = Calendar.current.component(.year, from: Date())
        return try? cache.attempt("fixed|\(year)") { try FixedChargeSource.compute(year: year, context: context) }.get()
    }

    /// Liste de soldes ; pour les prêts, la mensualité et la fin prévue sous le nom.
    private func listCard(title: String, accounts list: [Account], balances: [String: Int], total: Int,
                          loans: [String: LoanOutlook.Projection]) -> some View {
        let p = theme.palette
        return VStack(spacing: 0) {
            HStack {
                Text(title.uppercased()).font(theme.font(11, weight: .semibold)).foregroundStyle(p.registerSecondaryText.color)
                Spacer()
            }
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(p.paper.color)
            ForEach(Array(list.enumerated()), id: \.element.key) { i, a in
                let b = balances[a.key] ?? 0
                Button { onOpenAccount(a.key) } label: {
                    HStack(spacing: 8) {
                        Circle().fill(a.displayColorHex.color).frame(width: 10, height: 10)
                        AccountIconView(account: a, size: 18)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(a.name)
                            if let l = loans[a.key], l.monthlyCents > 0 {
                                Text(loanDetail(l)).font(theme.font(10.5)).foregroundStyle(p.registerSecondaryText.color)
                            }
                            if a.kind == .investment, !a.securities.isEmpty { portfolioDetail(a) }
                        }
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
    }

    /// Compte Placements : valeur des titres, plus-value latente, rappel si un cours est ancien.
    private func portfolioDetail(_ a: Account) -> some View {
        let p = theme.palette
        let s = cache.value("portfolio|\(a.key)") { PortfolioStore.summary(a) }
        return HStack(spacing: 6) {
            Text("Titres \(Money.format(s.securitiesCents, currency: true)) · \(GainText.signed(s.unrealizedCents))")
                .foregroundStyle((s.unrealizedCents < 0 ? p.debit : p.registerSecondaryText).color)
            if s.missingPrice || s.stale {
                Text(s.missingPrice ? "cours manquant" : "cours à mettre à jour").foregroundStyle(Color.orange)
            }
        }
        .font(theme.font(10.5))
    }

    private func loanDetail(_ l: LoanOutlook.Projection) -> String {
        var text = "\(Money.format(l.monthlyCents, currency: true)) / mois"
        if let end = l.endMonth { text += " · fin \(end.formatted(.dateTime.month(.twoDigits).year()))" }
        return text + (l.isEstimated ? " (estimé)" : "")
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

/// Tuile d'un total de l'Accueil : icône colorée, libellé, montant, détail.
struct HomeTotalTile: View {
    var tile: HomeView.Tile
    @Environment(\.theme) private var theme

    var body: some View {
        let p = theme.palette
        let radius = theme.style.cornerRadius + 2
        let tone = (tile.cents < 0 ? p.debit : p.credit).color
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: tile.symbol)
                    .font(.system(size: 12, weight: .semibold)).foregroundStyle(.white)
                    .frame(width: 24, height: 24)
                    .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(tile.tint.color))
                    .accessibilityHidden(true)
                Text(tile.label).font(theme.font(12, weight: .semibold)).foregroundStyle(p.registerSecondaryText.color)
                    .lineLimit(1)
            }
            Text(Money.format(tile.cents, currency: true))
                .font(theme.font(tile.emphasized ? 24 : 22, weight: .semibold)).monospacedDigit()
                .foregroundStyle((tile.cents < 0 ? p.debit : p.registerText).color)
                .lineLimit(1).minimumScaleFactor(0.6)
            Text(tile.detail).font(theme.font(11)).foregroundStyle(p.registerSecondaryText.color).lineLimit(1)
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: radius, style: .continuous).fill(p.paper.color)
            if tile.emphasized {
                RoundedRectangle(cornerRadius: radius, style: .continuous).fill(tone.opacity(0.07))
            }
        }
        .overlay(alignment: .leading) {
            // Liseré de couleur à gauche, comme une étiquette.
            UnevenRoundedRectangle(topLeadingRadius: radius, bottomLeadingRadius: radius, style: .continuous)
                .fill(tile.emphasized ? tone : tile.tint.color).frame(width: 4)
        }
        .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous)
            .strokeBorder(tile.emphasized ? tone.opacity(0.55) : p.fieldBorder.color, lineWidth: tile.emphasized ? 1.5 : 1))
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .shadow(color: .black.opacity(theme.style.relief ? 0.12 : 0), radius: 2, y: 1)
        .accessibilityElement(children: .combine)
    }
}
