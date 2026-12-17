import SwiftData
import SwiftUI
import XCTest
@testable import MacMoney

@MainActor
final class ScreenSmokeTests: XCTestCase {
    var container: ModelContainer!
    var prefs: AppPreferences!
    var suite: String!

    override func setUp() async throws {
        container = try ModelContainer(for: Schema(SchemaModels.all),
                                       configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        suite = "mm-smoke-\(UUID().uuidString)"
        prefs = AppPreferences(defaults: UserDefaults(suiteName: suite)!)
        let ctx = container.mainContext
        let g = AccountGroup(name: "Courants fictifs", order: 0); ctx.insert(g)
        let a = Account(name: "Courant fictif", kind: .checking, group: g, order: 0); ctx.insert(a)
        let s = Account(name: "Épargne fictive", kind: .savings, group: nil, order: 1); ctx.insert(s)
        let food = Category(name: "Alimentation"); ctx.insert(food)
        let t = Transaction(account: a, date: Day.make(2026, 12, 2), payee: "Boulangerie fictive"); ctx.insert(t)
        t.setSplits([(-640, food, "")])
        try ctx.save()
    }

    override func tearDown() async throws { UserDefaults().removePersistentDomain(forName: suite) }

    var firstAccount: Account { try! container.mainContext.fetch(FetchDescriptor<Account>(sortBy: [SortDescriptor(\.order)])).first! }

    func renderInEveryTheme(_ make: () -> some View, size: CGSize = CGSize(width: 1000, height: 640)) {
        for theme in ThemedComponentsTests.allThemes {
            let view = make()
                .environment(prefs)
                .environment(DataCache(observe: false))
                .environment(\.theme, theme)
                .modelContainer(container)
            XCTAssertNotNil(ThemedComponentsTests.render(view, size: size), "\(theme.id)")
        }
    }

    func testSidebarRenders() {
        renderInEveryTheme({ SidebarView(destination: .constant(.home), onEditAccount: { _ in }, onNewAccount: {}) },
                           size: CGSize(width: 260, height: 600))
    }

    func testRegisterTableAndFieldsRender() {
        let model = RegisterModel()
        model.reload(account: firstAccount, context: container.mainContext)
        let rows = model.rows
        let account = firstAccount
        renderInEveryTheme({
            VStack {
                RegisterTable(rows: rows, selection: .constant(nil), sortOrder: .constant([KeyPathComparator(\RegisterRowData.order)]),
                              customization: .constant(TableColumnCustomization()), onToggleCleared: { _ in }, onDelete: { _ in })
                HStack {
                    PayeeField(text: .constant("Boul"), onChoose: { _ in })
                    CategoryField(text: .constant("Alimentation"), excluding: account)
                }
            }
        })
    }

    func testInspectorAndSheetsRender() {
        let account = firstAccount
        let t = account.transactions.first!
        renderInEveryTheme({ TransactionInspector(account: account, transaction: nil, revision: 0, onSaved: { _ in }, onEditSplits: { _ in }) },
                           size: CGSize(width: 1000, height: 200))
        renderInEveryTheme({ TransactionInspector(account: account, transaction: t, revision: 0, onSaved: { _ in }, onEditSplits: { _ in }) },
                           size: CGSize(width: 1000, height: 200))
        renderInEveryTheme({ SplitEditorSheet(transaction: t) }, size: CGSize(width: 700, height: 420))
        let loan = Account(name: "Prêt fictif", kind: .loan, order: 9); container.mainContext.insert(loan)
        renderInEveryTheme({ LoanSplitPopover(loans: [loan], categories: [], totalCents: -46_306, date: Day.make(2026, 12, 15),
                                              initial: loan, onApply: { _ in }) }, size: CGSize(width: 480, height: 320))
        renderInEveryTheme({ ReconcileSheet(account: account, clearedCents: 0) }, size: CGSize(width: 440, height: 240))
    }

    func testAccountDetailRenders() {
        let account = firstAccount
        let commands = RegisterCommands()
        renderInEveryTheme({ AccountDetailView(account: account, commands: commands) })
        prefs.inspectorVisible = false
        renderInEveryTheme({ AccountDetailView(account: account, commands: commands) })
    }

    func testHomeEditorAndImportRender() {
        let account = firstAccount
        renderInEveryTheme({ HomeView(onOpenAccount: { _ in }) })
        renderInEveryTheme({ AccountEditorSheet(account: account) }, size: CGSize(width: 520, height: 560))
        renderInEveryTheme({ AccountEditorSheet(account: nil) }, size: CGSize(width: 520, height: 560))
        renderInEveryTheme({ ImportView(storeURL: URL(fileURLWithPath: "/dev/null")) })
    }

    func testMainWindowAndSettingsRender() {
        renderInEveryTheme({ MainWindow(storeURL: URL(fileURLWithPath: "/dev/null"), backupWarning: nil) },
                           size: CGSize(width: 1280, height: 800))
        renderInEveryTheme({ AppearanceSettingsView() }, size: CGSize(width: 520, height: 420))
    }

    func testLoanTermsSheetRenders() {
        let ctx = container.mainContext
        let loan = Account(name: "Prêt fictif", kind: .loan, order: 2); ctx.insert(loan)
        try! ctx.save()
        renderInEveryTheme({ LoanTermsSheet(account: loan) }, size: CGSize(width: 520, height: 520))
        ctx.insert(LoanTerms(account: loan, parameters: LoanParameters(
            principalCents: 300_000, annualRateMillis: 12_000, months: 3, firstDueDate: Day.make(2027, 1, 15),
            offerPaymentCents: 102_007)))
        try! ctx.save()
        renderInEveryTheme({ LoanTermsSheet(account: loan) }, size: CGSize(width: 520, height: 520))
    }

    func testAmortizationViewRenders() {
        let ctx = container.mainContext
        let loan = Account(name: "Prêt fictif", kind: .loan, order: 3); ctx.insert(loan)
        try! ctx.save()
        renderInEveryTheme({ AmortizationView(account: loan, today: Day.make(2027, 2, 3)) })   // sans conditions
        ctx.insert(LoanTerms(account: loan, parameters: LoanParameters(
            principalCents: 20_000_000, annualRateMillis: 3_450, months: 240, firstDueDate: Day.make(2027, 1, 15),
            offerPaymentCents: 115_479, insuranceMode: .percentOfRemaining, insuranceValue: 360)))
        try! ctx.save()
        renderInEveryTheme({ AmortizationView(account: loan, today: Day.make(2027, 2, 3)) })
        renderInEveryTheme({ AccountDetailView(account: loan, commands: RegisterCommands()) })
        XCTAssertNotNil(ThemedComponentsTests.render(
            AmortizationPrintView(title: "Prêt fictif", rows: Amortization.schedule(loan.loanTerms!.parameters).installments),
            size: CGSize(width: 540, height: 800)))
    }

    func testCategoryIconViewRenders() {
        renderInEveryTheme({ HStack { CategoryIconView(symbol: "fuelpump.fill", colorHex: 0xC0392B); CategoryIconView(symbol: "tag.fill", colorHex: nil) } },
                           size: CGSize(width: 80, height: 30))
        renderInEveryTheme({ CategoryField(text: .constant("Alimentation"), excluding: firstAccount) }, size: CGSize(width: 320, height: 40))
    }

    func testCategoryScreensRender() throws {
        let ctx = container.mainContext
        let maison = MacMoney.Category(name: "Maison"); ctx.insert(maison)
        let energie = MacMoney.Category(name: "Énergie", parent: maison); ctx.insert(energie)
        energie.colorHex = "D4AC0D"
        try ctx.save()
        XCTAssertTrue(Destination.categories.isAvailable)
        XCTAssertTrue(Destination.navigation.contains(.categories))
        renderInEveryTheme({ CategoriesView() })
        renderInEveryTheme({ CategoryEditorSheet(category: nil, parent: maison) }, size: CGSize(width: 520, height: 560))
        renderInEveryTheme({ CategoryEditorSheet(category: energie, parent: nil) }, size: CGSize(width: 520, height: 560))
        renderInEveryTheme({ CategoryDeleteSheet(category: maison) }, size: CGSize(width: 480, height: 260))
    }

    func testBanknotesRender() {
        for v in Banknotes.values {
            renderInEveryTheme({ BanknoteView(value: v, width: 230) }, size: CGSize(width: 240, height: 120))
        }
        for tier in 0...5 {
            renderInEveryTheme({ BanknoteStackView(tier: tier, width: 160) }, size: CGSize(width: 220, height: 130))
        }
        renderInEveryTheme({ CrumpledBanknoteView(width: 160) }, size: CGSize(width: 200, height: 130))
    }

    func testEmptyStatesAndHomeRender() throws {
        renderInEveryTheme({ EmptyStateView(title: "Aucune opération", message: "⌘N pour saisir la première.", value: 10) },
                           size: CGSize(width: 500, height: 300))
        renderInEveryTheme({ HomeView(onOpenAccount: { _ in }) })
        let ctx = container.mainContext
        let empty = Account(name: "Vide fictif", kind: .checking, order: 9); ctx.insert(empty)
        try ctx.save()
        renderInEveryTheme({ AccountDetailView(account: empty, commands: RegisterCommands()) })
        for a in try ctx.fetch(FetchDescriptor<Account>()) { ctx.delete(a) }
        try ctx.save()
        renderInEveryTheme({ HomeView(onOpenAccount: { _ in }) })   // aucun compte
    }

    func testCashViewsRender() throws {
        let ctx = container.mainContext
        let cash = Account(name: "Portefeuille fictif", kind: .cash, order: 7); ctx.insert(cash)
        try ctx.save()
        renderInEveryTheme({ CashHeaderView(account: cash, onCount: {}) }, size: CGSize(width: 900, height: 110))
        renderInEveryTheme({ WalletCountSheet(account: cash) }, size: CGSize(width: 620, height: 720))
        ctx.insert(CashCount(account: cash, date: Day.make(2026, 12, 1), counts: [2_000: 1, 200: 2], balanceCents: 2_500))
        try ctx.save()
        renderInEveryTheme({ CashHeaderView(account: cash, onCount: {}) }, size: CGSize(width: 900, height: 110))
        renderInEveryTheme({ AccountDetailView(account: cash, commands: RegisterCommands()) })
        renderInEveryTheme({ CoinView(cents: 50, size: 34) }, size: CGSize(width: 40, height: 40))
    }

    func testRulesRender() throws {
        XCTAssertTrue(Destination.rules.isAvailable)
        XCTAssertTrue(Destination.navigation.contains(.rules))
        renderInEveryTheme({ RulesView() })
        let ctx = container.mainContext
        let rule = ImportRule(pattern: "delhaize", renameTo: "Delhaize", categoryText: "Alimentation", order: 0)
        ctx.insert(rule)
        try ctx.save()
        renderInEveryTheme({ RulesView() })
        renderInEveryTheme({ RuleEditorSheet(rule: rule) }, size: CGSize(width: 520, height: 320))
        renderInEveryTheme({ RuleEditorSheet(rule: nil, prefill: .init(pattern: "boulangerie", renameTo: "", categoryText: "")) },
                           size: CGSize(width: 520, height: 320))
    }

    func testInboxRenders() throws {
        let ctx = container.mainContext
        let a = firstAccount
        let manual = Transaction(account: a, date: Day.make(2026, 12, 9), payee: "Courses fictives"); ctx.insert(manual)
        manual.setSplits([(-4_200, nil, "")])
        // Opération déjà reçue de la banque : la ligne du 11 en est un doublon probable.
        let known = Transaction(account: a, date: Day.make(2026, 12, 10), payee: "Employeur fictif"); ctx.insert(known)
        known.setSplits([(150_000, nil, "")]); known.status = .cleared; known.sourceID = "ref:ANCIENNE"
        try ctx.save()
        _ = try ImportInbox.stage([
            ImportLine(date: Day.make(2026, 12, 3), amountCents: -640, payee: "BOULANGERIE FICTIVE", memo: "Pain"),
            ImportLine(date: Day.make(2026, 12, 10), amountCents: -4_200, payee: "SUPERMARCHE FICTIF"),
            ImportLine(date: Day.make(2026, 12, 11), amountCents: 150_000, payee: "EMPLOYEUR FICTIF", reference: "R9"),
        ], into: a, origin: .file, context: ctx)
        XCTAssertEqual(a.pendingCount, 3)
        let dup = try XCTUnwrap(a.pendingTransactions.first { $0.rawPayee == "EMPLOYEUR FICTIF" })
        XCTAssertEqual(dup.duplicateUID, known.uid)
        renderInEveryTheme({ InboxSection(account: a, onChanged: {}) }, size: CGSize(width: 1000, height: 300))
        renderInEveryTheme({ AccountDetailView(account: a, commands: RegisterCommands()) })
        renderInEveryTheme({ SidebarView(destination: .constant(.home), onEditAccount: { _ in }, onNewAccount: {}) },
                           size: CGSize(width: 260, height: 600))
    }

    func testStatementImportRenders() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("releve-fictif-\(UUID().uuidString).csv")
        try "Date;Libellé;Montant\n05/12/2026;Boulangerie fictive;-6,40\n06/12/2026;Employeur fictif;1.500,00\n"
            .write(to: url, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: url) }
        renderInEveryTheme({ StatementImportSheet(fileURL: url, onDone: { _ in }) }, size: CGSize(width: 820, height: 680))
        renderInEveryTheme({ ImportView(storeURL: URL(fileURLWithPath: "/dev/null")) })
    }

    func testAccountIconsRender() throws {
        let a = firstAccount
        renderInEveryTheme({ AccountIconSheet(account: a) }, size: CGSize(width: 620, height: 420))
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 64, pixelsHigh: 64, bitsPerSample: 8, samplesPerPixel: 4,
                                   hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        a.iconImageData = AccountIcon.thumbnail(from: rep.representation(using: .png, properties: [:])!)
        try container.mainContext.save()
        renderInEveryTheme({ AccountIconView(account: a, size: 18) }, size: CGSize(width: 24, height: 24))
        renderInEveryTheme({ SidebarView(destination: .constant(.home), onEditAccount: { _ in }, onNewAccount: {}) },
                           size: CGSize(width: 260, height: 600))
        renderInEveryTheme({ HomeView(onOpenAccount: { _ in }) })
        renderInEveryTheme({ AccountEditorSheet(account: a) }, size: CGSize(width: 620, height: 820))
    }

    func testReportsRender() throws {
        try MonthlyReportTests.fixture(container.mainContext)
        renderInEveryTheme({ ReportsView(storeURL: nil) }, size: CGSize(width: 1100, height: 1400))
        renderInEveryTheme({ MonthlyReportSheet(storeURL: nil) }, size: CGSize(width: 480, height: 260))
    }

    func testSchedulesRender() throws {
        let ctx = container.mainContext
        let s = ScheduledTransaction(account: firstAccount, payee: "Propriétaire fictif", firstDate: Day.make(2026, 11, 5)); ctx.insert(s)
        s.setSplits([(-80_000, nil, nil, "")])
        try ScheduleEngine.generateAll(context: ctx, today: Day.make(2026, 12, 12), horizonDays: 31)
        renderInEveryTheme({ SchedulesView() }, size: CGSize(width: 1100, height: 700))
        renderInEveryTheme({ ScheduleEditorSheet(schedule: s) }, size: CGSize(width: 640, height: 560))
        renderInEveryTheme({ ScheduleEditorSheet(schedule: nil) }, size: CGSize(width: 640, height: 560))
        renderInEveryTheme({ HomeView(onOpenAccount: { _ in }) })
    }

    func testFixedChargesRender() throws {
        let url = try FFMOImporterTests.makeWorkbook()
        _ = try FFMOImporter.run(source: url, context: container.mainContext, today: Day.make(2026, 3, 15))
        let c = try FixedChargeSource.charges(container.mainContext).first!
        renderInEveryTheme({ FixedChargesView(storeURL: nil) }, size: CGSize(width: 1300, height: 800))
        renderInEveryTheme({ FixedChargeEditorSheet(charge: c) }, size: CGSize(width: 700, height: 600))
        renderInEveryTheme({ FixedChargeCellEditor(charge: c, year: 2026, month: 2, cell: nil, movement: nil) }, size: CGSize(width: 420, height: 220))
        renderInEveryTheme({ HomeView(onOpenAccount: { _ in }) })
    }

    func testBanksRender() throws {
        let ctx = container.mainContext
        let a = try XCTUnwrap(try ctx.fetch(FetchDescriptor<Account>()).first)
        let ok = BankLink(account: a, aspspName: "KBC", country: "BE", sessionID: "S", accountUID: "U1")
        ok.label = "Compte fictif · BE00 0000 0000 0000"
        ok.lastSync = Day.make(2026, 12, 10); ok.validUntil = Day.make(2027, 6, 1); ok.bankBalanceCents = 12_345
        let ko = BankLink(account: a, aspspName: "Crelan", country: "BE", sessionID: "S2", accountUID: "U2")
        ko.needsReconnect = true; ko.lastError = "L'autorisation de la banque a expiré : reconnectez le compte."
        ctx.insert(ok); ctx.insert(ko)
        try ctx.save()
        renderInEveryTheme({ BanksSheet(assumeConfigured: true) }, size: CGSize(width: 720, height: 420))
        renderInEveryTheme({ BanksSheet(assumeConfigured: false) }, size: CGSize(width: 720, height: 620))
        renderInEveryTheme({ BankConnectSheet(reconnecting: nil, onLinked: { _ in }) }, size: CGSize(width: 620, height: 420))
        renderInEveryTheme({ HomeView(onOpenAccount: { _ in }) })
    }

    func testBudgetViewRenders() throws {
        let ctx = container.mainContext
        let food = try ctx.fetch(FetchDescriptor<MacMoney.Category>()).first!
        renderInEveryTheme({ BudgetView() })                                    // état vide
        try BudgetStore.add(category: food, capCents: 30_000, context: ctx, today: Day.make(2026, 12, 1))
        renderInEveryTheme({ BudgetView(initialMonth: ReportMonth(year: 2026, month: 12)) })
        renderInEveryTheme({ BudgetView(initialMonth: ReportMonth(year: 2026, month: 11)) })   // mois passé, bandeau
    }

    func testEnvelopesEditorRenders() throws {
        let ctx = container.mainContext
        let food = try ctx.fetch(FetchDescriptor<MacMoney.Category>()).first!
        try BudgetStore.add(category: food, capCents: 30_000, context: ctx, today: Day.make(2026, 12, 1))
        renderInEveryTheme({ EnvelopesEditorSheet() }, size: CGSize(width: 720, height: 600))
        renderInEveryTheme({ EnvelopesEditorSheet(proposeOnOpen: true) }, size: CGSize(width: 720, height: 600))
    }

    func testSaveAsideSheetRenders() {
        renderInEveryTheme({ SaveAsideSheet(month: ReportMonth(year: 2026, month: 11), amountCents: 8_420) },
                           size: CGSize(width: 480, height: 300))
    }

    func testBudgetHomeCardRenders() {
        let dec = ReportMonth(year: 2026, month: 12)
        let current = Budget.Month(month: dec, lines: [Budget.Line(id: "a", path: ["Courses"], capCents: 30_000, spentCents: 32_000),
                                                       Budget.Line(id: "b", path: ["Horeca"], capCents: 10_000, spentCents: 2_000)])
        let previous = Budget.Month(month: dec.previous, lines: [Budget.Line(id: "a", path: ["Courses"], capCents: 30_000, spentCents: 21_580)])
        renderInEveryTheme({ BudgetHomeCard(current: current, previous: previous, previousToSave: 8_420, onOpen: {}) },
                           size: CGSize(width: 520, height: 160))
    }

    func testPaymentPlansRender() throws {
        let ctx = container.mainContext
        firstAccount.key = "courant-fictif"
        try ctx.save()
        let rows = zip(PaymentPlanMath.monthlyDates(first: Day.make(2027, 1, 15), count: 3), PaymentPlanMath.split(totalCents: 30_000, count: 3))
            .map { (date: $0.0, amountCents: $0.1) }
        _ = try PaymentPlanStore.create(PaymentPlanStore.Draft(name: "Plan fictif", payee: "Receveur fictif", iban: "", reference: "",
                                                               categoryPath: "Taxe fictive", accountKey: "courant-fictif",
                                                               totalCents: 30_000, rows: rows), context: ctx)
        renderInEveryTheme({ PaymentPlansView(creating: .constant(false), onOpenTransaction: { _, _ in }) })
        renderInEveryTheme({ PaymentPlanEditorSheet(plan: nil) }, size: CGSize(width: 640, height: 640))
        renderInEveryTheme({ SidebarView(destination: .constant(.home), onEditAccount: { _ in }, onNewAccount: {}) },
                           size: CGSize(width: 260, height: 600))
    }

    func testPayeeLogosRender() throws {
        let logos = PayeeLogos(fetcher: nil)
        logos.attach(container)
        try logos.setManual(pattern: "boulangerie", domain: "", imageData: PayeeLogosCatalogTests.pngData, symbolName: nil, disabled: false)
        let model = RegisterModel()
        model.reload(account: firstAccount, context: container.mainContext)
        let rows = model.rows
        renderInEveryTheme({
            RegisterTable(rows: rows, selection: .constant(nil), sortOrder: .constant([KeyPathComparator(\RegisterRowData.order)]),
                          customization: .constant(TableColumnCustomization()), onToggleCleared: { _ in }, onDelete: { _ in })
                .environment(logos)
        })
        renderInEveryTheme({ PayeeLogoSheet(payee: "Boulangerie fictive").environment(logos) }, size: CGSize(width: 520, height: 360))
    }
}
