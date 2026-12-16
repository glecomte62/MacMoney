import SwiftData
import SwiftUI

/// Écran Budget : enveloppes du mois (dépensé / plafond, rythme), reste net, mise de côté des mois terminés.
struct BudgetView: View {
    var initialMonth: ReportMonth? = nil
    /// Double-clic sur une opération d'une enveloppe : registre de son compte.
    var onOpenTransaction: (Account, UUID) -> Void = { _, _ in }
    @Environment(\.modelContext) private var context
    @Environment(\.theme) private var theme
    @Environment(DataCache.self) private var cache
    // Observées : l'écran se redessine quand les enveloppes, les réglages ou les mois changent.
    @Query(sort: \BudgetEnvelope.order) private var envelopeModels: [BudgetEnvelope]
    @Query private var setups: [BudgetSetup]
    @Query private var monthRecords: [BudgetMonth]
    @State private var month = ReportMonth(containing: Date())
    @State private var editing = false
    @State private var proposing = false
    @State private var savingAside = false
    @State private var opened: Budget.Line?
    @State private var error: String?

    var body: some View {
        let p = theme.palette
        let entries = cache.value("budget.entries") { BudgetSource.entries(context: context) }
        let data = BudgetSource.cachedMonth(month, cache: cache, context: context)
        VStack(spacing: 0) {
            header
            if data.lines.isEmpty {
                VStack(spacing: 16) {
                    EmptyStateView(title: "Aucune enveloppe",
                                   message: "Fixez un plafond par mois pour vos dépenses du quotidien (courses, sorties, voiture…).",
                                   value: 50)
                    Button("Proposer mes enveloppes") { proposing = true }
                        .buttonStyle(ThemedButtonStyle(prominent: true))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        tiles(data)
                        banner(data)
                        ReportCard(title: "Enveloppes de \(month.label)") {
                            VStack(spacing: 10) {
                                ForEach(data.lines) { line in
                                    row(line).contentShape(Rectangle()).onTapGesture(count: 2) { opened = line }
                                }
                            }
                        }
                        Text("Double-cliquez une enveloppe pour voir ses opérations du mois. Comptes inclus dans le total ; virements entre vos comptes et opérations prévues exclus ; un remboursement réduit le dépensé.")
                            .font(theme.font(10)).foregroundStyle(p.registerSecondaryText.color)
                    }
                    .padding(20)
                    .frame(maxWidth: 1000, alignment: .topLeading)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                }
            }
        }
        .themedSurface(.window)
        .navigationTitle("Budget")
        .onAppear {
            if let initialMonth { month = initialMonth }
            try? BudgetStore.purgeOrphans(context: context)
        }
        .sheet(isPresented: $editing) { EnvelopesEditorSheet() }
        .sheet(isPresented: $proposing) { EnvelopesEditorSheet(proposeOnOpen: true) }
        .sheet(isPresented: $savingAside) { SaveAsideSheet(month: month, amountCents: Budget.toSave(data)) }
        .sheet(item: $opened) { line in
            CategoryOperationsSheet(title: line.path.joined(separator: " › "), period: month.title,
                                    entries: operations(line, entries: entries, envelopes: data.lines), onOpen: open)
        }
        .alert("Erreur", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK") {}
        } message: { Text(error ?? "") }
    }

    private var header: some View {
        HStack(spacing: 10) {
            ThemedTitle(text: "Budget — \(month.title)")
            Spacer()
            Button { month = month.previous } label: { Image(systemName: "chevron.left") }.buttonStyle(ThemedButtonStyle())
            Button("Ce mois-ci") { month = ReportMonth(containing: Date()) }.buttonStyle(ThemedButtonStyle())
            Button { month = month.adding(1) } label: { Image(systemName: "chevron.right") }.buttonStyle(ThemedButtonStyle())
            Button("Modifier les enveloppes…") { editing = true }.buttonStyle(ThemedButtonStyle(prominent: true))
        }
        .padding(.horizontal, 20).padding(.vertical, 12)
    }

    private func tiles(_ data: Budget.Month) -> some View {
        let p = theme.palette
        let perDay = Budget.perDayCents(remainingCents: data.remainingCents, month: month, today: Date())
        return HStack(spacing: 12) {
            tile("Plafond total", Money.format(data.capCents, currency: true), p.registerText)
            tile("Dépensé", Money.format(data.spentCents, currency: true), p.registerText)
            tile(data.remainingCents >= 0 ? "Reste" : "Dépassé",
                 Money.format(abs(data.remainingCents), currency: true),
                 data.remainingCents >= 0 ? p.credit : p.debit,
                 detail: perDay.map { "≈ \(Money.format($0, currency: true)) / jour jusqu'à la fin du mois" })
        }
    }

    private func tile(_ title: String, _ value: String, _ color: UInt32, detail: String? = nil) -> some View {
        let p = theme.palette
        return VStack(alignment: .leading, spacing: 4) {
            Text(title).font(theme.font(11)).foregroundStyle(p.registerSecondaryText.color)
            Text(value).font(theme.font(22, weight: .bold)).monospacedDigit().foregroundStyle(color.color)
            if let detail { Text(detail).font(theme.font(10.5)).foregroundStyle(p.registerSecondaryText.color) }
        }
        .padding(12)
        .frame(maxWidth: .infinity, minHeight: 78, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8).fill(p.paper.color))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(p.fieldBorder.color))
    }

    private func row(_ line: Budget.Line) -> some View {
        let p = theme.palette
        let category = envelopeModels.first { $0.uid.uuidString == line.id }?.category
        let pace = Budget.paceCents(capCents: line.capCents, month: month, today: Date())
        let barColor: UInt32 = switch line.level { case .ok: p.credit; case .warning: 0xE69A1E; case .over: p.debit }
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                if let category { CategoryIconView(category: category) }
                Text(line.path.last ?? "").fontWeight(.semibold)
                Text(line.path.dropLast().joined(separator: " › ")).foregroundStyle(p.registerSecondaryText.color)
                Spacer()
                Text("\(Money.format(line.spentCents)) / \(Money.format(line.capCents, currency: true))").monospacedDigit()
                Text(line.remainingCents >= 0 ? "reste \(Money.format(line.remainingCents, currency: true))"
                                              : "dépassé de \(Money.format(-line.remainingCents, currency: true))")
                    .monospacedDigit().fontWeight(.semibold)
                    .foregroundStyle((line.remainingCents >= 0 ? p.credit : p.debit).color)
                    .frame(width: 150, alignment: .trailing)
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(p.paperLine.color)
                    Capsule().fill(barColor.color).frame(width: g.size.width * min(1, line.ratio))
                    if let pace, line.capCents > 0 {
                        Rectangle().fill(p.registerText.color.opacity(0.7)).frame(width: 2, height: 14)
                            .offset(x: g.size.width * Double(pace) / Double(line.capCents) - 1)
                            .help("Au rythme régulier : \(Money.format(pace, currency: true)) aujourd'hui")
                    }
                }
            }
            .frame(height: 10)
        }
        .font(theme.font(12)).foregroundStyle(p.registerText.color)
    }

    /// Bandeau d'un mois terminé (à partir du mois de début du budget).
    @ViewBuilder private func banner(_ data: Budget.Month) -> some View {
        let p = theme.palette
        let now = ReportMonth(containing: Date())
        let start = setups.first.map { ReportMonth(year: $0.startYear, month: $0.startMonth) } ?? now
        if month < now, !(month < start) {
            let status = (try? BudgetStore.status(month: month, context: context)) ?? .open
            let toSave = Budget.toSave(data)
            HStack(spacing: 10) {
                switch status {
                case .saved(let cents, let date, let uid):
                    Image(systemName: "checkmark.seal.fill").foregroundStyle(p.credit.color)
                    Text("Mis de côté : \(Money.format(cents, currency: true)) le \(Day.format(date))")
                    Spacer()
                    Button("Voir l'opération") { open(uid) }.buttonStyle(ThemedButtonStyle())
                case .skipped:
                    Image(systemName: "minus.circle").foregroundStyle(p.registerSecondaryText.color)
                    Text("Pas de mise de côté pour \(month.label).")
                    Spacer()
                    Button("Annuler") { run { try BudgetStore.unskip(month: month, context: context) } }
                        .buttonStyle(ThemedButtonStyle())
                case .open where toSave > 0:
                    Image(systemName: "banknote.fill").foregroundStyle(p.credit.color)
                    Text("\(month.title) : il reste \(Money.format(toSave, currency: true))").fontWeight(.semibold)
                    Spacer()
                    Button("Pas ce mois-ci") { run { try BudgetStore.skip(month: month, context: context) } }
                        .buttonStyle(ThemedButtonStyle())
                    Button("Mettre de côté…") { savingAside = true }.buttonStyle(ThemedButtonStyle(prominent: true))
                case .open where data.remainingCents == 0:
                    Image(systemName: "checkmark.circle").foregroundStyle(p.registerSecondaryText.color)
                    Text("\(month.title) : rien à mettre de côté")
                case .open:
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(p.debit.color)
                    Text(data.remainingCents < 0 ? "\(month.title) dépassé de \(Money.format(-data.remainingCents, currency: true))"
                                                 : "\(month.title) : rien à mettre de côté")
                }
                if case .open = status, toSave <= 0 { Spacer() }
            }
            .font(theme.font(12)).foregroundStyle(p.registerText.color)
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 8).fill(p.paper.color))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(p.fieldBorder.color))
        }
    }

    /// Opérations du mois rattachées à cette enveloppe (pas à une enveloppe plus précise).
    private func operations(_ line: Budget.Line, entries: [ReportEntry], envelopes: [Budget.Line]) -> [ReportEntry] {
        let envs = envelopes.map { Budget.Envelope(id: $0.id, path: $0.path, capCents: $0.capCents) }
        return entries.filter { e in
            e.date >= month.start && e.date < month.end && e.amountCents != 0
                && Budget.envelope(for: e.fullPath, among: envs)?.id == line.id
        }
        .sorted { ($0.date, $0.account, $0.payee) > ($1.date, $1.account, $1.payee) }
    }

    private func open(_ uid: UUID) {
        guard let t = try? TransactionStore.live(uid: uid, context: context), let account = t.account else { return }
        opened = nil
        onOpenTransaction(account, uid)
    }

    private func run(_ action: () throws -> Void) {
        do { try action() } catch { self.error = error.localizedDescription }
    }
}
