import Foundation

/// Icône d'une catégorie déduite de son nom (mots-clés français, mot entier, sans accents ni casse).
enum CategoryIcons {
    /// Étiquette neutre quand rien ne correspond (ni nom, ni parent).
    static let neutral = "tag.fill"

    /// Mot-clé (ou expression de plusieurs mots) → symbole SF. L'ordre est la priorité : le premier mot-clé
    /// présent dans le nom gagne. Du plus précis au plus général.
    static let keywords: [(String, String)] = [
        // Revenus, épargne
        ("salaire", "banknote.fill"), ("paie", "banknote.fill"), ("pension", "banknote.fill"),
        ("retraite", "banknote.fill"), ("allocation", "banknote.fill"), ("prime", "star.fill"),
        ("revenu", "arrow.down.circle.fill"), ("remboursement", "arrow.uturn.backward.circle.fill"),
        ("dividende", "chart.line.uptrend.xyaxis"), ("interet", "percent"), ("agios", "percent"),
        ("epargne", "chart.line.uptrend.xyaxis"), ("placement", "chart.line.uptrend.xyaxis"),
        ("bourse", "chart.line.uptrend.xyaxis"),
        // Impôts
        ("impot", "building.columns.fill"), ("taxe", "building.columns.fill"), ("csg", "building.columns.fill"),
        ("amende", "exclamationmark.triangle.fill"),
        // Alimentation
        ("supermarche", "cart.fill"), ("course", "cart.fill"), ("alimentation", "cart.fill"),
        ("nourriture", "cart.fill"), ("epicerie", "basket.fill"), ("boulangerie", "basket.fill"),
        ("marche", "basket.fill"), ("restaurant", "fork.knife"), ("resto", "fork.knife"),
        ("cantine", "fork.knife"), ("repas", "fork.knife"), ("cafe", "cup.and.saucer.fill"),
        ("bar", "wineglass.fill"), ("vin", "wineglass.fill"), ("fast food", "takeoutbag.and.cup.and.straw.fill"),
        ("livraison", "takeoutbag.and.cup.and.straw.fill"),
        // Transports
        ("carburant", "fuelpump.fill"), ("essence", "fuelpump.fill"), ("gasoil", "fuelpump.fill"),
        ("gazole", "fuelpump.fill"), ("diesel", "fuelpump.fill"), ("recharge", "ev.charger.fill"),
        ("peage", "road.lanes"), ("autoroute", "road.lanes"), ("parking", "parkingsign.circle.fill"),
        ("stationnement", "parkingsign.circle.fill"), ("train", "tram.fill"), ("sncf", "tram.fill"),
        ("metro", "tram.fill"), ("tram", "tram.fill"), ("bus", "bus.fill"), ("taxi", "car.fill"),
        ("velo", "bicycle"), ("ulm", "airplane"), ("aviation", "airplane"), ("avion", "airplane"),
        ("aeroclub", "airplane"), ("vol", "airplane.departure"), ("bateau", "sailboat.fill"),
        ("ferry", "ferry.fill"), ("entretien", "wrench.and.screwdriver.fill"),
        ("reparation", "wrench.and.screwdriver.fill"), ("garage", "wrench.and.screwdriver.fill"),
        ("pneu", "tirepressure"), ("controle technique", "checkmark.seal.fill"),
        // Logement, énergie, communications
        ("loyer", "key.fill"), ("electricite", "bolt.fill"), ("edf", "bolt.fill"), ("gaz", "flame.fill"),
        ("fioul", "flame.fill"), ("chauffage", "heater.vertical.fill"), ("eau", "drop.fill"),
        ("internet", "wifi"), ("telephone", "phone.fill"), ("mobile", "iphone"), ("portable", "iphone"),
        ("streaming", "play.rectangle.fill"), ("abonnement", "repeat.circle.fill"),
        // Santé, soins
        ("pharmacie", "pills.fill"), ("medicament", "pills.fill"), ("medecin", "stethoscope"),
        ("docteur", "stethoscope"), ("dentiste", "cross.case.fill"), ("hopital", "cross.fill"),
        ("mutuelle", "cross.case.fill"), ("opticien", "eyeglasses"), ("lunette", "eyeglasses"),
        ("kine", "bandage.fill"), ("sante", "cross.case.fill"), ("coiffeur", "scissors"),
        ("beaute", "sparkles"), ("hygiene", "shower.fill"),
        // Banque
        ("frais bancaire", "building.columns"), ("cotisation", "creditcard.fill"), ("carte", "creditcard.fill"),
        ("retrait", "banknote"), ("espece", "banknote"), ("virement", "arrow.left.arrow.right"),
        ("pret", "building.columns"), ("credit", "building.columns"), ("banque", "building.columns"),
        // Loisirs
        ("cinema", "film.fill"), ("film", "film.fill"), ("musique", "music.note"), ("concert", "music.note"),
        ("spectacle", "theatermasks.fill"), ("theatre", "theatermasks.fill"), ("livre", "book.fill"),
        ("librairie", "books.vertical.fill"), ("journal", "newspaper.fill"), ("presse", "newspaper.fill"),
        ("magazine", "magazine.fill"), ("jeu", "gamecontroller.fill"), ("fitness", "dumbbell.fill"),
        ("musculation", "dumbbell.fill"), ("piscine", "figure.pool.swim"), ("tennis", "tennis.racket"),
        ("golf", "figure.golf"), ("ski", "figure.skiing.downhill"), ("randonnee", "figure.hiking"),
        ("sport", "sportscourt.fill"), ("photo", "camera.fill"), ("sortie", "ticket.fill"),
        ("billet", "ticket.fill"), ("loisir", "gamecontroller.fill"),
        // Voyages
        ("hotel", "bed.double.fill"), ("hebergement", "bed.double.fill"), ("camping", "tent.fill"),
        ("voyage", "suitcase.fill"), ("sejour", "suitcase.fill"), ("vacance", "beach.umbrella.fill"),
        // Achats, maison
        ("vetement", "tshirt.fill"), ("habillement", "tshirt.fill"), ("chaussure", "shoe.fill"),
        ("bijou", "sparkles"), ("cadeau", "gift.fill"), ("don", "heart.fill"), ("association", "heart.fill"),
        ("informatique", "desktopcomputer"), ("ordinateur", "laptopcomputer"),
        ("electromenager", "washer.fill"), ("meuble", "sofa.fill"), ("ameublement", "sofa.fill"),
        ("decoration", "lamp.desk.fill"), ("bricolage", "hammer.fill"), ("travaux", "hammer.fill"),
        ("jardin", "leaf.fill"), ("jardinage", "leaf.fill"),
        // Famille
        ("bebe", "stroller.fill"), ("creche", "stroller.fill"), ("enfant", "figure.and.child.holdinghands"),
        ("garde", "figure.and.child.holdinghands"), ("ecole", "graduationcap.fill"),
        ("scolarite", "graduationcap.fill"), ("etude", "graduationcap.fill"), ("formation", "graduationcap.fill"),
        ("jouet", "teddybear.fill"), ("veterinaire", "pawprint.fill"), ("chien", "dog.fill"),
        ("chat", "cat.fill"), ("animal", "pawprint.fill"), ("animaux", "pawprint.fill"),
        // Travail, administratif
        ("travail", "briefcase.fill"), ("professionnel", "briefcase.fill"), ("bureau", "briefcase.fill"),
        ("poste", "envelope.fill"), ("courrier", "envelope.fill"), ("administratif", "doc.text.fill"),
        ("avocat", "scalemass.fill"), ("notaire", "signature"),
        // Mots généraux (en dernier)
        ("assurance", "shield.lefthalf.filled"), ("frais", "creditcard.fill"), ("voiture", "car.fill"),
        ("auto", "car.fill"), ("vehicule", "car.fill"), ("transport", "bus.fill"),
        ("logement", "house.fill"), ("habitation", "house.fill"), ("maison", "house.fill"),
        ("menage", "house.fill"), ("divers", "square.grid.2x2.fill"), ("autre", "square.grid.2x2.fill"),
    ]

    private static let table: [([String], String)] = keywords.map { (words($0.0), $0.1) }

    /// Mots sans accents ni majuscules ; `s` / `x` final retiré au-delà de trois lettres.
    static func words(_ text: String) -> [String] {
        CategoryPath.key(text).lowercased()
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
            .map { stem(String($0)) }
    }

    static func stem(_ word: String) -> String {
        word.count > 3 && (word.hasSuffix("s") || word.hasSuffix("x")) ? String(word.dropLast()) : word
    }

    /// Symbole du premier mot-clé de la table présent (mots consécutifs) dans le nom ; nil sinon.
    static func symbol(forName name: String) -> String? {
        let ws = words(name)
        guard !ws.isEmpty else { return nil }
        for (phrase, symbol) in table where contains(ws, phrase) { return symbol }
        return nil
    }

    private static func contains(_ ws: [String], _ phrase: [String]) -> Bool {
        guard !phrase.isEmpty, phrase.count <= ws.count else { return false }
        for start in 0...(ws.count - phrase.count) where Array(ws[start..<start + phrase.count]) == phrase { return true }
        return false
    }
}
