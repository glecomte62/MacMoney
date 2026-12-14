import AppKit
import CoreGraphics
import SwiftData
import SwiftUI

/// Rapport mensuel PDF : pages A4 au style du thème (toujours en clair) — synthèse, détail par catégorie, soldes,
/// plus grosses dépenses, puis détail des opérations.
@MainActor
enum MonthlyReport {
    static let pageSize = CGSize(width: 595, height: 842)

    /// Dossier « Rapports » à côté des données (sinon Documents).
    static func folder(storeURL: URL?) -> URL {
        if let storeURL, storeURL.path != "/dev/null" { return storeURL.deletingLastPathComponent().appendingPathComponent("Rapports", isDirectory: true) }
        return FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("Mac Money Rapports", isDirectory: true)
    }

    static func fileName(_ month: ReportMonth) -> String { String(format: "Rapport %04d-%02d.pdf", month.year, month.month) }

    /// Lignes du « Détail par catégorie » par page A4 (la première porte aussi la ligne du total).
    static let treeRowsPerPage = 33
    /// Lignes du « Détail des opérations » par page A4.
    static let operationRowsPerPage = 42

    static func pages(_ data: ReportData, month: ReportMonth, theme: ResolvedTheme, generated: Date = Date()) -> [AnyView] {
        let treeRows = CategoryTreeTable.fullRowCount(data)
        let treePages: [AnyView] = stride(from: 0, to: max(treeRows, 1), by: treeRowsPerPage).map { start in
            let range = start..<(start + treeRowsPerPage)
            return AnyView(ReportCard(title: start == 0 ? "Détail par catégorie" : "Détail par catégorie (suite)") {
                if data.tree.isEmpty { Text("Aucune opération ce mois-ci.") } else { CategoryTreeTable(data: data, expandAll: true, rowRange: range) }
            })
        }
        let first: [AnyView] = [
            AnyView(VStack(alignment: .leading, spacing: 12) {
                ReportSummary(data: data)
                ReportCard(title: "Dépenses par catégorie") {
                    if data.categories.isEmpty { Text("Aucune dépense ce mois-ci.") } else { CategoryDonut(data: data, interactive: false) }
                }
                ReportCard(title: "Revenus et dépenses, 12 derniers mois") { MonthlyBars(data: data, interactive: false).frame(height: 210) }
            }),
        ]
        let rest: [AnyView] = [
            AnyView(VStack(alignment: .leading, spacing: 12) {
                ReportCard(title: "Soldes des comptes, début et fin de \(month.label)") { AccountBalancesTable(data: data) }
            }),
            AnyView(VStack(alignment: .leading, spacing: 12) {
                ReportCard(title: "Les 10 plus grosses dépenses") { LargestExpensesList(data: data) }
                ReportCard(title: "Bénéficiaires principaux") { TopPayeesList(data: data) }
            }),
        ]
        let count = data.operations.count
        let operationPages: [AnyView] = stride(from: 0, to: max(count, 1), by: operationRowsPerPage).map { start in
            let range = start..<(start + operationRowsPerPage)
            return AnyView(ReportCard(title: start == 0 ? "Détail des opérations" : "Détail des opérations (suite)") {
                if count == 0 { Text("Aucune opération ce mois-ci.") } else {
                    OperationsTable(data: data, rowRange: range, showTotal: range.upperBound >= count)
                }
            })
        }
        let views = first + treePages + rest + operationPages
        return views.enumerated().map { i, content in
            AnyView(ReportPage(month: month, number: i + 1, count: views.count, generated: generated) { content }
                .environment(\.theme, theme))
        }
    }

    static func write(_ pages: [AnyView], title: String, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        var box = CGRect(origin: .zero, size: pageSize)
        let info = [kCGPDFContextTitle: title, kCGPDFContextCreator: "Mac Money"] as CFDictionary
        guard let ctx = CGContext(url as CFURL, mediaBox: &box, info) else { throw CocoaError(.fileWriteUnknown) }
        for page in pages {
            let renderer = ImageRenderer(content: page.frame(width: pageSize.width, height: pageSize.height))
            renderer.proposedSize = ProposedViewSize(pageSize)
            renderer.render { _, draw in
                ctx.beginPDFPage(nil)
                draw(ctx)
                ctx.endPDFPage()
            }
        }
        ctx.closePDF()
    }

    /// Crée le PDF du mois et renvoie son adresse.
    /// Thème d'impression économe : fond et encadrés blancs, sans ombre ni lignes alternées.
    static func printTheme(_ theme: ResolvedTheme) -> ResolvedTheme {
        var t = theme
        t.palette.windowBackground = 0xFFFFFF
        t.palette.paper = 0xFFFFFF
        t.palette.paperAlt = 0xFFFFFF
        t.style.relief = false
        t.alternatingRows = false
        return t
    }

