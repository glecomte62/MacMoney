import Foundation

/// Chaîne d'import commune (relevés et banque) : lignes déjà connues, rapprochement proposé, doublons
/// probables, règles. Fonctions pures, sans base de données.
enum ImportPipeline {
    /// Opération du registre, vue par la chaîne.
    struct Existing: Equatable {
        var uid: UUID
        var date: Date
        var amountCents: Int
        var payee: String
        var sourceID: String?
        /// Non pointée (ni pointée ni rapprochée).
        var isUncleared: Bool
        /// Échéance pas encore validée (candidate au rapprochement proposé, jamais reconnue seule).
        var isPlanned = false
    }

    /// Opération déjà au registre (reprise d'iCompta, saisie pointée) reconnue pour une ligne de la banque : elle
    /// reçoit l'empreinte de la ligne.
    struct Link: Equatable {
        var fingerprint: String
        var uid: UUID
    }

    struct RuleData: Equatable {
        var pattern: String
        var renameTo: String
        var categoryText: String
    }

    struct Proposal: Equatable {
        var line: ImportLine
        var fingerprint: String
        var payee: String
        var categoryText: String
        var duplicateUID: UUID?
        var matchUID: UUID?
    }

    struct Result: Equatable {
        var proposals: [Proposal]
        var alreadyKnown: Int
        var links: [Link] = []
    }

