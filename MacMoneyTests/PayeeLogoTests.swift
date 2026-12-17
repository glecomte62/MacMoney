import AppKit
import SwiftData
import SwiftUI
import XCTest
@testable import MacMoney

final class PayeeLogoMatchTests: XCTestCase {
    typealias M = PayeeLogoMatch
    let today = Day.make(2026, 12, 17)

    func entry(_ id: String, _ pattern: String, domain: String = "", image: Bool = true, symbol: String? = nil, manual: Bool,
               disabled: Bool = false, last: Date? = nil) -> M.Entry {
        M.Entry(id: id, pattern: pattern, domain: domain, hasImage: image, symbolName: symbol, isManual: manual, isDisabled: disabled, lastAttempt: last)
    }

    func testMerchantDirectoryMatchesWholeWords() {
        XCTAssertEqual(MerchantDirectory.match(payee: "DELHAIZE LA LOUVIERE   LA LOUVIER")?.domain, "delhaize.be")
        XCTAssertEqual(MerchantDirectory.match(payee: "ALDI 22 LA LOUVIERE")?.domain, "aldi.be")
        XCTAssertEqual(MerchantDirectory.match(payee: "Parking SNCB")?.domain, "belgiantrain.be")
        XCTAssertEqual(MerchantDirectory.match(payee: "McDonald's Mons")?.domain, "mcdonalds.be")
        XCTAssertNil(MerchantDirectory.match(payee: "Aldiana voyages fictifs"), "mot entier seulement")
        XCTAssertNil(MerchantDirectory.match(payee: "Personne Fictive"))
        XCTAssertEqual(Set(MerchantDirectory.merchants.map(\.domain)).count, MerchantDirectory.merchants.count, "un site par enseigne")
    }

    func testManualWinsAndLongestPatternFirst() {
        let entries = [entry("auto", "delhaize", domain: "delhaize.be", manual: false),
                       entry("m1", "delhaize", manual: true),
                       entry("m2", "delhaize la louviere", manual: true)]
        XCTAssertEqual(M.resolve(payee: "DELHAIZE LA LOUVIERE", entries: entries, today: today), .show("m2"))
        XCTAssertEqual(M.resolve(payee: "Delhaize Mons", entries: entries, today: today), .show("m1"))
    }

    func testDisabledManualHidesAutomatic() {
        let entries = [entry("auto", "aldi", domain: "aldi.be", manual: false), entry("m", "aldi", image: false, manual: true, disabled: true)]
        XCTAssertEqual(M.resolve(payee: "ALDI 22", entries: entries, today: today), .none)
    }

    func testSymbolCountsAsLogo() {
        XCTAssertEqual(M.resolve(payee: "Boulangerie Fictive", entries: [entry("m", "boulangerie", image: false, symbol: "cart.fill", manual: true)],
                                 today: today), .show("m"))
    }

    func testAutomaticFetchOnceThenRetryAfter30Days() {
        let aldi = MerchantDirectory.match(payee: "aldi")!
        XCTAssertEqual(M.resolve(payee: "ALDI 22", entries: [], today: today), .fetch(aldi))
        let failed = [entry("a", "aldi", domain: "aldi.be", image: false, manual: false, last: Day.make(2026, 12, 1))]
        XCTAssertEqual(M.resolve(payee: "ALDI 22", entries: failed, today: today), .none)
        XCTAssertEqual(M.resolve(payee: "ALDI 22", entries: failed, today: Day.make(2027, 1, 5)), .fetch(aldi))
        XCTAssertEqual(M.resolve(payee: "ALDI 22", entries: [entry("a", "aldi", domain: "aldi.be", manual: false)], today: today), .show("a"))
    }

    func testUnknownPayeeHasNoLogo() {
        XCTAssertEqual(M.resolve(payee: "Personne Fictive", entries: [], today: today), .none)
        XCTAssertEqual(M.resolve(payee: "", entries: [], today: today), .none)
    }

    func testSuggestedPattern() {
        XCTAssertEqual(M.suggestedPattern("DELHAIZE LA LOUVIERE"), "delhaize")
        XCTAssertEqual(M.suggestedPattern("La Louvi_ 3   LA LOUVIERE"), "louvi")
        XCTAssertEqual(M.suggestedPattern("12345 Boulangerie Fictive"), "boulangerie")
    }
}

