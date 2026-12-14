import SwiftData
import SwiftUI
import XCTest
@testable import MacMoney

/// Banque affichée en tête du registre : choix de la fiche, puis liaison bancaire, puis nom du compte.
@MainActor
final class AccountBankTests: XCTestCase {
    private func context() throws -> ModelContext {
        let container = try ModelContainer(for: Schema(SchemaModels.all), configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        return ModelContext(container)
    }

    func testBankNamePrecedence() throws {
        let ctx = try context()
        let a = Account(name: "CRELAN - FACTURES", kind: .checking)
        ctx.insert(a)
        XCTAssertEqual(a.bankDisplayName, "Crelan", "reconnue dans le nom du compte")

        let link = BankLink(account: a, aspspName: "Crelan Bank", country: "BE", sessionID: "s", accountUID: "u")
        ctx.insert(link)
        try ctx.save()
        XCTAssertEqual(a.bankDisplayName, "Crelan Bank", "la liaison bancaire passe avant le nom")

        a.bankName = "  Ma banque  "
        XCTAssertEqual(a.bankDisplayName, "Ma banque", "le choix de la fiche passe avant tout")

        let b = Account(name: "Livret d'épargne", kind: .savings)
        ctx.insert(b)
        XCTAssertNil(b.bankDisplayName)
    }

    func testHeaderSubtitle() throws {
        let ctx = try context()
        let a = Account(name: "Compte fictif KBC", kind: .checking)
        ctx.insert(a)
        XCTAssertEqual(AccountHeaderView(account: a).subtitle, "KBC")
        a.number = "BE00 0000 0000 0000"
        XCTAssertEqual(AccountHeaderView(account: a).subtitle, "KBC · BE00 0000 0000 0000")
        let b = Account(name: "Portefeuille", kind: .cash)
        ctx.insert(b)
        XCTAssertNil(AccountHeaderView(account: b).subtitle)
    }

    func testHeaderRenders() throws {
        let ctx = try context()
        let a = Account(name: "Banque Exemple - Courant", kind: .checking)
        a.bankName = "Banque Exemple"
        ctx.insert(a)
        let view = AccountHeaderView(account: a).environment(\.theme, ResolvedTheme.make(.ledger, dark: false))
        let rep = try XCTUnwrap(ThemedComponentsTests.render(view, size: CGSize(width: 700, height: 60)))
        if let out = ProcessInfo.processInfo.environment["MM_PREVIEW_OUT"] {
            try XCTUnwrap(rep.representation(using: .png, properties: [:]))
                .write(to: URL(fileURLWithPath: out).appendingPathComponent("entete-registre.png"))
        }
    }
}