    /// Empreinte posée par un import de relevé ou la banque (« ref:… » ou « AAAA-MM-JJ|montant|… ») ; un autre
    /// identifiant d'origine (iCompta) ne relie pas l'opération à la banque.
    static func isBankFingerprint(_ s: String?) -> Bool {
        guard let s else { return false }
        if s.hasPrefix("ref:") { return true }
        return s.range(of: #"^\d{4}-\d{2}-\d{2}\|-?\d+\|"#, options: .regularExpression) != nil
    }

    /// Empreinte d'une opération « en cours » : provisoire, remplacée par celle de l'opération comptabilisée.
    static let pendingPrefix = "pdng|"

    static func isInProgressFingerprint(_ s: String?) -> Bool { s?.hasPrefix(pendingPrefix) ?? false }

    /// Écart maximal entre la date du registre et celle de la banque pour reconnaître une opération déjà saisie.
    static let recognitionDays = 3

    /// Opération pointée du registre, pas encore reliée à la banque, de même montant à quelques jours près
    /// (la plus proche ; à égalité, celle dont le bénéficiaire ressemble).
    static func recognized(date: Date, amountCents: Int, payees: [String], existing: [Existing], used: Set<UUID>) -> Existing? {
        existing
            .filter { !$0.isUncleared && !$0.isPlanned && !isBankFingerprint($0.sourceID) && $0.amountCents == amountCents
                && days($0.date, date) <= (isInProgressFingerprint($0.sourceID) ? 7 : recognitionDays) && !used.contains($0.uid) }
            .min { a, b in
                // D'abord l'opération déjà reliée à la même opération « en cours », puis la plus proche.
                let pa = isInProgressFingerprint(a.sourceID), pb = isInProgressFingerprint(b.sourceID)
                if pa != pb { return pa }
                let da = days(a.date, date), db = days(b.date, date)
                if da != db { return da < db }
                let ca = payees.contains { payeesClose(a.payee, $0) }, cb = payees.contains { payeesClose(b.payee, $0) }
                return ca && !cb
            }
    }

    /// Fenêtre des « opérations récentes similaires » montrées sous un doublon probable : jours avant / après la ligne.
    static let similarDaysBefore = 60
    static let similarDaysAfter = 7
    static let similarLimit = 8

    /// Opérations du registre qui ressemblent à une ligne reçue : même montant ou bénéficiaire proche, dans les
    /// 60 jours qui précèdent (7 jours après) ; échéances exclues. Les plus récentes d'abord ; `keep` (le doublon
    /// détecté) est toujours gardé, même hors fenêtre ou au-delà de la limite.
    static func similarRecent(date: Date, amountCents: Int, payees: [String], existing: [Existing],
                              keep: UUID? = nil, limit: Int = similarLimit) -> [Existing] {
        let day = Day.normalize(date)
        let candidates = existing.filter { e in
            if e.uid == keep { return true }
            guard !e.isPlanned else { return false }
            let offset = Day.calendar.dateComponents([.day], from: day, to: Day.normalize(e.date)).day ?? .max
            guard offset >= -similarDaysBefore, offset <= similarDaysAfter else { return false }
            return e.amountCents == amountCents || payees.contains { payeesClose(e.payee, $0) }
        }
        .sorted { ($0.date, $0.uid.uuidString) > ($1.date, $1.uid.uuidString) }
        var result = Array(candidates.prefix(limit))
        if let keep, !result.contains(where: { $0.uid == keep }), let k = candidates.first(where: { $0.uid == keep }) {
            result.removeLast()
            result.append(k)
            result.sort { ($0.date, $0.uid.uuidString) > ($1.date, $1.uid.uuidString) }
        }
        return result
    }

    /// Sans casse ni accents ; ponctuation remplacée par des espaces.
    static func normalize(_ s: String) -> String {
        let folded = s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "fr_FR"))
        let cleaned = String(folded.map { $0.isLetter || $0.isNumber ? $0 : " " })
        return cleaned.split(separator: " ").joined(separator: " ")
    }

    static func fingerprints(_ lines: [ImportLine]) -> [String] {
        var seen: [String: Int] = [:]
        return lines.map { l in
            if !l.isPending, let ref = l.reference?.trimmingCharacters(in: .whitespaces), !ref.isEmpty { return "ref:" + ref }
            let c = Day.calendar.dateComponents([.year, .month, .day], from: l.date)
            let base = (l.isPending ? pendingPrefix : "") + String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
                + "|\(l.amountCents)|" + normalize(l.payee)
            seen[base, default: 0] += 1
            return base + "#\(seen[base]!)"
        }
    }

    /// Mots trop courants en tête des libellés bancaires pour identifier un bénéficiaire.
    private static let genericWords: Set<String> = [
        "paiement", "virement", "achat", "retrait", "domiciliation", "carte", "bancontact", "maestro", "visa", "mastercard",
        "payment", "betaling", "overschrijving", "aankoop", "par", "de", "du", "la", "le", "en", "sepa", "europeen",
    ]

    static func payeesClose(_ a: String, _ b: String) -> Bool {
        let x = normalize(a), y = normalize(b)
        guard !x.isEmpty, !y.isEmpty else { return false }
        if x == y { return true }
        func significant(_ s: String) -> [String] {
            s.split(separator: " ").map(String.init).filter { $0.count >= 3 && !genericWords.contains($0) && !$0.allSatisfy(\.isNumber) }
        }
        let sx = significant(x), sy = significant(y)
        guard let fx = sx.first, let fy = sy.first else { return false }
        if fx == fy { return true }
        let short = sx.count <= sy.count ? sx : sy, long = sx.count <= sy.count ? sy : sx
        return !short.isEmpty && short.allSatisfy(long.contains)
    }

    static func applyRules(_ line: ImportLine, rules: [RuleData], lastCategory: (String) -> String?) -> (payee: String, categoryText: String) {
        let text = normalize(line.payee + " " + line.memo)
        for rule in rules {
            let pattern = normalize(rule.pattern)
            guard !pattern.isEmpty, text.contains(pattern) else { continue }
            let rename = rule.renameTo.trimmingCharacters(in: .whitespaces)
            let payee = rename.isEmpty ? line.payee : rename
            let category = rule.categoryText.trimmingCharacters(in: .whitespaces)
            return (payee, category.isEmpty ? (lastCategory(payee) ?? "") : category)
        }
        return (line.payee, lastCategory(line.payee) ?? "")
    }

    private static func days(_ a: Date, _ b: Date) -> Int {
        abs(Day.calendar.dateComponents([.day], from: Day.normalize(a), to: Day.normalize(b)).day ?? .max)
    }

    static func run(_ lines: [ImportLine], existing: [Existing], knownFingerprints: Set<String>, rules: [RuleData],
                    lastCategory: (String) -> String?) -> Result {
        let knownSources = Set(existing.compactMap(\.sourceID))
        var usedMatch = Set<UUID>(), usedDuplicate = Set<UUID>()
        var proposals: [Proposal] = []
        var links: [Link] = []
        var alreadyKnown = 0
        for (line, fp) in zip(lines, fingerprints(lines)) {
            if knownFingerprints.contains(fp) || knownSources.contains(fp) { alreadyKnown += 1; continue }
            let (payee, category) = applyRules(line, rules: rules, lastCategory: lastCategory)
            let match = existing
                .filter { $0.isUncleared && !isBankFingerprint($0.sourceID) && $0.amountCents == line.amountCents
                    && days($0.date, line.date) <= 5 && !usedMatch.contains($0.uid) }
                .min { days($0.date, line.date) < days($1.date, line.date) }
            if match == nil, let twin = recognized(date: line.date, amountCents: line.amountCents, payees: [line.payee, payee],
                                                   existing: existing, used: usedMatch) {
                usedMatch.insert(twin.uid)
                links.append(Link(fingerprint: fp, uid: twin.uid))
                continue
            }
            var duplicate: Existing?
            if match == nil {
                duplicate = existing
                    .filter { $0.amountCents == line.amountCents && days($0.date, line.date) <= 2 && !usedDuplicate.contains($0.uid)
                        && (payeesClose($0.payee, line.payee) || payeesClose($0.payee, payee)) }
                    .min { days($0.date, line.date) < days($1.date, line.date) }
            }
            if let match { usedMatch.insert(match.uid) }
            if let duplicate { usedDuplicate.insert(duplicate.uid) }
            proposals.append(Proposal(line: line, fingerprint: fp, payee: payee, categoryText: category,
                                      duplicateUID: duplicate?.uid, matchUID: match?.uid))
        }
        return Result(proposals: proposals, alreadyKnown: alreadyKnown, links: links)
    }
}