@MainActor
final class PayeeLogosCatalogTests: XCTestCase {
    var container: ModelContainer!

    override func setUp() async throws {
        container = try ModelContainer(for: Schema(SchemaModels.all), configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    }

    static var pngData: Data {
        let image = NSImage(size: NSSize(width: 32, height: 32))
        image.lockFocus(); NSColor.systemRed.setFill(); NSRect(x: 0, y: 0, width: 32, height: 32).fill(); image.unlockFocus()
        let rep = NSBitmapImageRep(data: image.tiffRepresentation!)!
        return rep.representation(using: .png, properties: [:])!
    }

    func testAutomaticLogoFetchedOnceAndSaved() async throws {
        var calls: [String] = []
        let logos = PayeeLogos(fetcher: { domain in calls.append(domain); return Self.pngData })
        logos.attach(container)
        let saved = expectation(description: "enregistré")
        logos.onBatchSaved = { saved.fulfill() }
        XCTAssertNil(logos.logo(for: "DELHAIZE LA LOUVIERE"), "pas encore cherché")
        XCTAssertNil(logos.logo(for: "Delhaize Mons"))
        await fulfillment(of: [saved], timeout: 5)
        XCTAssertEqual(calls, ["delhaize.be"], "une seule recherche par enseigne")
        guard case .image = logos.logo(for: "DELHAIZE LA LOUVIERE") else { return XCTFail("logo attendu") }
        let records = try ModelContext(container).fetch(FetchDescriptor<PayeeLogo>())
        XCTAssertEqual(records.map(\.pattern), ["delhaize"])
        XCTAssertNotNil(records.first?.lastAttempt)
    }

    func testFailedFetchIsRememberedWithoutImage() async throws {
        let logos = PayeeLogos(fetcher: { _ in nil })
        logos.attach(container)
        let saved = expectation(description: "enregistré")
        logos.onBatchSaved = { saved.fulfill() }
        _ = logos.logo(for: "ALDI 22")
        await fulfillment(of: [saved], timeout: 5)
        XCTAssertNil(logos.logo(for: "ALDI 22"))
        let r = try XCTUnwrap(ModelContext(container).fetch(FetchDescriptor<PayeeLogo>()).first)
        XCTAssertNil(r.imageData)
        XCTAssertNotNil(r.lastAttempt)
    }

    func testManualSettingThenRemoval() throws {
        let logos = PayeeLogos(fetcher: nil)
        logos.attach(container)
        XCTAssertThrowsError(try logos.setManual(pattern: "boulangerie", domain: "", imageData: nil, symbolName: nil, disabled: false)) {
            XCTAssertEqual($0 as? PayeeLogos.LogoError, .nothingChosen)
        }
        try logos.setManual(pattern: "Boulangerie", domain: "https://www.exemple-fictif.be", imageData: Self.pngData, symbolName: nil, disabled: false)
        guard case .image = logos.logo(for: "BOULANGERIE FICTIVE") else { return XCTFail("logo attendu") }
        XCTAssertEqual(logos.manual(pattern: "boulangerie")?.domain, "exemple-fictif.be")
        try logos.setManual(pattern: "boulangerie", domain: "", imageData: Self.pngData, symbolName: nil, disabled: true)
        XCTAssertNil(logos.logo(for: "BOULANGERIE FICTIVE"))
        XCTAssertEqual(try ModelContext(container).fetch(FetchDescriptor<PayeeLogo>()).count, 1, "remplacé, pas doublé")
        try logos.removeManual(pattern: "boulangerie")
        XCTAssertNil(logos.manual(pattern: "boulangerie"))
    }

    func testNoFetcherNeverSchedules() {
        let logos = PayeeLogos(fetcher: nil)
        logos.attach(container)
        XCTAssertNil(logos.logo(for: "DELHAIZE"))
        XCTAssertTrue((try? ModelContext(container).fetch(FetchDescriptor<PayeeLogo>()))?.isEmpty ?? false)
    }
}
