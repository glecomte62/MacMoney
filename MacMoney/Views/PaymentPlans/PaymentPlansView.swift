import SwiftData
import SwiftUI

/// Écran « Plans de paiement » : liste des plans à gauche, mensualités du plan choisi à droite.
struct PaymentPlansView: View {
    @Binding var creating: Bool
    var onOpenTransaction: (Account, UUID) -> Void
    @Environment(\.modelContext) private var context
    @Environment(\.theme) private var theme
    @Query(sort: \PaymentPlan.createdAt) private var plans: [PaymentPlan]
    @State private var selectedUID: UUID?
    @State private var editingPlan: PaymentPlan?
    @State private var editingInstallment: PaymentPlanInstallment?
    @State private var closing: PaymentPlan?
    @State private var deleting: PaymentPlan?
    @State private var error: String?

    private var sorted: [PaymentPlan] {
        plans.sorted { a, b in
            if (a.state == .open) != (b.state == .open) { return a.state == .open }
            return a.createdAt > b.createdAt
        }
    }
    private var selected: PaymentPlan? { sorted.first { $0.uid == selectedUID } ?? sorted.first }

    var body: some View {
        VStack(spacing: 0) {
            header
            if plans.isEmpty {
                VStack(spacing: 16) {
                    EmptyStateView(title: "Aucun plan de paiement",
                                   message: "Étalez une taxe ou une facture : chaque mensualité devient une opération prévue du compte choisi.",
                                   value: 20)
                    Button("Nouveau plan…") { creating = true }.buttonStyle(ThemedButtonStyle(prominent: true))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                HStack(alignment: .top, spacing: 12) {
                    list.frame(width: 250)
                    if let plan = selected { detail(plan) }
                }
                .padding(20)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .themedSurface(.window)
        .navigationTitle("Plans de paiement")
        .onAppear { for p in plans { PaymentPlanStore.refreshState(p, context: context) } }
        .sheet(isPresented: $creating) { PaymentPlanEditorSheet(plan: nil) }
        .sheet(item: $editingPlan) { PaymentPlanEditorSheet(plan: $0) }
        .sheet(item: $editingInstallment) { InstallmentEditSheet(installment: $0) }
        .sheet(item: $closing) { PaymentPlanCloseSheet(plan: $0) }
        .confirmationDialog("Supprimer le plan « \(deleting?.name ?? "") » ? Les mensualités encore prévues sont retirées du registre ; celles déjà payées restent.",
                            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible) {
            Button("Supprimer le plan", role: .destructive) {
                guard let p = deleting else { return }
                deleting = nil
                do { try PaymentPlanStore.delete(p, context: context) } catch { self.error = error.localizedDescription }
            }
            Button("Annuler", role: .cancel) { deleting = nil }
        }
        .alert("Erreur", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK") {}
        } message: { Text(error ?? "") }
    }

    private var header: some View {
        HStack(spacing: 10) {
            ThemedTitle(text: "Plans de paiement")
            Spacer()
            if let plan = selected {
                Button("Modifier le plan…") { editingPlan = plan }.buttonStyle(ThemedButtonStyle())
                Button("Clôturer…") { closing = plan }.buttonStyle(ThemedButtonStyle()).disabled(plan.state != .open)
                Button("Supprimer…") { deleting = plan }.buttonStyle(ThemedButtonStyle())
            }
            Button("Nouveau plan…") { creating = true }.buttonStyle(ThemedButtonStyle(prominent: true))
        }
        .padding(.horizontal, 20).padding(.vertical, 12)
    }

    private var list: some View {
        let p = theme.palette
        return VStack(alignment: .leading, spacing: 4) {
            ForEach(sorted) { plan in
                let isSelected = plan.uid == selected?.uid
                Button { selectedUID = plan.uid } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(plan.name.isEmpty ? plan.payee : plan.name).fontWeight(.semibold).lineLimit(1)
                        Text(stateLabel(plan)).font(theme.font(11)).foregroundStyle(p.registerSecondaryText.color)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
                    .background(RoundedRectangle(cornerRadius: 6).fill(isSelected ? theme.accent.color.opacity(0.18) : p.paper.color))
                    .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(p.fieldBorder.color))
                    .opacity(plan.state == .open ? 1 : 0.6)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .foregroundStyle(p.registerText.color)
    }

    private func stateLabel(_ plan: PaymentPlan) -> String {
        switch plan.state {
        case .open: "reste \(Money.format(PaymentPlanStore.remainingCents(plan, context: context), currency: true))"
        case .paid: "soldé"
        case .closed: "clôturé"
        }
    }

    private func detail(_ plan: PaymentPlan) -> some View {
        let p = theme.palette
        let paid = PaymentPlanStore.paidCents(plan, context: context)
        let remaining = PaymentPlanStore.remainingCents(plan, context: context)
        let next = PaymentPlanStore.open(plan, context: context).first
        let account = PaymentPlanStore.account(key: plan.accountKey, context: context)
        return ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    tile("Payé", Money.format(paid, currency: true), p.credit)
                    tile("Reste dû", Money.format(remaining, currency: true), remaining > 0 ? p.debit : p.credit)
                    tile("Prochaine mensualité", next.map { "\(Money.format($0.amountCents, currency: true)) le \(Day.format($0.date))" } ?? "—",
                         p.registerText)
                }
                ProgressView(value: Double(min(paid, plan.totalCents)), total: Double(max(plan.totalCents, 1))).tint(theme.accent.color)
                if account == nil {
                    Text("Le compte de ce plan n'existe plus : choisissez-en un avec « Modifier le plan… ».")
                        .foregroundStyle(p.debit.color)
                }
                ReportCard(title: "\(plan.payee) · \(account?.name ?? "compte à choisir") · \(Money.format(plan.totalCents, currency: true))") {
                    installmentsTable(plan, account: account)
                }
                Text("Double-cliquez une mensualité pour changer sa date ou son montant. Chaque mensualité est une opération prévue du registre : validez-la quand vous avez payé, ou laissez la synchronisation la proposer au rapprochement.")
                    .font(theme.font(10)).foregroundStyle(p.registerSecondaryText.color)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func installmentsTable(_ plan: PaymentPlan, account: Account?) -> some View {
        let p = theme.palette
        let rows = plan.ordered
        var balance = plan.totalCents
        let balances: [Int] = rows.map { r in
            if !r.isCancelled { balance -= r.amountCents }
            return max(0, balance)
        }
        return VStack(spacing: 0) {
            HStack {
                Text("N°").frame(width: 34, alignment: .leading)
                Text("Date").frame(width: 90, alignment: .leading)
                Text("Montant").frame(width: 100, alignment: .trailing)
                Text("Statut").frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 16)
                Text("Solde restant").frame(width: 110, alignment: .trailing)
            }
            .font(theme.font(11, weight: .semibold)).foregroundStyle(p.registerSecondaryText.color)
            .padding(.bottom, 4)
            ForEach(Array(rows.enumerated()), id: \.offset) { index, r in
                let status = PaymentPlanStore.status(r, context: context)
                HStack {
                    Text(r.isClosure ? "Clôt." : "\(r.number)").frame(width: 34, alignment: .leading)
                    Text(Day.format(r.date)).monospacedDigit().frame(width: 90, alignment: .leading)
                    Text(Money.format(r.amountCents, currency: true)).monospacedDigit().frame(width: 100, alignment: .trailing)
                        .strikethrough(r.isCancelled)
                    Text(label(status)).foregroundStyle(color(status).color)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 16)
                    Text(r.isCancelled ? "" : Money.format(balances[index], currency: true)).monospacedDigit()
                        .frame(width: 110, alignment: .trailing)
                }
                .padding(.vertical, 5)
                .background(index % 2 == 1 ? p.fieldBorder.color.opacity(0.12) : Color.clear)
                .contentShape(Rectangle())
                .onTapGesture(count: 2) { if editable(status) { editingInstallment = r } }
                .contextMenu {
                    if editable(status) { Button("Modifier la mensualité…") { editingInstallment = r } }
                    if let uid = r.transactionUID, status != .missing, let owner = PaymentPlanStore.transaction(of: r, context: context)?.account {
                        Button("Ouvrir dans le registre") { onOpenTransaction(owner, uid) }
                    }
                    if status == .missing {
                        Button("Recréer l'opération") {
                            do { try PaymentPlanStore.recreate(r, context: context) } catch { self.error = error.localizedDescription }
                        }
                    }
                }
            }
        }
        .font(theme.font(12)).foregroundStyle(p.registerText.color)
    }

    private func editable(_ s: PaymentPlanMath.Status) -> Bool { [.planned, .late, .missing].contains(s) }

    private func label(_ s: PaymentPlanMath.Status) -> String {
        switch s {
        case .planned: "Prévue"
        case .late: "En retard"
        case .paid: "Payée"
        case .missing: "Opération supprimée — clic droit pour la recréer"
        case .cancelled: "Annulée"
        }
    }

    private func color(_ s: PaymentPlanMath.Status) -> UInt32 {
        let p = theme.palette
        return switch s {
        case .paid: p.credit
        case .late, .missing: p.debit
        case .planned, .cancelled: p.registerSecondaryText
        }
    }

    private func tile(_ title: String, _ value: String, _ color: UInt32) -> some View {
        let p = theme.palette
        return VStack(alignment: .leading, spacing: 4) {
            Text(title).font(theme.font(11)).foregroundStyle(p.registerSecondaryText.color)
            Text(value).font(theme.font(18, weight: .bold)).monospacedDigit().foregroundStyle(color.color).lineLimit(1).minimumScaleFactor(0.7)
        }
        .padding(12)
        .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8).fill(p.paper.color))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(p.fieldBorder.color))
    }
}
