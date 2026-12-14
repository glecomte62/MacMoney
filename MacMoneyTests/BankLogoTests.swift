import AppKit
import XCTest
@testable import MacMoney

@MainActor
final class BankLogoTests: XCTestCase {
    func png(_ side: Int) -> Data {
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8, samplesPerPixel: 4,
                                   hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSColor.blue.setFill(); NSRect(x: 0, y: 0, width: side, height: side).fill()
        NSColor.red.setFill(); NSRect(x: 0, y: 0, width: side / 2, height: side / 2).fill()
        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .png, properties: [:])!
    }

    func testNormalizeDomain() {
        XCTAssertEqual(BankLogo.normalizeDomain("https://www.KBC.be/fr/particuliers"), "kbc.be")
        XCTAssertEqual(BankLogo.normalizeDomain("  belfius.be "), "belfius.be")
        XCTAssertEqual(BankLogo.normalizeDomain("http://ing.be"), "ing.be")
        XCTAssertNil(BankLogo.normalizeDomain("pas un site"))
        XCTAssertNil(BankLogo.normalizeDomain(""))
    }

    func testIconLinksOrderedBySize() {
        let html = """
        <html><head>
        <link rel="icon" href="/favicon-32.png" sizes="32x32">
        <LINK REL='apple-touch-icon' HREF='/img/apple-180.png' sizes='180x180'>
        <link rel="mask-icon" href="/mask.svg">
        <link href="https://cdn.exemple.test/icon-192.png" rel="icon" sizes="192x192" type="image/png">
        <link rel="stylesheet" href="/style.css">
        </head></html>
        """
        let links = BankLogo.iconLinks(html: html, base: URL(string: "https://www.banque-fictive.test/")!)
        XCTAssertEqual(links.map(\.absoluteString), [
            "https://www.banque-fictive.test/img/apple-180.png",
            "https://cdn.exemple.test/icon-192.png",
            "https://www.banque-fictive.test/favicon-32.png",
        ])
    }

    func testFindUsesPageLinksFirst() async {
        var asked: [String] = []
        let pages: [String: Data] = [
            "https://www.banque-fictive.test/": Data(#"<link rel="apple-touch-icon" href="/a.png">"#.utf8),
            "https://www.banque-fictive.test/a.png": png(180),
        ]
        let data = await BankLogo.find(domain: "banque-fictive.test") { url in
            asked.append(url.absoluteString)
            guard let d = pages[url.absoluteString] else { throw URLError(.fileDoesNotExist) }
            return d
        }
        XCTAssertNotNil(data)
        XCTAssertEqual(asked, ["https://www.banque-fictive.test/", "https://www.banque-fictive.test/a.png"])
        XCTAssertEqual(NSBitmapImageRep(data: data!)?.pixelsWide, AccountIcon.pixels)
    }

    func testFindFallsBackToFaviconAndSkipsTinyImages() async {
        let pages: [String: Data] = [
            "https://www.banque-fictive.test/apple-touch-icon.png": png(8),     // trop petite
            "https://banque-fictive.test/favicon.ico": png(48),
        ]
        let data = await BankLogo.find(domain: "banque-fictive.test") { url in
            guard let d = pages[url.absoluteString] else { throw URLError(.fileDoesNotExist) }
            return d
        }
        XCTAssertNotNil(data)
    }

    func plain(_ side: Int, _ color: NSColor) -> Data {
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8, samplesPerPixel: 4,
                                   hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        color.setFill(); NSRect(x: 0, y: 0, width: side, height: side).fill()
        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .png, properties: [:])!
    }

    /// Cas réel (caisse-epargne.fr) : adresses d'icônes avec « &amp; » et favicon.ico tout blanc.
    func testDecodesEntitiesAndSkipsBlankFavicon() async {
        let html = #"<link rel="apple-touch-icon" href="https://cdn.exemple.test/logo.png?func=bound&amp;w=100&amp;h=100" />"#
        XCTAssertEqual(BankLogo.iconLinks(html: html, base: URL(string: "https://www.banque-fictive.test/")!).map(\.absoluteString),
                       ["https://cdn.exemple.test/logo.png?func=bound&w=100&h=100"])
        let pages: [String: Data] = [
            "https://www.banque-fictive.test/": Data(html.utf8),
            "https://cdn.exemple.test/logo.png?func=bound&w=100&h=100": png(100),
            "https://www.banque-fictive.test/favicon.ico": plain(16, .white),
        ]
        let data = await BankLogo.find(domain: "banque-fictive.test") { url in
            guard let d = pages[url.absoluteString] else { throw URLError(.fileDoesNotExist) }
            return d
        }
        XCTAssertNotNil(data)
        XCTAssertFalse(BankLogo.isBlank(data!))
        XCTAssertTrue(BankLogo.isBlank(AccountIcon.thumbnail(from: plain(16, .white))!))
        XCTAssertTrue(BankLogo.isBlank(AccountIcon.thumbnail(from: plain(16, .clear))!))
        let onlyBlank = await BankLogo.find(domain: "banque-fictive.test") { url in
            guard url.absoluteString.hasSuffix("favicon.ico") else { throw URLError(.fileDoesNotExist) }
            return self.plain(16, .white)
        }
        XCTAssertNil(onlyBlank, "un favicon blanc n'est pas un logo")
    }

    func testFindReturnsNilWhenNothing() async {
        let data = await BankLogo.find(domain: "banque-fictive.test") { _ in throw URLError(.notConnectedToInternet) }
        XCTAssertNil(data)
    }

    func testDirectoryMatchesAccountNames() {
        XCTAssertEqual(BankDirectory.match(accountName: "Compte KBC courant")?.domain, "kbc.be")
        XCTAssertEqual(BankDirectory.match(accountName: "Épargne ING")?.domain, "ing.be")
        XCTAssertEqual(BankDirectory.match(accountName: "BNP Paribas Fortis - joint")?.domain, "bnpparibasfortis.be")
        XCTAssertEqual(BankDirectory.match(accountName: "Livret Crédit Agricole")?.domain, "credit-agricole.fr")
        XCTAssertNil(BankDirectory.match(accountName: "Portefeuille"))
        XCTAssertNil(BankDirectory.match(accountName: "Shopping"), "« ing » à l'intérieur d'un mot ne compte pas")
        XCTAssertEqual(Set(BankDirectory.banks.map(\.domain)).count, BankDirectory.banks.count)
    }
}
