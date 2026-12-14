import AppKit
import PDFKit
import SwiftUI

/// Impression du registre (Fichier › Imprimer…, ⌘P) : les lignes affichées, dans l'ordre affiché (tri, recherche,
/// échéances), sur des pages A4 au thème « impression » (fond blanc), puis le dialogue d'impression de macOS.
@MainActor
enum RegisterPrint {
    static let rowsPerPage = 44
    static let rowHeight: CGFloat = 14.5

    struct Header {
        var account: String
        var bank: String?
        var search: String
        var summary: Ledger.Summary
        var printed: Date
    }

    /// Lignes réparties par page.
    static func chunks(_ rows: [RegisterRowData]) -> [[RegisterRowData]] {
        guard !rows.isEmpty else { return [[]] }
        return stride(from: 0, to: rows.count, by: rowsPerPage).map { Array(rows[$0..<min($0 + rowsPerPage, rows.count)]) }
    }

    static func pages(header: Header, rows: [RegisterRowData], theme: ResolvedTheme) -> [AnyView] {
        let parts = chunks(rows)
        return parts.enumerated().map { i, part in
            AnyView(RegisterPrintPage(header: header, rows: part, number: i + 1, count: parts.count, total: rows.count)
                .environment(\.theme, theme))
        }
    }

    /// PDF des pages (fichier temporaire), utilisé pour l'impression.
    static func pdf(header: Header, rows: [RegisterRowData], theme: ResolvedTheme) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Registre-\(UUID().uuidString).pdf")
        try MonthlyReport.write(pages(header: header, rows: rows, theme: MonthlyReport.printTheme(theme)),
                                title: header.account, to: url)
        return url
    }

    /// Ouvre le dialogue d'impression (feuille de la fenêtre active) ; « PDF » y permet aussi d'enregistrer.
    static func run(header: Header, rows: [RegisterRowData], theme: ResolvedTheme) throws {
        let url = try pdf(header: header, rows: rows, theme: theme)
        guard let doc = PDFDocument(url: url) else { throw CocoaError(.fileReadCorruptFile) }
        let info = NSPrintInfo.shared.copy() as! NSPrintInfo
        info.orientation = .portrait
        info.topMargin = 0; info.bottomMargin = 0; info.leftMargin = 0; info.rightMargin = 0
        info.isHorizontallyCentered = true
        info.isVerticallyCentered = true
        info.jobDisposition = .spool
        guard let op = doc.printOperation(for: info, scalingMode: .pageScaleToFit, autoRotate: false) else {
            throw CocoaError(.featureUnsupported)
        }
        op.jobTitle = header.account
        op.showsPrintPanel = true
        op.showsProgressPanel = true
        // Ouverte au tour suivant, hors de la mise à jour SwiftUI en cours (onChange de la commande du menu).
        DispatchQueue.main.async {
            if let window = NSApp.keyWindow ?? NSApp.mainWindow {
                op.runModal(for: window, delegate: nil, didRun: nil, contextInfo: nil)
            } else {
                op.run()
            }
        }
        // Le fichier temporaire est lu par l'opération : effacé plus tard.
        DispatchQueue.main.asyncAfter(deadline: .now() + 600) { try? FileManager.default.removeItem(at: url) }
    }
}

/// Une page A4 du registre imprimé.
struct RegisterPrintPage: View {
    var header: RegisterPrint.Header
    var rows: [RegisterRowData]
    var number: Int
    var count: Int
    var total: Int
    @Environment(\.theme) private var theme

    private enum W {
        static let date: CGFloat = 46, number: CGFloat = 34, category: CGFloat = 104
        static let amount: CGFloat = 56, status: CGFloat = 12, balance: CGFloat = 62
    }

