import SwiftData
import SwiftUI

struct LoanTermsSheet: View {
    var account: Account
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme
    @State private var form = LoanTermsForm()
    @State private var error: String?
    @State private var confirmRemove = false

    var body: some View {
        let p = theme.palette
        let parsed = form.parameters()
        let result: Amortization.Result? = (try? parsed.get()).map(Amortization.schedule)
        VStack(alignment: .leading, spacing: 10) {
            ThemedTitle(text: "Conditions du prêt — \(account.name)")
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 8) {
                GridRow { Text("Capital emprunté"); ThemedField(placeholder: "200 000,00", text: $form.principal, alignment: .trailing).frame(width: 160) }
                GridRow { Text("Taux nominal annuel (%)"); ThemedField(placeholder: "3,45", text: $form.rate, alignment: .trailing).frame(width: 160) }
                GridRow { Text("Durée (mois)"); ThemedField(placeholder: "240", text: $form.months, alignment: .trailing).frame(width: 160) }
                GridRow {
                    Text("Première échéance")
                    DatePicker("", selection: $form.firstDueDate, displayedComponents: .date).labelsHidden().frame(width: 160)
                }
                GridRow { Text("Mensualité de l'offre (hors assurance)"); ThemedField(placeholder: "1 154,79", text: $form.offerPayment, alignment: .trailing).frame(width: 160) }
                GridRow {
                    Text("Assurance")
                    Picker("", selection: $form.insuranceMode) { ForEach(InsuranceMode.allCases) { Text($0.label).tag($0) } }
                        .labelsHidden().frame(width: 260)
                }
                if form.insuranceMode != .none {
                    GridRow {
                        Text(form.insuranceMode == .fixed ? "Montant par mois" : "Taux annuel (%)")
                        ThemedField(placeholder: form.insuranceMode == .fixed ? "25,00" : "0,36", text: $form.insurance, alignment: .trailing).frame(width: 160)
                    }
                }
            }
            .foregroundStyle(p.registerText.color)

            preview(parsed: parsed, result: result)

            if let error { Text(error).foregroundStyle(p.debit.color) }
            HStack {
                if account.loanTerms != nil {
                    Button("Supprimer les conditions…", role: .destructive) { confirmRemove = true }.buttonStyle(ThemedButtonStyle())
                }
                Spacer()
                Button("Annuler") { dismiss() }.keyboardShortcut(.cancelAction).buttonStyle(ThemedButtonStyle())
                Button("Enregistrer", action: save).keyboardShortcut(.defaultAction)
                    .buttonStyle(ThemedButtonStyle(prominent: true))
                    .disabled(result?.isUsable != true)
            }
        }
        .padding(16)
        .frame(width: 520)
        .themedSurface(.window)
        .onAppear { if let t = account.loanTerms { form = LoanTermsForm(t.parameters) } }
        .confirmationDialog("Supprimer les conditions de ce prêt ?", isPresented: $confirmRemove) {
            Button("Supprimer", role: .destructive, action: remove)
        } message: {
            Text("Le compte reprendra le solde de ses opérations. Les opérations ne sont pas touchées.")
        }
    }

    @ViewBuilder private func preview(parsed: Result<LoanParameters, LoanTermsForm.Failure>, result: Amortization.Result?) -> some View {
        let p = theme.palette
        VStack(alignment: .leading, spacing: 4) {
            switch parsed {
            case .failure(let f):
                Text(f.message).foregroundStyle(p.registerSecondaryText.color)
            case .success(let params):
                let theoretical = Amortization.theoreticalPaymentCents(principalCents: params.principalCents,
                                                                       annualRateMillis: params.annualRateMillis, months: params.months)
                Text("Mensualité théorique : \(Money.format(theoretical, currency: true))")
                if let result {
                    ForEach(Array(result.problems.enumerated()), id: \.offset) { _, problem in
                        Text(problem.message).foregroundStyle((problem.isBlocking ? p.debit : p.registerText).color)
                    }
                    if result.isUsable {
                        let s = Amortization.summary(result.installments)
                        Text("Mensualité avec assurance : \(Money.format(s.firstTotalPaymentCents, currency: true))")
                        Text("Coût total : \(Money.format(s.totalCostCents, currency: true)) (intérêts \(Money.format(s.totalInterestCents, currency: true)), assurance \(Money.format(s.totalInsuranceCents, currency: true)))")
                        if let end = s.endDate { Text("Dernière échéance : \(LoanExport.date(end))") }
                    }
                }
            }
        }
        .font(theme.bodyFont)
        .foregroundStyle(p.registerText.color)
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(p.paperAlt.color)
    }

    private func save() {
        guard case .success(let params) = form.parameters(), Amortization.schedule(params).isUsable else { return }
        if let terms = account.loanTerms {
            terms.parameters = params
        } else {
            context.insert(LoanTerms(account: account, parameters: params))
        }
        do { try context.save(); dismiss() } catch { context.rollback(); self.error = "Enregistrement impossible : \(error.localizedDescription)" }
    }

    private func remove() {
        guard let terms = account.loanTerms else { return }
        context.delete(terms)
        do { try context.save(); dismiss() } catch { context.rollback(); self.error = "Suppression impossible : \(error.localizedDescription)" }
    }
}
