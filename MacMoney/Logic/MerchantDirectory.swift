import Foundation

/// Enseignes courantes (Belgique surtout) et leur site, pour trouver le logo d'un bénéficiaire d'après son libellé.
/// Seuls ces sites sont interrogés : jamais un libellé ni un nom de personne.
enum MerchantDirectory {
    struct Merchant: Identifiable, Equatable, Hashable {
        var name: String
        var domain: String
        /// Mots ou expressions reconnus en mots entiers dans le libellé (sans casse ni accents) ; le premier sert de
        /// mot repère.
        var keywords: [String]
        var id: String { domain }
    }

    static let merchants: [Merchant] = [
        // Supermarchés
        .init(name: "Delhaize", domain: "delhaize.be", keywords: ["delhaize"]),
        .init(name: "Aldi", domain: "aldi.be", keywords: ["aldi"]),
        .init(name: "Lidl", domain: "lidl.be", keywords: ["lidl"]),
        .init(name: "Colruyt", domain: "colruyt.be", keywords: ["colruyt"]),
        .init(name: "Carrefour", domain: "carrefour.eu", keywords: ["carrefour"]),
        .init(name: "Intermarché", domain: "intermarche.be", keywords: ["intermarche"]),
        .init(name: "Spar", domain: "spar.be", keywords: ["spar"]),
        // Magasins
        .init(name: "Action", domain: "action.com", keywords: ["action"]),
        .init(name: "Kruidvat", domain: "kruidvat.be", keywords: ["kruidvat"]),
        .init(name: "IKEA", domain: "ikea.com", keywords: ["ikea"]),
        .init(name: "Decathlon", domain: "decathlon.be", keywords: ["decathlon"]),
        .init(name: "MediaMarkt", domain: "mediamarkt.be", keywords: ["mediamarkt", "media markt"]),
        .init(name: "Fnac", domain: "fnac.be", keywords: ["fnac"]),
        .init(name: "Vanden Borre", domain: "vandenborre.be", keywords: ["vanden borre", "vandenborre"]),
        .init(name: "Brico", domain: "brico.be", keywords: ["brico", "brico plan it"]),
        .init(name: "Hubo", domain: "hubo.be", keywords: ["hubo"]),
        .init(name: "HEMA", domain: "hema.be", keywords: ["hema"]),
        .init(name: "Zeeman", domain: "zeeman.com", keywords: ["zeeman"]),
        .init(name: "Primark", domain: "primark.com", keywords: ["primark"]),
        .init(name: "Zara", domain: "zara.com", keywords: ["zara"]),
        .init(name: "H&M", domain: "hm.com", keywords: ["h m", "hennes mauritz"]),
        // En ligne
        .init(name: "Amazon", domain: "amazon.fr", keywords: ["amazon", "amzn"]),
        .init(name: "Apple", domain: "apple.com", keywords: ["apple"]),
        .init(name: "Google", domain: "google.com", keywords: ["google"]),
        .init(name: "Netflix", domain: "netflix.com", keywords: ["netflix"]),
        .init(name: "Spotify", domain: "spotify.com", keywords: ["spotify"]),
        .init(name: "Disney+", domain: "disneyplus.com", keywords: ["disney"]),
        .init(name: "Bol.com", domain: "bol.com", keywords: ["bol com"]),
        .init(name: "Zalando", domain: "zalando.be", keywords: ["zalando"]),
        .init(name: "PayPal", domain: "paypal.com", keywords: ["paypal"]),
        .init(name: "Uber", domain: "uber.com", keywords: ["uber"]),
        .init(name: "Booking.com", domain: "booking.com", keywords: ["booking com", "booking"]),
        .init(name: "Airbnb", domain: "airbnb.com", keywords: ["airbnb"]),
        // Voyage et transports
        .init(name: "SNCB", domain: "belgiantrain.be", keywords: ["sncb", "nmbs"]),
        .init(name: "STIB", domain: "stib-mivb.be", keywords: ["stib", "mivb"]),
        .init(name: "TEC", domain: "letec.be", keywords: ["tec"]),
        .init(name: "De Lijn", domain: "delijn.be", keywords: ["de lijn"]),
        .init(name: "Ryanair", domain: "ryanair.com", keywords: ["ryanair"]),
        .init(name: "Brussels Airlines", domain: "brusselsairlines.com", keywords: ["brussels airlines"]),
        // Télécoms et énergie
        .init(name: "Proximus", domain: "proximus.be", keywords: ["proximus"]),
        .init(name: "Orange", domain: "orange.be", keywords: ["orange belgium", "orange"]),
        .init(name: "Telenet", domain: "telenet.be", keywords: ["telenet"]),
        .init(name: "VOO", domain: "voo.be", keywords: ["voo"]),
        .init(name: "Engie", domain: "engie.be", keywords: ["engie"]),
        .init(name: "Luminus", domain: "luminus.be", keywords: ["luminus"]),
        // Carburant
        .init(name: "TotalEnergies", domain: "totalenergies.be", keywords: ["totalenergies", "total energies"]),
        .init(name: "Q8", domain: "q8.be", keywords: ["q8"]),
        .init(name: "Shell", domain: "shell.be", keywords: ["shell"]),
        .init(name: "Esso", domain: "esso.be", keywords: ["esso"]),
        .init(name: "Texaco", domain: "texaco.be", keywords: ["texaco"]),
        .init(name: "DATS 24", domain: "dats24.be", keywords: ["dats 24", "dats24"]),
        // Restauration
        .init(name: "McDonald's", domain: "mcdonalds.be", keywords: ["mcdonald", "mcdonalds", "mc donald", "mc donalds"]),
        .init(name: "Quick", domain: "quick.be", keywords: ["quick"]),
        .init(name: "Burger King", domain: "burgerking.be", keywords: ["burger king"]),
        .init(name: "Starbucks", domain: "starbucks.com", keywords: ["starbucks"]),
        .init(name: "Exki", domain: "exki.com", keywords: ["exki"]),
        .init(name: "Pizza Hut", domain: "pizzahut.be", keywords: ["pizza hut"]),
        // Divers
        .init(name: "bpost", domain: "bpost.be", keywords: ["bpost"]),
        .init(name: "Loterie Nationale", domain: "loterie-nationale.be", keywords: ["loterie nationale"]),
        .init(name: "Ethias", domain: "ethias.be", keywords: ["ethias"]),
        .init(name: "AG Insurance", domain: "aginsurance.be", keywords: ["ag insurance"]),
    ]

    /// Première enseigne dont un mot-clé apparaît en mots entiers dans le libellé.
    static func match(payee: String) -> Merchant? {
        let text = " " + ImportPipeline.normalize(payee) + " "
        guard text.count > 2 else { return nil }
        return merchants.first { m in m.keywords.contains { text.contains(" " + ImportPipeline.normalize($0) + " ") } }
    }
}
