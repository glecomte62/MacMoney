import AppKit
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct AmortizationView: View {
    var account: Account
    var today: Date = Date()
    @Environment(\.theme) private var theme
    @State private var editingTerms = false
    @State private var error: String?

    private static let widths: [CGFloat] = [44, 90, 100, 100, 90, 90, 100, 130]
    private static let titles = ["N°", "Date", "Mensualité", "Capital", "Intérêts", "Assurance", "Total", "Restant dû"]

    var body: some View {
        let p = theme.palette
        Group {
            if let terms = account.loanTerms {
                let params = terms.parameters
                let result = Amortization.schedule(params)
                content(params: params, result: result)
            } else {
                VStack(spacing: 12) {
                    Text("Aucune condition de prêt pour ce compte.").font(theme.font(15, weight: .semibold))
                    Text("Saisissez le capital, le taux, la durée et la mensualité de l'offre pour obtenir le tableau d'amortissement.")
                        .multilineTextAlignment(.center).foregroundStyle(p.registerSecondaryText.color)
                    Button("Saisir les conditions du prêt…") { editingTerms = true }.buttonStyle(ThemedButtonStyle(prominent: true))
                }
                .padding(40)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .foregroundStyle(p.registerText.color)
        .background(PaperBackground())
        .sheet(isPresented: $editingTerms) { LoanTermsSheet(account: account) }
        .alert("Erreur", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK") {}
        } message: { Text(error ?? "") }
    }

    @ViewBuilder private func content(params: LoanParameters, result: Amortization.Result) -> some View {
        let p = theme.palette
        let rows = result.installments
        let s = Amortization.summary(rows)
        let current = Amortization.currentNumber(rows, at: today)
        let limit = Day.normalize(today)
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 24) {
                    summaryCell("Mensualité", Money.format(s.firstTotalPaymentCents, currency: true))
                    summaryCell("Capital restant dû", Money.format(Amortization.remaining(rows, principalCents: params.principalCents, at: today), currency: true))
                    summaryCell("Échéances restantes", "\(Amortization.remainingCount(rows, at: today)) / \(rows.count)")
                    summaryCell("Fin", s.endDate.map(LoanExport.date) ?? "—")
                    summaryCell("Coût total", Money.format(s.totalCostCents, currency: true))
                }
                Text("Taux \(Rate.format(params.annualRateMillis)) · intérêts \(Money.format(s.totalInterestCents, currency: true)) · assurance \(Money.format(s.totalInsuranceCents, currency: true))")
                    .foregroundStyle(p.registerSecondaryText.color)
                ForEach(Array(result.problems.enumerated()), id: \.offset) { _, problem in
                    Text(problem.message).foregroundStyle((problem.isBlocking ? p.debit : p.registerText).color)
                }
                HStack {
                    Button("Conditions du prêt…") { editingTerms = true }.buttonStyle(ThemedButtonStyle())
                    Button("Exporter en CSV…") { export(rows) }.buttonStyle(ThemedButtonStyle()).disabled(rows.isEmpty)
                    Button("Imprimer…") { AmortizationPrintView.print(title: account.name, rows: rows) }
                        .buttonStyle(ThemedButtonStyle()).disabled(rows.isEmpty)
                }
            }
            .padding(12)

            header
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(rows) { r in
                            row(r)
                                .opacity(r.date <= limit && r.number != current ? 0.55 : 1)
                                .background((r.number == current ? theme.accent.color.opacity(0.25)
                                             : (theme.alternatingRows && r.number % 2 == 0 ? p.paperAlt.color : Color.clear)))
                                .id(r.number)
                        }
                    }
                }
                .onAppear { if let current { proxy.scrollTo(current, anchor: .center) } }
            }
        }
    }

    private func summaryCell(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(theme.font(11)).foregroundStyle(theme.palette.registerSecondaryText.color)
            Text(value).font(theme.font(15, weight: .semibold)).monospacedDigit()
        }
    }

    private var header: some View {
        HStack(spacing: 0) {
            ForEach(Self.titles.indices, id: \.self) { i in
                Text(Self.titles[i]).font(theme.font(12, weight: .semibold))
                    .frame(width: Self.widths[i], alignment: i < 2 ? .leading : .trailing)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12).padding(.vertical, 4)
        .background(theme.palette.paperAlt.color)
    }

    private func row(_ r: Installment) -> some View {
        let values = [String(r.number), LoanExport.date(r.date), Money.format(r.paymentCents), Money.format(r.principalCents),
                      Money.format(r.interestCents), Money.format(r.insuranceCents), Money.format(r.totalCents), Money.format(r.remainingCents)]
        return HStack(spacing: 0) {
            ForEach(values.indices, id: \.self) { i in
                Text(values[i]).monospacedDigit().frame(width: Self.widths[i], alignment: i < 2 ? .leading : .trailing)
            }
            Spacer(minLength: 0)
        }
        .font(theme.bodyFont)
        .padding(.horizontal, 12).padding(.vertical, 2 + theme.rowPadding)
    }

    private func export(_ rows: [Installment]) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.nameFieldStringValue = "Amortissement \(account.name).csv"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try LoanExport.csv(rows).write(to: url, atomically: true, encoding: .utf8) }
        catch { self.error = "Export impossible : \(error.localizedDescription)" }
    }
}

/// Version imprimable : noir sur blanc, sans thème.
struct AmortizationPrintView: View {
    var title: String
    var rows: [Installment]

    var body: some View {
        let widths: [CGFloat] = [30, 66, 66, 66, 60, 60, 66, 76]
        let titles = ["N°", "Date", "Mensualité", "Capital", "Intérêts", "Assur.", "Total", "Restant dû"]
        VStack(alignment: .leading, spacing: 2) {
            Text("Tableau d'amortissement — \(title)").font(.system(size: 14, weight: .semibold)).padding(.bottom, 6)
            HStack(spacing: 0) {
                ForEach(titles.indices, id: \.self) { i in
                    Text(titles[i]).font(.system(size: 9, weight: .semibold)).frame(width: widths[i], alignment: i < 2 ? .leading : .trailing)
                }
            }
            ForEach(rows) { r in
                let values = [String(r.number), LoanExport.date(r.date), Money.format(r.paymentCents), Money.format(r.principalCents),
                              Money.format(r.interestCents), Money.format(r.insuranceCents), Money.format(r.totalCents), Money.format(r.remainingCents)]
                HStack(spacing: 0) {
                    ForEach(values.indices, id: \.self) { i in
                        Text(values[i]).font(.system(size: 9)).monospacedDigit().frame(width: widths[i], alignment: i < 2 ? .leading : .trailing)
                    }
                }
            }
        }
        .padding(20)
        .frame(width: 540, alignment: .leading)
        .foregroundStyle(.black)
        .background(.white)
    }

    @MainActor static func print(title: String, rows: [Installment]) {
        let host = NSHostingView(rootView: AmortizationPrintView(title: title, rows: rows))
        host.frame = NSRect(x: 0, y: 0, width: 540, height: 10)
        host.frame.size.height = host.fittingSize.height
        let info = (NSPrintInfo.shared.copy() as? NSPrintInfo) ?? NSPrintInfo()
        info.horizontalPagination = .fit
        info.verticalPagination = .automatic
        info.isVerticallyCentered = false
        NSPrintOperation(view: host, printInfo: info).run()
    }
}
