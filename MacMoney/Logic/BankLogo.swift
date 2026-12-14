import AppKit
import Foundation

/// Logo d'une banque, cherché sur son propre site (icônes déclarées dans la page d'accueil, puis
/// emplacements habituels) : aucune demande à un service tiers.
enum BankLogo {
    /// « https://www.KBC.be/fr » → « kbc.be » ; nil si ce n'est pas un nom de site.
    static func normalizeDomain(_ text: String) -> String? {
        var s = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        for prefix in ["https://", "http://"] where s.hasPrefix(prefix) { s.removeFirst(prefix.count) }
        if let slash = s.firstIndex(where: { $0 == "/" || $0 == "?" || $0 == "#" }) { s = String(s[..<slash]) }
        if s.hasPrefix("www.") { s.removeFirst(4) }
        let labels = s.split(separator: ".", omittingEmptySubsequences: false)
        guard labels.count >= 2, labels.allSatisfy({ !$0.isEmpty && $0.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" } }),
              labels.last!.count >= 2, labels.last!.allSatisfy(\.isLetter) else { return nil }
        return s
    }

    /// Icônes déclarées par `<link rel="apple-touch-icon">` puis `<link rel="icon">`, des plus grandes aux plus petites.
    static func iconLinks(html: String, base: URL) -> [URL] {
        let tagPattern = try! NSRegularExpression(pattern: #"<link\b[^>]*>"#, options: [.caseInsensitive])
        let attrPattern = try! NSRegularExpression(pattern: #"([a-zA-Z-]+)\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s>]+))"#)
        let ns = html as NSString
        var found: [(url: URL, apple: Bool, size: Int)] = []
        for tag in tagPattern.matches(in: html, range: NSRange(location: 0, length: ns.length)) {
            let text = ns.substring(with: tag.range) as NSString
            var attrs: [String: String] = [:]
            for m in attrPattern.matches(in: text as String, range: NSRange(location: 0, length: text.length)) {
                let name = text.substring(with: m.range(at: 1)).lowercased()
                let value = (2...4).compactMap { i -> String? in
                    let r = m.range(at: i); return r.location == NSNotFound ? nil : text.substring(with: r)
                }.first ?? ""
                attrs[name] = value
            }
            attrs = attrs.mapValues(decodeEntities)
            let rels = (attrs["rel"] ?? "").lowercased().split(separator: " ").map(String.init)
            let apple = rels.contains { $0.hasPrefix("apple-touch-icon") }
            guard apple || rels.contains("icon"), let href = attrs["href"], !href.isEmpty,
                  let url = URL(string: href.trimmingCharacters(in: .whitespaces), relativeTo: base)?.absoluteURL,
                  url.scheme == "https" || url.scheme == "http" else { continue }
            let size = (attrs["sizes"] ?? "").lowercased().split(separator: "x").first.flatMap { Int($0) } ?? (apple ? 180 : 16)
            found.append((url, apple, size))
        }
        return found.enumerated()
            .sorted { a, b in
                if a.element.apple != b.element.apple { return a.element.apple }
                if a.element.size != b.element.size { return a.element.size > b.element.size }
                return a.offset < b.offset
            }
            .map(\.element.url)
    }

    /// Entités HTML d'un attribut (« &amp; » dans les adresses d'icônes : sans décodage, le serveur répond 404).
    static func decodeEntities(_ s: String) -> String {
        guard s.contains("&") else { return s }
        var out = s
        for (entity, char) in [("&quot;", "\""), ("&#34;", "\""), ("&#39;", "'"), ("&apos;", "'"), ("&lt;", "<"), ("&gt;", ">"),
                               ("&#38;", "&"), ("&#x26;", "&"), ("&amp;", "&")] {
            out = out.replacingOccurrences(of: entity, with: char, options: .caseInsensitive)
        }
        return out
    }

    /// Vrai si l'image n'a rien à montrer : entièrement transparente ou d'une seule couleur (favicon blanc, carré vide).
    static func isBlank(_ data: Data) -> Bool {
        guard let rep = NSBitmapImageRep(data: data)?.converting(to: .deviceRGB, renderingIntent: .default) else { return true }
        var first: (Int, Int, Int)?
        for y in stride(from: 0, to: rep.pixelsHigh, by: 2) {
            for x in stride(from: 0, to: rep.pixelsWide, by: 2) {
                guard let c = rep.colorAt(x: x, y: y), c.alphaComponent > 0.1 else { continue }
                let v = (Int(c.redComponent * 255), Int(c.greenComponent * 255), Int(c.blueComponent * 255))
                guard let f = first else { first = v; continue }
                if abs(v.0 - f.0) > 12 || abs(v.1 - f.1) > 12 || abs(v.2 - f.2) > 12 { return false }
            }
        }
        return true
    }

    /// Plus grande dimension en pixels d'une image lisible ; nil sinon.
    static func sourcePixels(_ data: Data) -> Int? {
        guard let image = NSImage(data: data), image.isValid else { return nil }
        let px = image.representations.map { max($0.pixelsWide, $0.pixelsHigh) }.max() ?? 0
        return px > 0 ? px : Int(max(image.size.width, image.size.height))
    }

    /// Vignette du logo du site `domain` ; nil si rien d'utilisable. `fetch` lit une adresse (réseau ou faux réseau).
    static func find(domain: String, maxRequests: Int = 16, fetch: (URL) async throws -> Data) async -> Data? {
        var tried = Set<String>()
        var requests = 0
        var fallback: Data?
        func get(_ url: URL) async -> Data? {
            guard requests < maxRequests, tried.insert(url.absoluteString).inserted else { return nil }
            requests += 1
            return try? await fetch(url)
        }
        for host in ["www." + domain, domain] {
            guard let root = URL(string: "https://\(host)/") else { continue }
            var candidates: [URL] = []
            if let page = await get(root), let html = String(data: page, encoding: .utf8) ?? String(data: page, encoding: .isoLatin1) {
                candidates += iconLinks(html: html, base: root)
            }
            candidates += ["apple-touch-icon.png", "apple-touch-icon-precomposed.png", "favicon.ico"]
                .compactMap { URL(string: $0, relativeTo: root)?.absoluteURL }
            for url in candidates {
                guard let data = await get(url), let px = sourcePixels(data), let thumb = AccountIcon.thumbnail(from: data),
                      !isBlank(thumb) else { continue }
                if px >= 32 { return thumb }
                if fallback == nil { fallback = thumb }
            }
        }
        return fallback
    }

    /// Lecture réseau réelle : HTTPS, délai court, réponse 200 uniquement, 5 Mo au plus.
    static func fetchFromNetwork(_ url: URL) async throws -> Data {
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
        request.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko)", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200, data.count < 5_000_000 else { throw URLError(.badServerResponse) }
        return data
    }
}

/// Banques courantes (Belgique, France, néobanques) et leur site, pour proposer le logo d'après le nom du compte.
enum BankDirectory {
    struct Bank: Identifiable, Equatable {
        var name: String
        var domain: String
        /// Mots ou expressions reconnus dans le nom d'un compte (sans casse ni accents).
        var keywords: [String]
        var country: String
        var id: String { domain }
    }

    static let banks: [Bank] = [
        .init(name: "KBC", domain: "kbc.be", keywords: ["kbc"], country: "Belgique"),
        .init(name: "CBC", domain: "cbc.be", keywords: ["cbc"], country: "Belgique"),
        .init(name: "Belfius", domain: "belfius.be", keywords: ["belfius"], country: "Belgique"),
        .init(name: "BNP Paribas Fortis", domain: "bnpparibasfortis.be", keywords: ["fortis", "bnp"], country: "Belgique"),
        .init(name: "Fintro", domain: "fintro.be", keywords: ["fintro"], country: "Belgique"),
        .init(name: "Hello bank!", domain: "hellobank.be", keywords: ["hello bank", "hellobank"], country: "Belgique"),
        .init(name: "ING Belgique", domain: "ing.be", keywords: ["ing"], country: "Belgique"),
        .init(name: "Argenta", domain: "argenta.be", keywords: ["argenta"], country: "Belgique"),
        .init(name: "Crelan", domain: "crelan.be", keywords: ["crelan", "axa"], country: "Belgique"),
        .init(name: "Beobank", domain: "beobank.be", keywords: ["beobank"], country: "Belgique"),
        .init(name: "Keytrade Bank", domain: "keytradebank.be", keywords: ["keytrade"], country: "Belgique"),
        .init(name: "bpost banque", domain: "bpostbank.be", keywords: ["bpost"], country: "Belgique"),
        .init(name: "Triodos", domain: "triodos.be", keywords: ["triodos"], country: "Belgique"),
        .init(name: "vdk bank", domain: "vdk.be", keywords: ["vdk"], country: "Belgique"),
        .init(name: "Nagelmackers", domain: "nagelmackers.be", keywords: ["nagelmackers"], country: "Belgique"),
        .init(name: "Europabank", domain: "europabank.be", keywords: ["europabank"], country: "Belgique"),
        .init(name: "MeDirect", domain: "medirect.be", keywords: ["medirect"], country: "Belgique"),
        .init(name: "Aion", domain: "aion.be", keywords: ["aion"], country: "Belgique"),
        .init(name: "Crédit Agricole", domain: "credit-agricole.fr", keywords: ["credit agricole"], country: "France"),
        .init(name: "BNP Paribas (France)", domain: "mabanque.bnpparibas", keywords: ["bnp paribas france"], country: "France"),
        .init(name: "Société Générale", domain: "particuliers.sg.fr", keywords: ["societe generale"], country: "France"),
        .init(name: "LCL", domain: "lcl.fr", keywords: ["lcl"], country: "France"),
        .init(name: "Caisse d'Épargne", domain: "caisse-epargne.fr", keywords: ["caisse d epargne", "caisse epargne"], country: "France"),
        .init(name: "Banque Populaire", domain: "banquepopulaire.fr", keywords: ["banque populaire"], country: "France"),
        .init(name: "Crédit Mutuel", domain: "creditmutuel.fr", keywords: ["credit mutuel"], country: "France"),
        .init(name: "CIC", domain: "cic.fr", keywords: ["cic"], country: "France"),
        .init(name: "La Banque Postale", domain: "labanquepostale.fr", keywords: ["banque postale"], country: "France"),
        .init(name: "BoursoBank", domain: "boursobank.com", keywords: ["bourso", "boursobank", "boursorama"], country: "France"),
        .init(name: "Fortuneo", domain: "fortuneo.fr", keywords: ["fortuneo"], country: "France"),
        .init(name: "Revolut", domain: "revolut.com", keywords: ["revolut"], country: "En ligne"),
        .init(name: "N26", domain: "n26.com", keywords: ["n26"], country: "En ligne"),
        .init(name: "Wise", domain: "wise.com", keywords: ["wise"], country: "En ligne"),
        .init(name: "bunq", domain: "bunq.com", keywords: ["bunq"], country: "En ligne"),
        .init(name: "PayPal", domain: "paypal.com", keywords: ["paypal"], country: "En ligne"),
    ]

    /// Première banque dont un mot-clé apparaît en mots entiers dans le nom du compte.
    static func match(accountName: String) -> Bank? {
        let name = " " + ImportPipeline.normalize(accountName) + " "
        return banks.first { bank in
            bank.keywords.contains { name.contains(" " + ImportPipeline.normalize($0) + " ") }
        }
    }
}
