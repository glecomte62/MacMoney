import SwiftUI

/// Largeurs des colonnes, partagées par l'en-tête, les lignes et la ligne de saisie.
enum RegisterColumns {
    static let date: CGFloat = 70
    static let number: CGFloat = 70
    static let payee: CGFloat = 220
    static let category: CGFloat = 200
    static let amount: CGFloat = 90
    static let mark: CGFloat = 22
    static let balance: CGFloat = 100
}

struct RegisterHeader: View {
    var body: some View {
        HStack(spacing: 0) {
            cell("Date", RegisterColumns.date)
            cell("N°", RegisterColumns.number)
            cell("Bénéficiaire", RegisterColumns.payee)
            cell("Catégorie", RegisterColumns.category)
            cell("Mémo", nil)
            cell("Débit", RegisterColumns.amount, trailing: true)
            cell("R", RegisterColumns.mark)
            cell("Crédit", RegisterColumns.amount, trailing: true)
            cell("Solde", RegisterColumns.balance, trailing: true)
        }
        .font(Win95.font)
    }

    private func cell(_ title: String, _ width: CGFloat?, trailing: Bool = false) -> some View {
        Text(title)
            .frame(maxWidth: width == nil ? .infinity : width, alignment: trailing ? .trailing : .leading)
            .frame(width: width)
            .padding(.horizontal, 4).padding(.vertical, 2)
            .background(Win95.face)
            .win95Bevel(.raised, width: 1)
    }
}

struct RegisterRowData: Identifiable, Equatable {
    var id: UUID
    var date: Date
    var number: String
    var payee: String
    var category: String
    var memo: String
    var amountCents: Int
    var status: TransactionStatus
    var balanceCents: Int
    var isPlanned: Bool
}

struct RegisterRow: View {
    var row: RegisterRowData
    var index: Int
    var selected: Bool
    var onToggleCleared: () -> Void

    var body: some View {
        let fg: Color = selected ? .white : (row.isPlanned ? Win95.shadow : .black)
        HStack(spacing: 0) {
            text(Day.format(row.date), RegisterColumns.date)
            text(row.number, RegisterColumns.number)
            text(row.payee, RegisterColumns.payee)
            text(row.category, RegisterColumns.category, color: selected ? .white : Win95.navy)
            text(row.memo, nil)
            text(row.amountCents < 0 ? Money.format(-row.amountCents) : "", RegisterColumns.amount, trailing: true)
            Text(row.status.mark)
                .frame(width: RegisterColumns.mark)
                .contentShape(Rectangle())
                .onTapGesture(perform: onToggleCleared)
                .accessibilityLabel(row.status == .none ? "Pointer" : "Pointée")
            text(row.amountCents > 0 ? Money.format(row.amountCents) : "", RegisterColumns.amount, trailing: true,
                 color: selected ? .white : Win95.credit)
            text(Money.format(row.balanceCents), RegisterColumns.balance, trailing: true,
                 color: selected ? .white : (row.balanceCents < 0 ? Win95.debit : .black))
        }
        .font(Win95.font)
        .foregroundStyle(fg)
        .frame(height: 18)
        .background(selected ? Win95.navy : (index % 2 == 0 ? Win95.ledgerAlt : Color.white))
    }

    private func text(_ s: String, _ width: CGFloat?, trailing: Bool = false, color: Color? = nil) -> some View {
        Text(s).lineLimit(1).monospacedDigit()
            .foregroundStyle(color ?? (selected ? .white : (row.isPlanned ? Win95.shadow : .black)))
            .frame(maxWidth: width == nil ? .infinity : width, alignment: trailing ? .trailing : .leading)
            .frame(width: width)
            .padding(.horizontal, 4)
    }
}
