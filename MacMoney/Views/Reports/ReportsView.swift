import SwiftData
import SwiftUI

/// Écran Rapports : période au choix, synthèse, dépenses par catégorie, revenus / dépenses par mois.
struct ReportsView: View {
    var storeURL: URL?
    /// Double-clic sur une opération de la liste d'une catégorie : ouvre le registre de son compte.
    var onOpenTransaction: (Account, UUID) -> Void = { _, _ in }
    @Environment(\.modelContext) private var context
    @Environment(\.theme) private var theme
    @Environment(AppPreferences.self) private var prefs
    @Environment(DataCache.self) private var cache
    @Query(sort: [SortDescriptor(\Account.order), SortDescriptor(\Account.name)]) private var accounts: [Account]
    @Query(sort: \Category.name) private var categories: [Category]
    @AppStorage("reports.period") private var periodRaw = ReportPeriod.thisMonth.rawValue
    @AppStorage("reports.month") private var chosenMonth = 0
    @AppStorage("reports.grouping") private var groupingRaw = ReportGrouping.sub.rawValue
    @State private var showPDF = false
    @State private var showAnnualPDF = false
    /// Ligne de l'arbre dont on affiche les opérations (double-clic).
    @State private var openedKey: OpenedKey?

    private struct OpenedKey: Identifiable { var key: String; var id: String { key } }

    private var period: ReportPeriod { ReportPeriod(rawValue: periodRaw) ?? .thisMonth }
    private var grouping: ReportGrouping { ReportGrouping(rawValue: groupingRaw) ?? .sub }

    var body: some View {
        let p = theme.palette
        let months = period.months(chosen: chosenMonth)
        // Recalculé seulement quand la base, la période, le regroupement, le thème ou les groupes d'archives changent
        // (sinon chaque redessin de l'écran relisait toutes les opérations).
        let hidden = prefs.homeHiddenGroups.map { $0.sorted().joined(separator: "\u{1F}") } ?? "auto"
        let key = "report|\(months.map(\.id))|\(grouping.rawValue)|\(theme.isDark)|\(hidden)"
        let data = cache.value(key) {
            ReportData.make(accounts: accounts, categories: categories, grouping: grouping, months: months, dark: theme.isDark,
                            archived: prefs.isHiddenOnHome)
        }
        let single = months.count == 1
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    ThemedTitle(text: title(months))
                    Spacer()
                    Picker("Période", selection: $periodRaw) {
                        ForEach(ReportPeriod.allCases) { Text($0.label).tag($0.rawValue) }
                    }
                    .labelsHidden().frame(width: 170)
                    if period == .chosenMonth {
                        Picker("Mois", selection: Binding(get: { months.first?.id ?? 0 }, set: { chosenMonth = $0 })) {
                            ForEach(ReportMonth(containing: Date()).lastMonths(60).reversed()) { Text($0.title).tag($0.id) }
                        }
                        .labelsHidden().frame(width: 150)
                    }
                    Picker("Anneau", selection: $groupingRaw) {
                        ForEach(ReportGrouping.allCases) { Text($0.label).tag($0.rawValue) }
                    }
                    .labelsHidden().frame(width: 200)
                    Button("Rapport PDF du mois…") { showPDF = true }
                        .buttonStyle(ThemedButtonStyle(prominent: true))
                    Button("Rapport annuel PDF…") { showAnnualPDF = true }
                        .buttonStyle(ThemedButtonStyle(prominent: true))
                }
                ReportSummary(data: data)
                ReportCard(title: "Dépenses par catégorie") {
                    if data.categories.isEmpty {
                        Text("Aucune dépense sur la période.").font(theme.font(11)).foregroundStyle(p.registerSecondaryText.color)
                    } else {
                        CategoryDonut(data: data)
                    }
                }
                ReportCard(title: "Détail par catégorie") {
                    if data.tree.isEmpty {
                        Text("Aucune opération sur la période.").font(theme.font(11)).foregroundStyle(p.registerSecondaryText.color)
                    } else {
                        Text("Cliquez une catégorie pour la replier ou la déplier, double-cliquez pour voir ses opérations ; les % sont pris sur la ligne du dessus.")
                            .font(theme.font(10)).foregroundStyle(p.registerSecondaryText.color)
                        CategoryTreeTable(data: data, onOpen: { openedKey = OpenedKey(key: $0) })
                    }
                }
                ReportCard(title: single ? "Revenus et dépenses, 12 derniers mois" : "Revenus et dépenses par mois") {
                    MonthlyBars(data: data).frame(height: 220)
                }
                HStack(alignment: .top, spacing: 12) {
                    ReportCard(title: "Plus grosses dépenses") { LargestExpensesList(data: data) }
                    ReportCard(title: "Bénéficiaires principaux") { TopPayeesList(data: data) }
                }
                Text("Virements entre vos comptes (sauf remboursements de prêts) et opérations prévues exclus ; comptes inclus dans le total seulement.")
                    .font(theme.font(10)).foregroundStyle(p.registerSecondaryText.color)
            }
            .padding(20)
            .frame(maxWidth: 1100, alignment: .topLeading)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .themedSurface(.window)
        .navigationTitle("Rapports")
        .sheet(isPresented: $showPDF) { MonthlyReportSheet(storeURL: storeURL, grouping: grouping) }
        .sheet(isPresented: $showAnnualPDF) { AnnualReportSheet(storeURL: storeURL, grouping: grouping) }
        .sheet(item: $openedKey) { opened in
            let first = months.first ?? ReportMonth(containing: Date()), last = months.last ?? first
            CategoryOperationsSheet(title: opened.key, period: title(months),
                                    entries: Reports.operations(data.operations, treeKey: opened.key, from: first.start, to: last.end),
                                    onOpen: open)
        }
    }

    /// Ferme la liste et montre l'opération dans le registre de son compte.
    private func open(_ uid: UUID) {
        guard let t = try? TransactionStore.live(uid: uid, context: context), let account = t.account else { return }
        openedKey = nil
        onOpenTransaction(account, uid)
    }

    private func title(_ months: [ReportMonth]) -> String {
        guard let first = months.first, let last = months.last else { return "Rapports" }
        if first == last { return first.title }
        if first.year == last.year && first.month == 1 && last.month == 12 { return "Année \(first.year)" }
        return "\(first.title) – \(last.label)"
    }
}