    /// `archived` : groupes d'archives, dont les comptes ne figurent pas dans les soldes.
    static func make(month: ReportMonth, accounts: [Account], categories: [Category], grouping: ReportGrouping = .sub,
                     theme: ResolvedTheme, storeURL: URL?, today: Date = Date(),
                     archived: (String) -> Bool = { _ in false }) throws -> URL {
        let data = ReportData.make(accounts: accounts, categories: categories, grouping: grouping, months: [month], dark: false,
                                   today: today, archived: archived)
        let url = folder(storeURL: storeURL).appendingPathComponent(fileName(month))
        try write(pages(data, month: month, theme: printTheme(theme), generated: today), title: "Rapport de \(month.label)", to: url)
        return url
    }
}

/// Une page A4 : en-tête, contenu, pied de page.
struct ReportPage<Content: View>: View {
    var month: ReportMonth
    var number: Int
    var count: Int
    var generated: Date
    @ViewBuilder var content: Content
    @Environment(\.theme) private var theme

    var body: some View {
        let p = theme.palette
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Rapport de \(month.label)").font(theme.font(20, weight: .semibold, title: true))
                    Text("Mac Money").font(theme.font(10)).foregroundStyle(p.registerSecondaryText.color)
                }
                Spacer()
                Text("Page \(number) / \(count)").font(theme.font(10)).foregroundStyle(p.registerSecondaryText.color)
            }
            .foregroundStyle(p.registerText.color)
            .padding(.bottom, 6)
            .overlay(alignment: .bottom) { Rectangle().fill(theme.accent.color).frame(height: 2) }
            content
            Spacer(minLength: 0)
            Text("Créé le \(Day.format(generated)) · virements entre vos comptes (sauf prêts) et opérations prévues exclus · comptes inclus dans le total")
                .font(theme.font(8)).foregroundStyle(p.registerSecondaryText.color)
        }
        .padding(.horizontal, 36).padding(.vertical, 32)
        .frame(width: MonthlyReport.pageSize.width, height: MonthlyReport.pageSize.height, alignment: .topLeading)
        .background(p.windowBackground.color)
    }
}

/// Choix du mois puis création du PDF, ouvert dans Aperçu.
struct MonthlyReportSheet: View {
    var storeURL: URL?
    var grouping: ReportGrouping = .sub
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme
    @Environment(AppPreferences.self) private var prefs
    @Query(sort: [SortDescriptor(\Account.order), SortDescriptor(\Account.name)]) private var accounts: [Account]
    @Query(sort: \Category.name) private var categories: [Category]
    @State private var monthID = ReportMonth(containing: Date()).previous.id
    @State private var error: String?

    private var choices: [ReportMonth] { ReportMonth(containing: Date()).lastMonths(24).reversed() }

    var body: some View {
        let p = theme.palette
        VStack(alignment: .leading, spacing: 14) {
            ThemedTitle(text: "Rapport PDF du mois")
            Picker("Mois", selection: $monthID) {
                ForEach(choices) { Text($0.title).tag($0.id) }
            }
            .frame(width: 280)
            Text("Le PDF est enregistré dans le dossier « \(MonthlyReport.folder(storeURL: storeURL).lastPathComponent) » à côté de vos données, puis ouvert.")
                .font(theme.font(11)).foregroundStyle(p.registerSecondaryText.color).fixedSize(horizontal: false, vertical: true)
            if let error { Text(error).font(theme.font(11)).foregroundStyle(p.debit.color) }
            HStack {
                Button("Ouvrir le dossier") { NSWorkspace.shared.open(MonthlyReport.folder(storeURL: storeURL)) }
                    .buttonStyle(ThemedButtonStyle(prominent: false))
                    .disabled(!FileManager.default.fileExists(atPath: MonthlyReport.folder(storeURL: storeURL).path))
                Spacer()
                Button("Annuler") { dismiss() }.buttonStyle(ThemedButtonStyle(prominent: false)).keyboardShortcut(.cancelAction)
                Button("Créer le PDF") { create() }.buttonStyle(ThemedButtonStyle(prominent: true)).keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 460)
        .themedSurface(.inspector)
    }

    private func create() {
        let month = choices.first { $0.id == monthID } ?? ReportMonth(containing: Date()).previous
        let light = ResolvedTheme.make(theme.id, dark: false, accent: prefs.accentHex(for: theme.id),
                                       density: theme.density, alternatingRows: theme.alternatingRows)
        do {
            let url = try MonthlyReport.make(month: month, accounts: accounts, categories: categories, grouping: grouping,
                                             theme: light, storeURL: storeURL, archived: prefs.isHiddenOnHome)
            NSWorkspace.shared.open(url)
            dismiss()
        } catch {
            self.error = "Le PDF n'a pas pu être créé : \(error.localizedDescription)"
        }
    }
}