    var body: some View {
        let p = theme.palette
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(header.account).font(theme.font(17, weight: .semibold, title: true))
                    Text(subtitle).font(theme.font(9)).foregroundStyle(p.registerSecondaryText.color)
                }
                Spacer()
                Text("Page \(number) / \(count)").font(theme.font(9)).foregroundStyle(p.registerSecondaryText.color)
            }
            .padding(.bottom, 5)
            .overlay(alignment: .bottom) { Rectangle().fill(theme.accent.color).frame(height: 1.5) }
            if number == 1 {
                HStack(spacing: 18) {
                    figure("Pointé", header.summary.cleared)
                    figure("Aujourd'hui", header.summary.today)
                    figure("Solde final", header.summary.final)
                    Spacer()
                    Text("\(total) opération\(total > 1 ? "s" : "")\(header.search.isEmpty ? "" : " · recherche « \(header.search) »")")
                        .font(theme.font(9)).foregroundStyle(p.registerSecondaryText.color)
                }
            }
            VStack(spacing: 0) {
                row(cells: ("Date", "N°", "Bénéficiaire · mémo", "Catégorie", "Débit", "Crédit", "✓", "Solde"), bold: true)
                    .overlay(alignment: .bottom) { Rectangle().fill(p.paperLine.color).frame(height: 0.8) }
                ForEach(Array(rows.enumerated()), id: \.element.id) { i, r in
                    line(r).background(i % 2 == 1 ? Color.black.opacity(0.035) : .clear)
                }
                if rows.isEmpty {
                    Text("Aucune opération.").font(theme.font(9)).foregroundStyle(p.registerSecondaryText.color).padding(.top, 8)
                }
            }
            Spacer(minLength: 0)
            Text("Imprimé le \(Day.format(header.printed)) · Mac Money · opérations prévues en italique")
                .font(theme.font(7.5)).foregroundStyle(p.registerSecondaryText.color)
        }
        .foregroundStyle(p.registerText.color)
        .padding(.horizontal, 32).padding(.vertical, 30)
        .frame(width: MonthlyReport.pageSize.width, height: MonthlyReport.pageSize.height, alignment: .topLeading)
        .background(p.windowBackground.color)
    }

    private var subtitle: String {
        ([header.bank].compactMap { $0 } + ["registre imprimé le \(Day.format(header.printed))"]).joined(separator: " · ")
    }

    private func figure(_ label: String, _ cents: Int) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label).font(theme.font(8)).foregroundStyle(theme.palette.registerSecondaryText.color)
            Text(Money.format(cents, currency: true)).font(theme.font(11, weight: .semibold)).monospacedDigit()
                .foregroundStyle((cents < 0 ? theme.palette.debit : theme.palette.registerText).color)
        }
    }

    private func line(_ r: RegisterRowData) -> some View {
        let payee = r.memo.isEmpty ? r.payee : (r.payee.isEmpty ? r.memo : "\(r.payee) · \(r.memo)")
        let status: String = switch r.status { case .reconciled: "R"; case .cleared: "✓"; default: "" }
        return row(cells: (Day.format(r.date), r.number, payee, r.category,
                           r.amountCents < 0 ? Money.format(-r.amountCents) : "",
                           r.amountCents > 0 ? Money.format(r.amountCents) : "",
                           status, Money.format(r.balanceCents)),
                   bold: false, planned: r.isPlanned, negativeBalance: r.balanceCents < 0)
    }

    private func row(cells c: (String, String, String, String, String, String, String, String), bold: Bool,
                     planned: Bool = false, negativeBalance: Bool = false) -> some View {
        let p = theme.palette
        func t(_ s: String, _ w: CGFloat?, _ align: Alignment = .leading, color: Color? = nil, strong: Bool = false) -> some View {
            Text(s).font(theme.font(8.5, weight: bold || strong ? .semibold : .regular)).italic(planned)
                .monospacedDigit().lineLimit(1).truncationMode(.tail)
                .foregroundStyle(color ?? p.registerText.color)
                .frame(width: w, alignment: align)
                .frame(maxWidth: w == nil ? .infinity : nil, alignment: align)
        }
        return HStack(spacing: 6) {
            t(c.0, W.date)
            t(c.1, W.number)
            t(c.2, nil)
            t(c.3, W.category, color: bold ? nil : p.registerSecondaryText.color)
            t(c.4, W.amount, .trailing, color: bold ? nil : p.debit.color, strong: true)
            t(c.5, W.amount, .trailing, color: bold ? nil : p.credit.color, strong: true)
            t(c.6, W.status, .center)
            t(c.7, W.balance, .trailing, color: negativeBalance ? p.debit.color : nil)
        }
        .frame(height: RegisterPrint.rowHeight)
        .padding(.horizontal, 3)
    }
}
