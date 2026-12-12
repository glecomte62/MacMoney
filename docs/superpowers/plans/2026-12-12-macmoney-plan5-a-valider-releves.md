# Mac Money 2026 — Plan 5 : boîte « À valider », règles et relevés CSV — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal :** importer un relevé bancaire CSV dans une boîte « À valider » par compte, avec la chaîne d'import commune (doublons, règles, rapprochement proposé), les actions Valider / Rapprocher / Ignorer / Tout valider, un écran Règles, et un badge dans la barre latérale. Première moitié du « plan 2 » de la spec principale ; la synchronisation Enable Banking (plan 6) réutilisera la même chaîne et la même boîte.

**Architecture :** logique pure testée (`Logic/CSVText.swift`, `Logic/StatementProfile.swift`, `Logic/ImportPipeline.swift`) ; deux modèles (`PendingTransaction`, `ImportRule`) ; un service `Services/ImportInbox.swift` (mise en boîte, validation via `RegisterEntry` + `TransactionStore`, rapprochement, ignorer, application d'une règle) ; vues `Views/Inbox/` (section du registre, feuille d'import de relevé) et `Views/Rules/` (écran et éditeur).

**Tech Stack :** Swift 5, SwiftUI, SwiftData, XCTest, XcodeGen. macOS 27, Xcode 27.2.

**Spec :** `docs/superpowers/specs/2026-12-12-macmoney-design.md`, sections « Relevés en fichier », « Chaîne d'import commune », « Boîte À valider ».

**Choix précisés :**
- Empreinte d'une ligne : `ref:<référence>` si le relevé fournit une référence, sinon `aaaa-mm-jj|montant|libellé normalisé#n` (n = rang parmi les lignes identiques du même fichier) : réimporter un relevé qui chevauche le précédent n'ajoute rien. Une ligne validée ou rapprochée laisse son empreinte dans `Transaction.sourceID` ; une ligne ignorée reste en base (état « ignorée »).
- Rapprochement proposé : opération du registre **non pointée et saisie à la main** (sans `sourceID`), même montant, ±5 jours ; une saisie ne sert qu'une ligne. Sinon, doublon probable : même montant, ±2 jours, bénéficiaires proches (l'un contient l'autre, ou même premier mot significatif — « paiement », « virement », « carte »… ne comptent pas).
- Règles : la première règle active (dans l'ordre) dont le motif est contenu dans « libellé + communication » (sans casse ni accents) renomme le bénéficiaire et propose la catégorie ; sinon, catégorie la plus récente du bénéficiaire. Enregistrer une règle l'applique aux lignes en attente qui lui correspondent.
- « Tout valider » ne traite que les lignes sans doublon probable ni rapprochement proposé (ces deux cas demandent un choix).
- Une ligne validée entre au registre **pointée**. Catégorie « [Compte] » : virement (comme dans la fiche).
- Profil de colonnes deviné d'après les titres (français, néerlandais, anglais) ou, sans titres, d'après les valeurs ; modifiable dans la feuille ; mémorisé par compte (`UserDefaults`). Texte en UTF-8, sinon Windows-1252. Les relevés JSON de la spec sont reportés (pas de format bancaire belge courant en JSON).
- Sauvegarde automatique de la base avant chaque import de relevé.

---

## Règles constantes (à respecter à chaque tâche)

- Dépôt (chemin iCloud, toujours entre guillemets) : `"/Users/guillaumelecomte/Library/Mobile Documents/com~apple~CloudDocs/Documents/XCODE/COMPTES95"`, branche `plan1-socle`.
- Tests : `scripts/test.sh` (affiche `TESTS OK`) ; une classe : `scripts/test.sh -only-testing:MacMoneyTests/NomDeLaClasse`. Délai Bash 600000 ms. Échec sans message : lire le `.xcresult` le plus récent de `~/Library/Developer/Xcode/DerivedData/MacMoney-cli/Logs/Test/` avec `xcrun xcresulttool get test-results tests --path …`.
- TDD : test d'abord, le voir échouer, coder, le voir passer, puis la suite complète.
- Données de test **toujours fictives**. Ne jamais lire, ouvrir ni écrire sous `Documents/COMPTES`. Aucun relevé réel dans le dépôt ni dans les tests.
- Commits en français, terminés par `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`. Jamais de push.
- « unable to type-check this expression in reasonable time » : découper en sous-vues ou fonctions.
- Une action destructrice n'est jamais un bouton mis en avant.

## Fichiers

| Fichier | Rôle |
|---|---|
| `MacMoney/Logic/CSVText.swift` (créé) | décodage, séparateur, découpage CSV |
| `MacMoney/Logic/StatementProfile.swift` (créé) | `ImportLine`, profil de colonnes, devinette, lecture des lignes, dates, mémorisation |
| `MacMoney/Logic/ImportPipeline.swift` (créé) | empreintes, doublons, rapprochement, règles (fonctions pures) |
| `MacMoney/Models/Models.swift` (modifié) | `PendingTransaction`, `ImportRule`, `Account.pendingTransactions`, `pendingCount` |
| `MacMoney/Services/TransactionStore.swift` (modifié) | `create(…, sourceID:)` |
| `MacMoney/Services/ImportInbox.swift` (créé) | mise en boîte, valider, rapprocher, ignorer, tout valider, appliquer une règle, sauvegarde |
| `MacMoney/Views/Register/EntryFields.swift` (modifié) | `CategoryField.excluding` optionnel |
| `MacMoney/Views/Rules/RulesView.swift` (créé) | écran Règles et `RuleEditorSheet` |
| `MacMoney/Views/Inbox/InboxSection.swift` (créé) | section « À valider » du registre |
| `MacMoney/Views/Inbox/StatementImportSheet.swift` (créé) | feuille d'import d'un relevé |
| `MacMoney/Views/MainWindow.swift`, `Views/Sidebar/SidebarView.swift`, `Views/Register/AccountDetailView.swift`, `Views/Import/ImportView.swift` (modifiés) | navigation, badge, section, bouton d'import |
| Tests | `CSVTextTests`, `StatementProfileTests`, `ImportPipelineTests`, `ImportInboxTests`, `ScreenSmokeTests` (ajouts) |

---

### Task 1 : Lecture CSV

**Files :**
- Create : `MacMoney/Logic/CSVText.swift`
- Test : `MacMoneyTests/CSVTextTests.swift`

- [ ] **Step 1 : écrire les tests**

`MacMoneyTests/CSVTextTests.swift` :

```swift
import XCTest
@testable import MacMoney

final class CSVTextTests: XCTestCase {
    func testParseQuotesAndNewlines() {
        let text = "Date;Libellé;Montant\r\n05/12/2026;\"Boulangerie; fictive\";-6,40\r\n\r\n06/12/2026;\"Dit \"\"bonjour\"\"\nsur deux lignes\";12,00\n"
        let rows = CSVText.parse(text, separator: ";")
        XCTAssertEqual(rows.count, 3)
        XCTAssertEqual(rows[0], ["Date", "Libellé", "Montant"])
        XCTAssertEqual(rows[1], ["05/12/2026", "Boulangerie; fictive", "-6,40"])
        XCTAssertEqual(rows[2][1], "Dit \"bonjour\"\nsur deux lignes")
        XCTAssertEqual(rows[2][2], "12,00")
    }

    func testLastLineWithoutNewlineAndSpaces() {
        XCTAssertEqual(CSVText.parse("a ; b\n1 ;2", separator: ";"), [["a", "b"], ["1", "2"]])
    }

    func testGuessSeparator() {
        XCTAssertEqual(CSVText.guessSeparator("a;b;c\n1;2,5;3\n4;5,5;6"), ";")
        XCTAssertEqual(CSVText.guessSeparator("a,b,c\n1,2,3"), ",")
        XCTAssertEqual(CSVText.guessSeparator("a\tb\tc\n1\t2\t3"), "\t")
    }

    func testDecode() {
        XCTAssertEqual(CSVText.decode(Data([0xEF, 0xBB, 0xBF] + Array("Café".utf8))), "Café")
        XCTAssertEqual(CSVText.decode(Data([0x43, 0x61, 0x66, 0xE9])), "Café")   // Windows-1252
    }
}
```

- [ ] **Step 2 : vérifier l'échec**

Run : `scripts/test.sh -only-testing:MacMoneyTests/CSVTextTests` → échec de compilation (`cannot find 'CSVText'`).

- [ ] **Step 3 : implémenter**

`MacMoney/Logic/CSVText.swift` :

```swift
import Foundation

/// Lecture des relevés CSV : décodage du texte, séparateur, lignes et colonnes.
enum CSVText {
    /// UTF-8 (avec ou sans BOM), sinon Windows-1252 (exports bancaires plus anciens).
    static func decode(_ data: Data) -> String? {
        var bytes = data
        if bytes.starts(with: [0xEF, 0xBB, 0xBF]) { bytes = bytes.dropFirst(3) }
        if let s = String(data: bytes, encoding: .utf8) { return s }
        return String(data: bytes, encoding: .windowsCP1252)
    }

    /// « ; », « , » ou tabulation : celui qui donne le plus souvent un même nombre (> 1) de colonnes
    /// sur les premières lignes.
    static func guessSeparator(_ text: String) -> Character {
        let sample = text.split(whereSeparator: \.isNewline).prefix(20).map(String.init)
        var best: (separator: Character, score: Int) = (";", -1)
        for sep in [";", ",", "\t"] as [Character] {
            let counts = sample.map { parse($0, separator: sep).first?.count ?? 0 }.filter { $0 > 1 }
            let score = Dictionary(grouping: counts, by: { $0 }).values.map(\.count).max() ?? 0
            if score > best.score { best = (sep, score) }
        }
        return best.separator
    }

    /// Guillemets doubles (« "" » pour un guillemet), retours à la ligne permis entre guillemets,
    /// lignes vides ignorées, espaces autour des valeurs retirés.
    static func parse(_ text: String, separator: Character) -> [[String]] {
        var rows: [[String]] = []
        var row: [String] = []
        var field = ""
        var quoted = false
        let chars = Array(text)   // « \r\n » est un seul caractère pour Swift
        func endField() { row.append(field.trimmingCharacters(in: .whitespaces)); field = "" }
        func endRow() {
            endField()
            if !(row.count == 1 && row[0].isEmpty) { rows.append(row) }
            row = []
        }
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if quoted {
                if c == "\"" {
                    if i + 1 < chars.count, chars[i + 1] == "\"" { field.append("\""); i += 1 } else { quoted = false }
                } else {
                    field.append(c)
                }
            } else if c == "\"" {
                quoted = true
            } else if c == separator {
                endField()
            } else if c.isNewline {
                endRow()
            } else {
                field.append(c)
            }
            i += 1
        }
        if !field.isEmpty || !row.isEmpty { endRow() }
        return rows
    }
}
```

- [ ] **Step 4 : vérifier le succès**

Run : `scripts/test.sh -only-testing:MacMoneyTests/CSVTextTests` → `TESTS OK`, puis `scripts/test.sh` → `TESTS OK`.

- [ ] **Step 5 : commit**

```bash
git add MacMoney/Logic/CSVText.swift MacMoneyTests/CSVTextTests.swift
git commit -m "Relevés : lecture CSV (encodage, séparateur, guillemets)

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 2 : Profil de colonnes d'un relevé

**Files :**
- Create : `MacMoney/Logic/StatementProfile.swift`
- Test : `MacMoneyTests/StatementProfileTests.swift`

- [ ] **Step 1 : écrire les tests**

`MacMoneyTests/StatementProfileTests.swift` :

```swift
import XCTest
@testable import MacMoney

final class StatementProfileTests: XCTestCase {
    let header = ["Numéro de séquence", "Date d'exécution", "Date valeur", "Montant", "Devise du compte",
                  "Nom de la contrepartie contient", "Contrepartie", "Communication"]

    func testGuessFromHeaders() {
        let p = StatementProfile.guess([header, ["2026-0001", "05/12/2026", "05/12/2026", "-6,40", "EUR",
                                                 "BOULANGERIE FICTIVE", "BE00 0000 0000 0000", "Pain"]], separator: ";")
        XCTAssertTrue(p.hasHeader)
        XCTAssertEqual(p.separator, ";")
        XCTAssertEqual(p.dateColumn, 1)
        XCTAssertEqual(p.amountColumn, 3)
        XCTAssertEqual(p.payeeColumns, [5])
        XCTAssertEqual(p.memoColumns, [7])
        XCTAssertEqual(p.referenceColumn, 0)
    }

    func testGuessDebitCredit() {
        let p = StatementProfile.guess([["Date", "Libellé", "Débit", "Crédit"], ["05/12/2026", "Café fictif", "2,50", ""]], separator: ";")
        XCTAssertNil(p.amountColumn)
        XCTAssertEqual(p.debitColumn, 2)
        XCTAssertEqual(p.creditColumn, 3)
        XCTAssertEqual(p.payeeColumns, [1])
        XCTAssertEqual(p.dateColumn, 0)
    }

    func testGuessDutchHeaders() {
        let p = StatementProfile.guess([["Volgnummer", "Uitvoeringsdatum", "Bedrag", "Naam tegenpartij", "Mededeling"]], separator: ";")
        XCTAssertEqual(p.dateColumn, 1)
        XCTAssertEqual(p.amountColumn, 2)
        XCTAssertEqual(p.payeeColumns, [3])
        XCTAssertEqual(p.memoColumns, [4])
        XCTAssertEqual(p.referenceColumn, 0)
    }

    func testGuessWithoutHeader() {
        let rows = [["05/12/2026", "Boulangerie fictive du coin", "-6,40"], ["06/12/2026", "Salaire fictif", "1.500,00"]]
        let p = StatementProfile.guess(rows, separator: ";")
        XCTAssertFalse(p.hasHeader)
        XCTAssertEqual(p.dateColumn, 0)
        XCTAssertEqual(p.amountColumn, 2)
        XCTAssertEqual(p.payeeColumns, [1])
    }

    func testLines() {
        var p = StatementProfile.guess([header], separator: ";")
        let rows = [header,
                    ["2026-0001", "05/12/2026", "", "-6,40", "EUR", "BOULANGERIE  FICTIVE", "", "Pain"],
                    ["2026-0002", "pas une date", "", "1,00", "EUR", "X", "", ""],
                    ["2026-0003", "06/12/26", "", "1.500,00 EUR", "EUR", "Employeur fictif", "", "Salaire"],
                    ["2026-0004", "07/12/2026", "", "0,00", "EUR", "Nul", "", ""]]
        let r = StatementProfile.lines(rows, profile: p)
        XCTAssertEqual(r.skipped, 2)
        XCTAssertEqual(r.lines, [
            ImportLine(date: Day.make(2026, 12, 5), amountCents: -640, payee: "BOULANGERIE FICTIVE", memo: "Pain", reference: "2026-0001"),
            ImportLine(date: Day.make(2026, 12, 6), amountCents: 150_000, payee: "Employeur fictif", memo: "Salaire", reference: "2026-0003"),
        ])
        p.amountColumn = nil
        p.debitColumn = 3
        XCTAssertEqual(StatementProfile.lines(rows, profile: p).lines.first?.amountCents, -640)
    }

    func testDates() {
        XCTAssertEqual(StatementProfile.parseDate("2026-12-05", order: .dayMonthYear), Day.make(2026, 12, 5))
        XCTAssertEqual(StatementProfile.parseDate("2026-12-05T10:00:00", order: .dayMonthYear), Day.make(2026, 12, 5))
        XCTAssertEqual(StatementProfile.parseDate("05.12.2026", order: .dayMonthYear), Day.make(2026, 12, 5))
        XCTAssertEqual(StatementProfile.parseDate("12/05/2026", order: .monthDayYear), Day.make(2026, 12, 5))
        XCTAssertNil(StatementProfile.parseDate("31/02/2026", order: .dayMonthYear))
        XCTAssertNil(StatementProfile.parseDate("", order: .dayMonthYear))
        XCTAssertNil(StatementProfile.parseDate("-6,40", order: .dayMonthYear))
    }

    func testSaveLoad() {
        let d = UserDefaults(suiteName: "mm-profile-\(UUID().uuidString)")!
        var p = StatementProfile()
        p.dateColumn = 3
        p.save(forAccount: "k1", defaults: d)
        XCTAssertEqual(StatementProfile.load(forAccount: "k1", defaults: d), p)
        XCTAssertNil(StatementProfile.load(forAccount: "k2", defaults: d))
    }
}
```

- [ ] **Step 2 : vérifier l'échec**

Run : `scripts/test.sh -only-testing:MacMoneyTests/StatementProfileTests` → échec de compilation.

- [ ] **Step 3 : implémenter**

`MacMoney/Logic/StatementProfile.swift` :

```swift
import Foundation

/// Ligne de relevé lue, avant toute comparaison avec le registre.
struct ImportLine: Equatable {
    var date: Date
    var amountCents: Int
    var payee: String
    var memo: String = ""
    /// Identifiant fourni par la banque (référence, n° de séquence), s'il existe.
    var reference: String? = nil
}

/// Correspondance des colonnes d'un relevé CSV ; devinée, modifiable, mémorisée par compte.
struct StatementProfile: Codable, Equatable {
    enum DateOrder: String, Codable, CaseIterable, Identifiable {
        case dayMonthYear, yearMonthDay, monthDayYear
        var id: String { rawValue }
        var label: String {
            switch self {
            case .dayMonthYear: "jour/mois/année"
            case .yearMonthDay: "année-mois-jour"
            case .monthDayYear: "mois/jour/année"
            }
        }
    }

    var separator: String = ";"
    var hasHeader: Bool = true
    var dateColumn: Int = 0
    var dateOrder: DateOrder = .dayMonthYear
    /// Montant signé ; nil → colonnes débit / crédit.
    var amountColumn: Int? = 1
    var debitColumn: Int? = nil
    var creditColumn: Int? = nil
    var payeeColumns: [Int] = [2]
    var memoColumns: [Int] = []
    var referenceColumn: Int? = nil

    var separatorCharacter: Character { separator.first ?? ";" }

    // MARK: - Devinette

    private static let dateKeys = ["date comptable", "date d'execution", "date de l'operation", "date operation", "date",
                                   "boekingsdatum", "uitvoeringsdatum", "datum", "booking date"]
    private static let amountKeys = ["montant", "bedrag", "amount"]
    private static let debitKeys = ["debit", "uitgaven", "af"]
    private static let creditKeys = ["credit", "inkomsten", "bij"]
    private static let payeeKeys = ["nom de la contrepartie", "naam tegenpartij", "naam van de tegenpartij", "beneficiaire",
                                    "tegenpartij", "contrepartie", "payee", "libelle", "omschrijving", "description"]
    private static let memoKeys = ["communication", "mededeling", "details", "message", "remarque"]
    private static let referenceKeys = ["numero de sequence", "n° de sequence", "volgnummer", "reference", "referentie",
                                        "transaction id", "id"]

    static func normalize(_ s: String) -> String {
        s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "fr_FR"))
            .replacingOccurrences(of: "’", with: "'")
            .trimmingCharacters(in: .whitespaces)
    }

    static func guess(_ rows: [[String]], separator: Character) -> StatementProfile {
        var p = StatementProfile()
        p.separator = String(separator)
        guard let first = rows.first else { return p }
        let headers = first.map(normalize)
        var used = Set<Int>()
        /// Pour chaque clé dans l'ordre : titre identique, sinon titre qui la contient.
        func find(_ keys: [String]) -> Int? {
            for k in keys {
                if let i = headers.indices.first(where: { !used.contains($0) && headers[$0] == k }) { used.insert(i); return i }
                if k.count > 3, let i = headers.indices.first(where: { !used.contains($0) && headers[$0].contains(k) }) {
                    used.insert(i); return i
                }
            }
            return nil
        }
        let date = find(dateKeys)
        let amount = find(amountKeys)
        let debit = amount == nil ? find(debitKeys) : nil
        let credit = amount == nil ? find(creditKeys) : nil
        guard date != nil, amount != nil || debit != nil || credit != nil else { return guessFromValues(rows, profile: p) }
        p.hasHeader = true
        p.dateColumn = date!
        p.amountColumn = amount
        p.debitColumn = debit
        p.creditColumn = credit
        p.referenceColumn = find(referenceKeys)
        p.payeeColumns = find(payeeKeys).map { [$0] } ?? []
        p.memoColumns = find(memoKeys).map { [$0] } ?? []
        return p
    }

    /// Sans titres : colonne de dates, colonne de montants, puis la colonne de texte la plus longue.
    private static func guessFromValues(_ rows: [[String]], profile: StatementProfile) -> StatementProfile {
        var p = profile
        p.hasHeader = false
        let sample = Array(rows.prefix(30))
        let width = sample.map(\.count).max() ?? 0
        func share(_ col: Int, _ test: (String) -> Bool) -> Double {
            let values = sample.compactMap { col < $0.count ? $0[col] : nil }.filter { !$0.isEmpty }
            return values.isEmpty ? 0 : Double(values.filter(test).count) / Double(values.count)
        }
        let date = (0..<width).first { share($0) { parseDate($0, order: .dayMonthYear) != nil } > 0.8 } ?? 0
        let amount = (0..<width).first { $0 != date && share($0) { parseAmount($0) != nil } > 0.8 } ?? min(1, max(0, width - 1))
        let texts = (0..<width).filter { $0 != date && $0 != amount }
        func averageLength(_ col: Int) -> Int {
            sample.reduce(0) { $0 + (col < $1.count ? $1[col].count : 0) } / max(1, sample.count)
        }
        p.dateColumn = date
        p.amountColumn = amount
        p.debitColumn = nil
        p.creditColumn = nil
        p.payeeColumns = texts.max { averageLength($0) < averageLength($1) }.map { [$0] } ?? []
        p.memoColumns = []
        p.referenceColumn = nil
        return p
    }

    // MARK: - Lecture

    static func parseDate(_ text: String, order: DateOrder) -> Date? {
        let token = text.trimmingCharacters(in: .whitespaces).split(whereSeparator: { $0 == " " || $0 == "T" }).first.map(String.init) ?? ""
        let parts = token.split(whereSeparator: { "/-.".contains($0) }).map(String.init)
        guard parts.count == 3, parts.allSatisfy({ !$0.isEmpty && $0.allSatisfy(\.isNumber) }) else { return nil }
        let n = parts.compactMap { Int($0) }
        guard n.count == 3 else { return nil }
        func year(_ y: Int) -> Int { y < 100 ? 2000 + y : y }
        if parts[0].count == 4 { return Day.makeChecked(n[0], n[1], n[2]) }
        switch order {
        case .dayMonthYear, .yearMonthDay: return Day.makeChecked(year(n[2]), n[1], n[0])
        case .monthDayYear: return Day.makeChecked(year(n[2]), n[0], n[1])
        }
    }

    static func parseAmount(_ text: String) -> Int? {
        var s = text.replacingOccurrences(of: "EUR", with: "", options: .caseInsensitive)
        s = s.replacingOccurrences(of: "€", with: "")
        return Money.parse(s)
    }

    private static func squeeze(_ s: String) -> String {
        s.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// Lignes lisibles et nombre de lignes écartées (date ou montant illisible, montant nul).
    static func lines(_ rows: [[String]], profile: StatementProfile) -> (lines: [ImportLine], skipped: Int) {
        var out: [ImportLine] = []
        var skipped = 0
        for r in profile.hasHeader ? Array(rows.dropFirst()) : rows {
            func col(_ i: Int?) -> String { guard let i, i >= 0, i < r.count else { return "" }; return r[i] }
            guard let date = parseDate(col(profile.dateColumn), order: profile.dateOrder) else { skipped += 1; continue }
            var amount: Int?
            if let a = profile.amountColumn {
                amount = parseAmount(col(a))
            } else {
                let d = parseAmount(col(profile.debitColumn)), c = parseAmount(col(profile.creditColumn))
                if d != nil || c != nil { amount = abs(c ?? 0) - abs(d ?? 0) }
            }
            guard let amount, amount != 0 else { skipped += 1; continue }
            let payee = squeeze(profile.payeeColumns.map(col).filter { !$0.isEmpty }.joined(separator: " "))
            let memo = squeeze(profile.memoColumns.map(col).filter { !$0.isEmpty }.joined(separator: " "))
            let ref = col(profile.referenceColumn)
            out.append(ImportLine(date: date, amountCents: amount, payee: payee, memo: memo, reference: ref.isEmpty ? nil : ref))
        }
        return (out, skipped)
    }

    // MARK: - Mémorisation

    private static func key(_ account: String) -> String { "statementProfile.\(account)" }

    static func load(forAccount account: String, defaults: UserDefaults = .standard) -> StatementProfile? {
        defaults.data(forKey: key(account)).flatMap { try? JSONDecoder().decode(StatementProfile.self, from: $0) }
    }

    func save(forAccount account: String, defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(self) { defaults.set(data, forKey: Self.key(account)) }
    }
}
```

- [ ] **Step 4 : vérifier le succès**

Run : `scripts/test.sh -only-testing:MacMoneyTests/StatementProfileTests`, puis `scripts/test.sh` → `TESTS OK`.

- [ ] **Step 5 : commit**

```bash
git add MacMoney/Logic/StatementProfile.swift MacMoneyTests/StatementProfileTests.swift
git commit -m "Relevés : profil de colonnes deviné (FR, NL, EN), lecture des lignes et des dates

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 3 : Chaîne d'import (fonctions pures)

**Files :**
- Create : `MacMoney/Logic/ImportPipeline.swift`
- Test : `MacMoneyTests/ImportPipelineTests.swift`

- [ ] **Step 1 : écrire les tests**

`MacMoneyTests/ImportPipelineTests.swift` :

```swift
import XCTest
@testable import MacMoney

final class ImportPipelineTests: XCTestCase {
    typealias P = ImportPipeline

    func line(_ d: Int, _ amount: Int, _ payee: String, ref: String? = nil, memo: String = "") -> ImportLine {
        ImportLine(date: Day.make(2026, 12, d), amountCents: amount, payee: payee, memo: memo, reference: ref)
    }

    func run(_ lines: [ImportLine], existing: [P.Existing] = [], known: Set<String> = [], rules: [P.RuleData] = [],
             last: @escaping (String) -> String? = { _ in nil }) -> P.Result {
        P.run(lines, existing: existing, knownFingerprints: known, rules: rules, lastCategory: last)
    }

    func testFingerprints() {
        let fps = P.fingerprints([line(5, -640, "Boulangerie Fictive"), line(5, -640, "BOULANGERIE fictive"), line(6, 100, "X", ref: "R1")])
        XCTAssertEqual(fps, ["2026-12-05|-640|boulangerie fictive#1", "2026-12-05|-640|boulangerie fictive#2", "ref:R1"])
    }

    func testKnownLinesAreDropped() {
        let existing = [P.Existing(uid: UUID(), date: Day.make(2026, 12, 1), amountCents: 5, payee: "a", sourceID: "ref:R1", isUncleared: false)]
        let r = run([line(6, 100, "X", ref: "R1"), line(7, 200, "Y", ref: "R2"), line(8, 300, "Z")], existing: existing, known: ["ref:R2"])
        XCTAssertEqual(r.alreadyKnown, 2)
        XCTAssertEqual(r.proposals.map(\.line.payee), ["Z"])
        XCTAssertEqual(r.proposals.first?.fingerprint, "2026-12-08|300|z#1")
    }

    func testMatchManualEntry() {
        let manual = UUID(), cleared = UUID()
        let existing = [
            P.Existing(uid: cleared, date: Day.make(2026, 12, 4), amountCents: -640, payee: "Autre", sourceID: nil, isUncleared: false),
            P.Existing(uid: manual, date: Day.make(2026, 12, 1), amountCents: -640, payee: "Pain", sourceID: nil, isUncleared: true),
        ]
        let r = run([line(5, -640, "BOULANGERIE"), line(5, -640, "BOULANGERIE")], existing: existing)
        XCTAssertEqual(r.proposals[0].matchUID, manual)
        XCTAssertNil(r.proposals[0].duplicateUID)
        XCTAssertNil(r.proposals[1].matchUID, "une saisie ne sert qu'une fois")
        XCTAssertNil(r.proposals[1].duplicateUID, "bénéficiaires différents : pas un doublon")
    }

    func testMatchWindowAndImportedEntriesExcluded() {
        let manual = UUID(), imported = UUID()
        let existing = [P.Existing(uid: manual, date: Day.make(2026, 12, 1), amountCents: -640, payee: "Pain", sourceID: nil, isUncleared: true)]
        XCTAssertNil(run([line(7, -640, "B")], existing: existing).proposals[0].matchUID)
        XCTAssertEqual(run([line(6, -640, "B")], existing: existing).proposals[0].matchUID, manual)
        let fromBank = [P.Existing(uid: imported, date: Day.make(2026, 12, 5), amountCents: -640, payee: "B", sourceID: "ref:X", isUncleared: true)]
        let r = run([line(5, -640, "B")], existing: fromBank)
        XCTAssertNil(r.proposals[0].matchUID, "une opération déjà importée n'est pas proposée au rapprochement")
        XCTAssertEqual(r.proposals[0].duplicateUID, imported)
    }

    func testProbableDuplicate() {
        let old = UUID()
        let existing = [P.Existing(uid: old, date: Day.make(2026, 12, 4), amountCents: -2_000, payee: "Station Fictive Lille", sourceID: "ref:OLD", isUncleared: false)]
        let r = run([line(6, -2_000, "STATION FICTIVE"), line(9, -2_000, "STATION FICTIVE")], existing: existing)
        XCTAssertEqual(r.proposals[0].duplicateUID, old)
        XCTAssertNil(r.proposals[1].duplicateUID)
    }

    func testPayeesClose() {
        XCTAssertTrue(P.payeesClose("Station Fictive Lille", "STATION FICTIVE"))
        XCTAssertTrue(P.payeesClose("Delhaize Fictif", "DELHAIZE 123 BRUXELLES"))
        XCTAssertTrue(P.payeesClose("PAIEMENT CARTE DELHAIZE", "Delhaize"))
        XCTAssertFalse(P.payeesClose("PAIEMENT CARTE X", "PAIEMENT CARTE Y"))
        XCTAssertFalse(P.payeesClose("Pain", "Boulangerie"))
        XCTAssertFalse(P.payeesClose("", "Boulangerie"))
    }

    func testRules() {
        let rules = [P.RuleData(pattern: "delhaize", renameTo: "Delhaize", categoryText: "Alimentation"),
                     P.RuleData(pattern: "carte", renameTo: "", categoryText: "Divers")]
        let r = run([line(5, -1_000, "PAIEMENT CARTE DELHAIZE 123"), line(5, -50, "PAIEMENT CARTE X"), line(5, -70, "Boulangerie fictive")],
                    rules: rules, last: { $0 == "Boulangerie fictive" ? "Alimentation › Pain" : nil })
        XCTAssertEqual(r.proposals.map(\.payee), ["Delhaize", "PAIEMENT CARTE X", "Boulangerie fictive"])
        XCTAssertEqual(r.proposals.map(\.categoryText), ["Alimentation", "Divers", "Alimentation › Pain"])
    }

    func testRuleMatchesMemoAndFallsBackToPayeeMemory() {
        let rules = [P.RuleData(pattern: "loyer", renameTo: "Propriétaire fictif", categoryText: "")]
        let r = run([line(1, -80_000, "VIREMENT", memo: "Loyer décembre")], rules: rules,
                    last: { $0 == "Propriétaire fictif" ? "Logement" : nil })
        XCTAssertEqual(r.proposals[0].payee, "Propriétaire fictif")
        XCTAssertEqual(r.proposals[0].categoryText, "Logement")
    }
}
```

- [ ] **Step 2 : vérifier l'échec**

Run : `scripts/test.sh -only-testing:MacMoneyTests/ImportPipelineTests` → échec de compilation.

- [ ] **Step 3 : implémenter**

`MacMoney/Logic/ImportPipeline.swift` :

```swift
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
            if let ref = l.reference?.trimmingCharacters(in: .whitespaces), !ref.isEmpty { return "ref:" + ref }
            let c = Day.calendar.dateComponents([.year, .month, .day], from: l.date)
            let base = String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!) + "|\(l.amountCents)|" + normalize(l.payee)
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
        var alreadyKnown = 0
        for (line, fp) in zip(lines, fingerprints(lines)) {
            if knownFingerprints.contains(fp) || knownSources.contains(fp) { alreadyKnown += 1; continue }
            let (payee, category) = applyRules(line, rules: rules, lastCategory: lastCategory)
            let match = existing
                .filter { $0.isUncleared && $0.sourceID == nil && $0.amountCents == line.amountCents
                    && days($0.date, line.date) <= 5 && !usedMatch.contains($0.uid) }
                .min { days($0.date, line.date) < days($1.date, line.date) }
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
        return Result(proposals: proposals, alreadyKnown: alreadyKnown)
    }
}
```

- [ ] **Step 4 : vérifier le succès**

Run : `scripts/test.sh -only-testing:MacMoneyTests/ImportPipelineTests`, puis `scripts/test.sh` → `TESTS OK`.

- [ ] **Step 5 : commit**

```bash
git add MacMoney/Logic/ImportPipeline.swift MacMoneyTests/ImportPipelineTests.swift
git commit -m "Import : chaîne commune (empreintes, rapprochement proposé, doublons probables, règles)

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 4 : Modèles et service de la boîte

**Files :**
- Modify : `MacMoney/Models/Models.swift`, `MacMoney/Services/TransactionStore.swift`
- Create : `MacMoney/Services/ImportInbox.swift`
- Test : `MacMoneyTests/ImportInboxTests.swift`

- [ ] **Step 1 : écrire les tests**

`MacMoneyTests/ImportInboxTests.swift` :

```swift
import SwiftData
import XCTest
@testable import MacMoney

@MainActor
final class ImportInboxTests: XCTestCase {
    var container: ModelContainer!
    var ctx: ModelContext!
    var account: Account!
    var savings: Account!
    var food: MacMoney.Category!

    override func setUp() async throws {
        container = try ModelContainer(for: Schema(SchemaModels.all), configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        ctx = container.mainContext
        account = Account(name: "Courant fictif", kind: .checking); ctx.insert(account)
        savings = Account(name: "Épargne fictive", kind: .savings); ctx.insert(savings)
        food = Category(name: "Alimentation"); ctx.insert(food)
        try ctx.save()
    }

    func line(_ d: Int, _ amount: Int, _ payee: String, ref: String? = nil) -> ImportLine {
        ImportLine(date: Day.make(2026, 12, d), amountCents: amount, payee: payee, reference: ref)
    }

    var pending: [PendingTransaction] { account.pendingTransactions.filter { $0.state == .pending }.sorted { $0.date < $1.date } }

    func testStageThenReimportIsIdempotent() throws {
        let lines = [line(5, -640, "Boulangerie fictive"), line(6, 150_000, "Employeur fictif", ref: "R1")]
        let first = try ImportInbox.stage(lines, into: account, origin: .file, context: ctx)
        XCTAssertEqual(first.added, 2)
        XCTAssertEqual(account.pendingCount, 2)
        let again = try ImportInbox.stage(lines, into: account, origin: .file, context: ctx)
        XCTAssertEqual(again.added, 0)
        XCTAssertEqual(again.alreadyKnown, 2)
    }

    func testStageUsesRulesAndPayeeMemory() throws {
        ctx.insert(ImportRule(pattern: "delhaize", renameTo: "Delhaize", categoryText: "Alimentation", order: 0))
        ctx.insert(Payee(name: "Boulangerie fictive", lastCategory: food))
        try ctx.save()
        _ = try ImportInbox.stage([line(5, -1_000, "PAIEMENT DELHAIZE 12"), line(6, -640, "Boulangerie fictive")],
                                  into: account, origin: .file, context: ctx)
        XCTAssertEqual(pending.map(\.payee), ["Delhaize", "Boulangerie fictive"])
        XCTAssertEqual(pending.map(\.categoryText), ["Alimentation", "Alimentation"])
        XCTAssertEqual(pending.first?.rawPayee, "PAIEMENT DELHAIZE 12")
    }

    func testValidateCreatesClearedTransaction() throws {
        _ = try ImportInbox.stage([line(5, -640, "Boulangerie fictive")], into: account, origin: .file, context: ctx)
        let p = try XCTUnwrap(pending.first)
        p.categoryText = "Alimentation"
        let fp = p.fingerprint
        let t = try ImportInbox.validate(p, context: ctx)
        XCTAssertEqual(t.status, .cleared)
        XCTAssertEqual(t.sourceID, fp)
        XCTAssertEqual(t.amountCents, -640)
        XCTAssertEqual(t.splits.first?.category?.name, "Alimentation")
        XCTAssertEqual(account.pendingCount, 0)
        XCTAssertEqual(try ImportInbox.stage([line(5, -640, "Boulangerie fictive")], into: account, origin: .file, context: ctx).alreadyKnown, 1)
    }

    func testValidateTransferAndUnknownAccount() throws {
        _ = try ImportInbox.stage([line(5, -10_000, "Vers épargne"), line(6, -500, "X")], into: account, origin: .file, context: ctx)
        let p = pending[0]
        p.categoryText = "[Épargne fictive]"
        let t = try ImportInbox.validate(p, context: ctx)
        XCTAssertNotNil(t.transferGroupID)
        XCTAssertEqual(savings.transactions.count, 1)
        let q = pending[0]
        q.categoryText = "[Compte inconnu]"
        XCTAssertThrowsError(try ImportInbox.validate(q, context: ctx))
        XCTAssertEqual(account.pendingCount, 1)
    }

    func testReconcile() throws {
        let manual = Transaction(account: account, date: Day.make(2026, 12, 3), payee: "Pain"); ctx.insert(manual)
        manual.setSplits([(-640, food, "")])
        try ctx.save()
        _ = try ImportInbox.stage([line(5, -640, "BOULANGERIE")], into: account, origin: .file, context: ctx)
        let p = try XCTUnwrap(pending.first)
        XCTAssertEqual(p.matchUID, manual.uid)
        let fp = p.fingerprint
        try ImportInbox.reconcile(p, context: ctx)
        XCTAssertEqual(manual.status, .cleared)
        XCTAssertEqual(manual.sourceID, fp)
        XCTAssertEqual(account.transactions.count, 1)
        XCTAssertEqual(account.pendingCount, 0)
    }

    func testIgnoreIsRemembered() throws {
        _ = try ImportInbox.stage([line(5, -640, "Boulangerie fictive")], into: account, origin: .file, context: ctx)
        try ImportInbox.ignore(try XCTUnwrap(pending.first), context: ctx)
        XCTAssertEqual(account.pendingCount, 0)
        XCTAssertEqual(try ImportInbox.stage([line(5, -640, "Boulangerie fictive")], into: account, origin: .file, context: ctx).alreadyKnown, 1)
    }

    func testValidateAllSkipsDuplicatesAndMatches() throws {
        let manual = Transaction(account: account, date: Day.make(2026, 12, 3), payee: "Pain"); ctx.insert(manual)
        manual.setSplits([(-640, nil, "")])
        let imported = Transaction(account: account, date: Day.make(2026, 12, 4), payee: "Station fictive"); ctx.insert(imported)
        imported.setSplits([(-2_000, nil, "")])
        imported.sourceID = "ref:OLD"
        imported.status = .cleared
        try ctx.save()
        let report = try ImportInbox.stage([line(5, -640, "BOULANGERIE"), line(5, -2_000, "STATION FICTIVE"), line(6, 150_000, "Employeur fictif")],
                                           into: account, origin: .file, context: ctx)
        XCTAssertEqual(report.matches, 1)
        XCTAssertEqual(report.duplicates, 1)
        XCTAssertEqual(try ImportInbox.validateAll(account, context: ctx), 1)
        XCTAssertEqual(account.pendingCount, 2)
    }

    func testApplyRuleToPending() throws {
        _ = try ImportInbox.stage([line(5, -1_000, "PAIEMENT DELHAIZE 1"), line(6, -500, "Autre")], into: account, origin: .file, context: ctx)
        let rule = ImportRule(pattern: "delhaize", renameTo: "Delhaize", categoryText: "Alimentation", order: 0)
        ctx.insert(rule)
        XCTAssertEqual(try ImportInbox.apply(rule, context: ctx), 1)
        XCTAssertEqual(pending[0].payee, "Delhaize")
        XCTAssertEqual(pending[0].categoryText, "Alimentation")
        XCTAssertEqual(pending[1].payee, "Autre")
    }

    func testPendingDeletedWithAccount() throws {
        _ = try ImportInbox.stage([line(5, -640, "X")], into: account, origin: .file, context: ctx)
        ctx.delete(account)
        try ctx.save()
        XCTAssertEqual(try ctx.fetchCount(FetchDescriptor<PendingTransaction>()), 0)
    }
}
```

- [ ] **Step 2 : vérifier l'échec**

Run : `scripts/test.sh -only-testing:MacMoneyTests/ImportInboxTests` → échec de compilation.

- [ ] **Step 3 : modèles**

Dans `MacMoney/Models/Models.swift` :

1. Dans `Account`, sous `latestCashCount` :

```swift
    /// Lignes importées en attente ou ignorées (boîte « À valider ») ; supprimées avec le compte.
    @Relationship(deleteRule: .cascade, inverse: \PendingTransaction.account) var pendingTransactions: [PendingTransaction] = []

    var pendingCount: Int { pendingTransactions.filter { $0.state == .pending }.count }
```

2. Après la classe `CashCount` :

```swift
enum PendingState: String { case pending, ignored }
enum PendingOrigin: String { case file, bank }

/// Ligne importée (relevé ou banque) dans la boîte « À valider » de son compte.
@Model final class PendingTransaction {
    var account: Account?
    var date: Date = Date(timeIntervalSince1970: 0)
    var amountCents: Int = 0
    /// Libellé tel que reçu.
    var rawPayee: String = ""
    /// Bénéficiaire proposé (règles appliquées), modifiable avant validation.
    var payee: String = ""
    var memo: String = ""
    /// Catégorie proposée (« Parent › Enfant ») ou « [Compte] » ; modifiable.
    var categoryText: String = ""
    /// Empreinte (voir `ImportPipeline.fingerprints`), reportée dans `Transaction.sourceID` à la validation.
    var fingerprint: String = ""
    var stateRaw: String = PendingState.pending.rawValue
    var originRaw: String = PendingOrigin.file.rawValue
    /// Opération du registre qui ressemble à un doublon.
    var duplicateUID: UUID?
    /// Opération saisie à la main, non pointée, proposée pour le rapprochement.
    var matchUID: UUID?
    var importedAt: Date = Date()

    init(account: Account?, proposal: ImportPipeline.Proposal, origin: PendingOrigin, importedAt: Date = Date()) {
        self.account = account
        self.date = Day.normalize(proposal.line.date)
        self.amountCents = proposal.line.amountCents
        self.rawPayee = proposal.line.payee
        self.payee = proposal.payee
        self.memo = proposal.line.memo
        self.categoryText = proposal.categoryText
        self.fingerprint = proposal.fingerprint
        self.originRaw = origin.rawValue
        self.duplicateUID = proposal.duplicateUID
        self.matchUID = proposal.matchUID
        self.importedAt = importedAt
    }

    var state: PendingState {
        get { PendingState(rawValue: stateRaw) ?? .pending }
        set { stateRaw = newValue.rawValue }
    }

    var origin: PendingOrigin { PendingOrigin(rawValue: originRaw) ?? .file }
}

/// Règle d'import : si le libellé ou la communication contient `pattern`, renomme et catégorise.
@Model final class ImportRule {
    var pattern: String = ""
    var renameTo: String = ""
    var categoryText: String = ""
    var order: Int = 0
    var enabled: Bool = true

    init(pattern: String, renameTo: String = "", categoryText: String = "", order: Int = 0) {
        self.pattern = pattern
        self.renameTo = renameTo
        self.categoryText = categoryText
        self.order = order
    }

    var data: ImportPipeline.RuleData { .init(pattern: pattern, renameTo: renameTo, categoryText: categoryText) }
}
```

3. `SchemaModels.all` : ajouter `PendingTransaction.self, ImportRule.self` après `CashCount.self`.

- [ ] **Step 4 : `TransactionStore.create(…, sourceID:)`**

Dans `MacMoney/Services/TransactionStore.swift`, changer la signature de `create` en
`static func create(_ original: TransactionDraft, in account: Account, sourceID: String? = nil, context: ModelContext) throws -> Transaction`
et, juste après `t.sortIndex = index`, ajouter `t.sourceID = sourceID`.

- [ ] **Step 5 : le service**

`MacMoney/Services/ImportInbox.swift` :

```swift
import Foundation
import SwiftData

/// Boîte « À valider » : met les lignes importées en attente, puis les valide, les rapproche ou les ignore.
@MainActor
enum ImportInbox {
    struct StageReport: Equatable {
        var added = 0
        var alreadyKnown = 0
        var duplicates = 0
        var matches = 0
    }

    enum InboxError: Error, LocalizedError {
        case noAccount, matchGone
        var errorDescription: String? {
            switch self {
            case .noAccount: "Cette ligne n'est plus rattachée à un compte."
            case .matchGone: "L'opération proposée pour le rapprochement n'existe plus."
            }
        }
    }

    /// Sauvegarde de la base avant un import (sans effet pour une base en mémoire).
    static func backup(context: ModelContext, reason: String) throws {
        guard let store = context.container.configurations.first?.url, store.path != "/dev/null",
              FileManager.default.fileExists(atPath: store.path) else { return }
        _ = try Backup.run(storeURL: store, reason: reason)
    }

    static func stage(_ lines: [ImportLine], into account: Account, origin: PendingOrigin, context: ModelContext,
                      now: Date = Date()) throws -> StageReport {
        let existing = account.transactions.map {
            ImportPipeline.Existing(uid: $0.uid, date: $0.date, amountCents: $0.amountCents, payee: $0.payee,
                                    sourceID: $0.sourceID, isUncleared: $0.status == .none)
        }
        let known = Set(account.pendingTransactions.map(\.fingerprint))
        let rules = try context.fetch(FetchDescriptor<ImportRule>(sortBy: [SortDescriptor(\.order)])).filter(\.enabled).map(\.data)
        var lastByKey: [String: String] = [:]
        for p in try context.fetch(FetchDescriptor<Payee>()) {
            if let c = p.lastCategory { lastByKey[CategoryPath.key(p.name)] = c.path }
        }
        let result = ImportPipeline.run(lines, existing: existing, knownFingerprints: known, rules: rules,
                                        lastCategory: { lastByKey[CategoryPath.key($0)] })
        var report = StageReport(alreadyKnown: result.alreadyKnown)
        do {
            for proposal in result.proposals {
                context.insert(PendingTransaction(account: account, proposal: proposal, origin: origin, importedAt: now))
                report.added += 1
                if proposal.duplicateUID != nil { report.duplicates += 1 }
                if proposal.matchUID != nil { report.matches += 1 }
            }
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
        return report
    }

    /// Entre au registre, pointée, avec l'empreinte comme identifiant d'origine.
    @discardableResult
    static func validate(_ p: PendingTransaction, context: ModelContext) throws -> Transaction {
        guard let account = p.account else { throw InboxError.noAccount }
        let amount = p.amountCents
        let entry = RegisterEntry(date: p.date, number: "", payee: p.payee.isEmpty ? p.rawPayee : p.payee,
                                  category: p.categoryText, memo: p.memo,
                                  debit: amount < 0 ? Money.format(-amount) : "", credit: amount > 0 ? Money.format(amount) : "",
                                  status: .cleared)
        let draft = try entry.draft(account: account, context: context)
        let t = try TransactionStore.create(draft, in: account, sourceID: p.fingerprint, context: context)
        context.delete(p)
        do { try context.save() } catch { context.rollback(); throw error }
        return t
    }

    /// Fusion avec l'opération saisie à la main : elle reçoit l'empreinte et passe pointée.
    static func reconcile(_ p: PendingTransaction, context: ModelContext) throws {
        guard let uid = p.matchUID, let t = try TransactionStore.live(uid: uid, context: context) else { throw InboxError.matchGone }
        t.sourceID = p.fingerprint
        if t.status == .none { t.status = .cleared }
        context.delete(p)
        do { try context.save() } catch { context.rollback(); throw error }
    }

    static func ignore(_ p: PendingTransaction, context: ModelContext) throws {
        p.state = .ignored
        do { try context.save() } catch { context.rollback(); throw error }
    }

    /// Valide les lignes sans doublon probable ni rapprochement proposé ; renvoie leur nombre.
    @discardableResult
    static func validateAll(_ account: Account, context: ModelContext) throws -> Int {
        let ready = account.pendingTransactions
            .filter { $0.state == .pending && $0.duplicateUID == nil && $0.matchUID == nil }
            .sorted { $0.date < $1.date }
        for p in ready { try validate(p, context: context) }
        return ready.count
    }

    /// Applique une règle aux lignes en attente qui lui correspondent ; renvoie leur nombre.
    @discardableResult
    static func apply(_ rule: ImportRule, context: ModelContext) throws -> Int {
        guard rule.enabled else { return 0 }
        var count = 0
        let all = try context.fetch(FetchDescriptor<PendingTransaction>()).filter { $0.state == .pending }
        for p in all {
            let line = ImportLine(date: p.date, amountCents: p.amountCents, payee: p.rawPayee, memo: p.memo)
            let pattern = ImportPipeline.normalize(rule.pattern)
            guard !pattern.isEmpty, ImportPipeline.normalize(line.payee + " " + line.memo).contains(pattern) else { continue }
            let r = ImportPipeline.applyRules(line, rules: [rule.data], lastCategory: { _ in nil })
            p.payee = r.payee
            if !r.categoryText.isEmpty { p.categoryText = r.categoryText }
            count += 1
        }
        do { try context.save() } catch { context.rollback(); throw error }
        return count
    }
}
```

- [ ] **Step 6 : vérifier le succès**

Run : `scripts/test.sh -only-testing:MacMoneyTests/ImportInboxTests`, puis `scripts/test.sh` → `TESTS OK`.

- [ ] **Step 7 : commit**

```bash
git add MacMoney/Models/Models.swift MacMoney/Services/TransactionStore.swift MacMoney/Services/ImportInbox.swift MacMoneyTests/ImportInboxTests.swift
git commit -m "À valider : lignes en attente, règles d'import, valider / rapprocher / ignorer / tout valider

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 5 : Écran Règles

**Files :**
- Modify : `MacMoney/Views/Register/EntryFields.swift`, `MacMoney/Views/MainWindow.swift`
- Create : `MacMoney/Views/Rules/RulesView.swift`
- Test : `MacMoneyTests/ScreenSmokeTests.swift` (ajout)

- [ ] **Step 1 : écrire le test**

```swift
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
```

- [ ] **Step 2 : vérifier l'échec**

Run : `scripts/test.sh -only-testing:MacMoneyTests/ScreenSmokeTests` → échec de compilation.

- [ ] **Step 3 : `CategoryField` sans compte**

Dans `MacMoney/Views/Register/EntryFields.swift`, `CategoryField` : `var excluding: Account?` et
`private var otherAccounts: [Account] { accounts.filter { $0.persistentModelID != excluding?.persistentModelID } }`.

- [ ] **Step 4 : la navigation**

Dans `MacMoney/Views/MainWindow.swift`, `Destination` :
- ajouter le cas `rules` ; `title` : `case .rules: "Règles"` ; `symbol` : `case .rules: "wand.and.stars"` ;
- `isAvailable` : `case .home, .account, .importer, .categories, .rules: true` ;
- `navigation` : `[.home, .fixedCharges, .scheduled, .budget, .reports, .categories, .rules]` ;
- dans `detail`, après `case .categories:` : `case .rules: RulesView()`.

- [ ] **Step 5 : les vues**

`MacMoney/Views/Rules/RulesView.swift` :

```swift
import SwiftData
import SwiftUI

/// Règles d'import : renommer le bénéficiaire et proposer une catégorie selon le libellé.
struct RulesView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.theme) private var theme
    @Query(sort: \ImportRule.order) private var rules: [ImportRule]
    @State private var editing: ImportRule?
    @State private var creating = false
    @State private var error: String?

    var body: some View {
        let p = theme.palette
        VStack(alignment: .leading, spacing: 12) {
            ThemedTitle(text: "Règles d'import")
            Text("À l'import d'un relevé, la première règle active dont le motif apparaît dans le libellé ou la communication renomme le bénéficiaire et propose la catégorie. Sans règle, la dernière catégorie du bénéficiaire est proposée.")
                .foregroundStyle(p.registerSecondaryText.color)
            if rules.isEmpty {
                EmptyStateView(title: "Aucune règle", message: "« Nouvelle règle… », ou clic droit sur une ligne « À valider ».", value: 50)
                    .frame(minHeight: 260)
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(Array(rules.enumerated()), id: \.element.persistentModelID) { i, rule in
                            row(rule, index: i).background((i % 2 == 0 ? p.paperAlt : p.paper).color)
                        }
                    }
                }
                .background(PaperBackground())
                .frame(maxWidth: 820)
            }
            HStack {
                Button("Nouvelle règle…") { creating = true }.buttonStyle(ThemedButtonStyle(prominent: true))
                if let error { Text(error).foregroundStyle(p.debit.color) }
            }
            Spacer()
        }
        .font(theme.bodyFont)
        .foregroundStyle(p.registerText.color)
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .themedSurface(.window)
        .navigationTitle("Règles")
        .sheet(item: $editing) { RuleEditorSheet(rule: $0) }
        .sheet(isPresented: $creating) { RuleEditorSheet(rule: nil) }
    }

    private func row(_ rule: ImportRule, index: Int) -> some View {
        let p = theme.palette
        return HStack(spacing: 10) {
            Toggle("", isOn: Binding(get: { rule.enabled }, set: { rule.enabled = $0; save() })).labelsHidden()
            Text("« \(rule.pattern) »").fontWeight(.semibold).frame(width: 200, alignment: .leading).lineLimit(1)
            Image(systemName: "arrow.right").foregroundStyle(p.registerSecondaryText.color)
            Text(rule.renameTo.isEmpty ? "(bénéficiaire inchangé)" : rule.renameTo).lineLimit(1)
                .foregroundStyle((rule.renameTo.isEmpty ? p.registerSecondaryText : p.registerText).color)
                .frame(width: 200, alignment: .leading)
            Text(rule.categoryText.isEmpty ? "—" : rule.categoryText).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
            Button { move(index, by: -1) } label: { Image(systemName: "chevron.up") }.buttonStyle(.borderless).disabled(index == 0)
                .accessibilityLabel("Monter")
            Button { move(index, by: 1) } label: { Image(systemName: "chevron.down") }.buttonStyle(.borderless)
                .disabled(index == rules.count - 1).accessibilityLabel("Descendre")
            Button("Modifier…") { editing = rule }.buttonStyle(ThemedButtonStyle())
        }
        .opacity(rule.enabled ? 1 : 0.55)
        .padding(.horizontal, 10).padding(.vertical, 5 + theme.rowPadding)
    }

    private func move(_ index: Int, by delta: Int) {
        var list = rules
        let target = index + delta
        guard list.indices.contains(index), list.indices.contains(target) else { return }
        list.swapAt(index, target)
        for (i, r) in list.enumerated() { r.order = i }
        save()
    }

    private func save() {
        do { try context.save() } catch { context.rollback(); self.error = error.localizedDescription }
    }
}

/// Création ou modification d'une règle ; à l'enregistrement, elle s'applique aux lignes en attente.
struct RuleEditorSheet: View {
    struct Prefill { var pattern: String; var renameTo: String; var categoryText: String }

    var rule: ImportRule?
    var prefill: Prefill? = nil
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme
    @State private var pattern = ""
    @State private var renameTo = ""
    @State private var category = ""
    @State private var error: String?
    @State private var confirmDelete = false

    var body: some View {
        let p = theme.palette
        VStack(alignment: .leading, spacing: 10) {
            ThemedTitle(text: rule == nil ? "Nouvelle règle" : "Modifier la règle")
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 8) {
                GridRow { Text("Si le libellé contient"); ThemedField(placeholder: "ex. delhaize", text: $pattern) }
                GridRow { Text("Renommer en"); ThemedField(placeholder: "(laisser vide pour garder le libellé)", text: $renameTo) }
                GridRow { Text("Catégorie"); CategoryField(text: $category, excluding: nil) }
            }
            Text("Sans tenir compte des majuscules ni des accents.").font(theme.font(11)).foregroundStyle(p.registerSecondaryText.color)
            if let error { Text(error).foregroundStyle(p.debit.color) }
            HStack {
                if rule != nil {
                    Button("Supprimer…") { confirmDelete = true }.buttonStyle(ThemedButtonStyle())
                }
                Spacer()
                Button("Annuler") { dismiss() }.keyboardShortcut(.cancelAction).buttonStyle(ThemedButtonStyle())
                Button("Enregistrer", action: save).keyboardShortcut(.defaultAction).buttonStyle(ThemedButtonStyle(prominent: true))
                    .disabled(pattern.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .font(theme.bodyFont)
        .foregroundStyle(p.registerText.color)
        .padding(16).frame(width: 500)
        .themedSurface(.inspector)
        .onAppear {
            pattern = rule?.pattern ?? prefill?.pattern ?? ""
            renameTo = rule?.renameTo ?? prefill?.renameTo ?? ""
            category = rule?.categoryText ?? prefill?.categoryText ?? ""
        }
        .confirmationDialog("Supprimer cette règle ?", isPresented: $confirmDelete) {
            Button("Supprimer", role: .destructive, action: delete)
        }
    }

    private func save() {
        let target: ImportRule
        if let rule {
            target = rule
        } else {
            let last = (try? context.fetch(FetchDescriptor<ImportRule>()))?.map(\.order).max() ?? -1
            target = ImportRule(pattern: "", order: last + 1)
            context.insert(target)
        }
        target.pattern = pattern.trimmingCharacters(in: .whitespaces)
        target.renameTo = renameTo.trimmingCharacters(in: .whitespaces)
        target.categoryText = category.trimmingCharacters(in: .whitespaces)
        do {
            try ImportInbox.apply(target, context: context)
            dismiss()
        } catch {
            context.rollback()
            self.error = "Règle non enregistrée : \(error.localizedDescription)"
        }
    }

    private func delete() {
        guard let rule else { return }
        context.delete(rule)
        do { try context.save(); dismiss() } catch { context.rollback(); self.error = error.localizedDescription }
    }
}
```

- [ ] **Step 6 : vérifier le succès**

Run : `scripts/test.sh -only-testing:MacMoneyTests/ScreenSmokeTests`, puis `scripts/test.sh` → `TESTS OK`.

- [ ] **Step 7 : commit**

```bash
git add MacMoney/Views/Register/EntryFields.swift MacMoney/Views/MainWindow.swift MacMoney/Views/Rules/RulesView.swift MacMoneyTests/ScreenSmokeTests.swift
git commit -m "Règles : écran des règles d'import, éditeur, application aux lignes en attente

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 6 : Section « À valider » du registre et badge

**Files :**
- Create : `MacMoney/Views/Inbox/InboxSection.swift`
- Modify : `MacMoney/Views/Register/AccountDetailView.swift`, `MacMoney/Views/Sidebar/SidebarView.swift`
- Test : `MacMoneyTests/ScreenSmokeTests.swift` (ajout)

- [ ] **Step 1 : écrire le test**

```swift
    func testInboxRenders() throws {
        let ctx = container.mainContext
        let a = firstAccount
        let manual = Transaction(account: a, date: Day.make(2026, 12, 9), payee: "Courses fictives"); ctx.insert(manual)
        manual.setSplits([(-4_200, nil, "")])
        try ctx.save()
        _ = try ImportInbox.stage([
            ImportLine(date: Day.make(2026, 12, 3), amountCents: -640, payee: "BOULANGERIE FICTIVE", memo: "Pain"),
            ImportLine(date: Day.make(2026, 12, 10), amountCents: -4_200, payee: "SUPERMARCHE FICTIF"),
            ImportLine(date: Day.make(2026, 12, 11), amountCents: 150_000, payee: "EMPLOYEUR FICTIF", reference: "R9"),
        ], into: a, origin: .file, context: ctx)
        XCTAssertEqual(a.pendingCount, 3)
        renderInEveryTheme({ InboxSection(account: a, onChanged: {}) }, size: CGSize(width: 1000, height: 300))
        renderInEveryTheme({ AccountDetailView(account: a, commands: RegisterCommands()) })
        renderInEveryTheme({ SidebarView(destination: .constant(.home), onEditAccount: { _ in }, onNewAccount: {}) },
                           size: CGSize(width: 260, height: 600))
    }
```

- [ ] **Step 2 : vérifier l'échec**

Run : `scripts/test.sh -only-testing:MacMoneyTests/ScreenSmokeTests` → échec de compilation.

- [ ] **Step 3 : la section**

`MacMoney/Views/Inbox/InboxSection.swift` :

```swift
import SwiftData
import SwiftUI

/// Section repliable « À valider » en tête du registre d'un compte.
struct InboxSection: View {
    var account: Account
    /// Appelé après chaque action (le registre se recharge).
    var onChanged: () -> Void
    @Environment(\.modelContext) private var context
    @Environment(\.theme) private var theme
    @State private var collapsed = false
    @State private var error: String?
    @State private var ruleFrom: RuleEditorSheet.Prefill?

    private var lines: [PendingTransaction] {
        account.pendingTransactions.filter { $0.state == .pending }.sorted { ($0.date, $0.rawPayee) < ($1.date, $1.rawPayee) }
    }

    var body: some View {
        let items = lines
        if !items.isEmpty {
            VStack(spacing: 0) {
                header(items)
                if !collapsed {
                    ScrollView {
                        VStack(spacing: 0) {
                            ForEach(Array(items.enumerated()), id: \.element.persistentModelID) { i, p in
                                InboxRow(pending: p, account: account,
                                         onValidate: { act { try ImportInbox.validate(p, context: context) } },
                                         onReconcile: { act { try ImportInbox.reconcile(p, context: context) } },
                                         onIgnore: { act { try ImportInbox.ignore(p, context: context) } },
                                         onRule: { ruleFrom = .init(pattern: suggestedPattern(p.rawPayee), renameTo: p.payee, categoryText: p.categoryText) })
                                    .background((i % 2 == 0 ? theme.palette.paperAlt : theme.palette.paper).color)
                            }
                        }
                    }
                    .frame(maxHeight: 260)
                }
            }
            .background(theme.palette.paper.color)
            .overlay(alignment: .bottom) { Rectangle().fill(theme.palette.fieldBorder.color).frame(height: 1) }
            .sheet(isPresented: Binding(get: { ruleFrom != nil }, set: { if !$0 { ruleFrom = nil } }), onDismiss: onChanged) {
                RuleEditorSheet(rule: nil, prefill: ruleFrom)
            }
        }
    }

    private func header(_ items: [PendingTransaction]) -> some View {
        let p = theme.palette
        let ready = items.filter { $0.duplicateUID == nil && $0.matchUID == nil }.count
        return HStack(spacing: 8) {
            Button { collapsed.toggle() } label: {
                Image(systemName: collapsed ? "chevron.right" : "chevron.down").frame(width: 14)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(collapsed ? "Déplier" : "Replier")
            Image(systemName: "tray.full.fill").foregroundStyle(theme.accent.color)
            Text("À valider").font(theme.font(13, weight: .semibold))
            Text("\(items.count)").font(theme.font(11, weight: .bold)).monospacedDigit()
                .padding(.horizontal, 6).padding(.vertical, 1)
                .background(Capsule().fill(theme.accent.color)).foregroundStyle(.white)
            if let error { Text(error).font(theme.font(11)).foregroundStyle(p.debit.color).lineLimit(2) }
            Spacer()
            Button("Tout valider (\(ready))") { act { try ImportInbox.validateAll(account, context: context) } }
                .buttonStyle(ThemedButtonStyle(prominent: true)).disabled(ready == 0)
                .help("Valide les lignes sans doublon probable ni rapprochement proposé.")
        }
        .foregroundStyle(p.registerText.color)
        .padding(.horizontal, 12).padding(.vertical, 6)
        .background(p.paperAlt.color)
    }

    private func act(_ work: () throws -> Void) {
        do { try work(); error = nil } catch { self.error = error.localizedDescription }
        onChanged()
    }

    /// Premier mot significatif du libellé, pour préremplir une règle.
    private func suggestedPattern(_ raw: String) -> String {
        let words = ImportPipeline.normalize(raw).split(separator: " ").map(String.init)
        let generic: Set<String> = ["paiement", "virement", "achat", "retrait", "domiciliation", "carte", "bancontact", "maestro",
                                    "visa", "par", "de", "du", "la", "le", "en", "sepa", "europeen", "payment", "betaling"]
        return words.first { $0.count >= 3 && !generic.contains($0) && !$0.allSatisfy(\.isNumber) } ?? words.first ?? ""
    }
}

/// Une ligne de la boîte : bénéficiaire et catégorie modifiables, alerte doublon ou rapprochement, actions.
private struct InboxRow: View {
    @Bindable var pending: PendingTransaction
    var account: Account
    var onValidate: () -> Void
    var onReconcile: () -> Void
    var onIgnore: () -> Void
    var onRule: () -> Void
    @Environment(\.modelContext) private var context
    @Environment(\.theme) private var theme

    var body: some View {
        let p = theme.palette
        HStack(alignment: .center, spacing: 10) {
            Text(Day.format(pending.date)).monospacedDigit().frame(width: 64, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                ThemedField(placeholder: "Bénéficiaire", text: $pending.payee)
                Text(details).font(theme.font(10)).foregroundStyle(p.registerSecondaryText.color).lineLimit(1)
            }
            .frame(minWidth: 220)
            CategoryField(text: $pending.categoryText, excluding: account).frame(width: 220)
            Text(Money.format(pending.amountCents, currency: true)).monospacedDigit()
                .foregroundStyle((pending.amountCents < 0 ? p.debit : p.credit).color)
                .frame(width: 100, alignment: .trailing)
            notice.frame(width: 190, alignment: .leading)
            actions
        }
        .font(theme.font(12))
        .foregroundStyle(p.registerText.color)
        .padding(.horizontal, 12).padding(.vertical, 4 + theme.rowPadding)
        .contextMenu {
            Button("Créer une règle à partir de cette ligne…", action: onRule)
            Button("Ignorer cette ligne", action: onIgnore)
        }
    }

    private var details: String {
        [pending.rawPayee == pending.payee ? "" : pending.rawPayee, pending.memo].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    @ViewBuilder private var notice: some View {
        let p = theme.palette
        if let uid = pending.matchUID, let t = try? TransactionStore.live(uid: uid, context: context) {
            Label("Saisie du \(Day.format(t.date)) : \(t.payee)", systemImage: "link")
                .foregroundStyle(theme.accent.color).lineLimit(2).font(theme.font(11))
        } else if let uid = pending.duplicateUID, let t = try? TransactionStore.live(uid: uid, context: context) {
            Label("Doublon probable du \(Day.format(t.date)) : \(t.payee)", systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(p.debit.color).lineLimit(2).font(theme.font(11))
        } else {
            Color.clear.frame(height: 1)
        }
    }

    private var actions: some View {
        let hasMatch = pending.matchUID != nil
        let isDuplicate = pending.duplicateUID != nil
        return HStack(spacing: 6) {
            if hasMatch {
                Button("Rapprocher", action: onReconcile).buttonStyle(ThemedButtonStyle(prominent: true))
                    .help("Pointe l'opération déjà saisie au lieu d'en créer une nouvelle.")
                Button("Valider", action: onValidate).buttonStyle(ThemedButtonStyle())
            } else {
                Button("Valider", action: onValidate).buttonStyle(ThemedButtonStyle(prominent: !isDuplicate))
            }
            Button("Ignorer", action: onIgnore).buttonStyle(ThemedButtonStyle())
        }
    }
}
```

- [ ] **Step 4 : brancher la section et le badge**

Dans `MacMoney/Views/Register/AccountDetailView.swift`, `registerContent` : en tête du `VStack(spacing: 0)`, avant `RegisterTable(` :

```swift
            InboxSection(account: account, onChanged: reload)
```

et la surcouche « Aucune opération » ne s'affiche que si la boîte est vide aussi : `if model.rows.isEmpty && account.pendingCount == 0 {`.

Dans `MacMoney/Views/Sidebar/SidebarView.swift`, `accountRow` : après `Spacer(minLength: 4)` :

```swift
                if a.pendingCount > 0 {
                    Text("\(a.pendingCount)").font(theme.font(10, weight: .bold)).monospacedDigit()
                        .padding(.horizontal, 5).padding(.vertical, 1)
                        .background(Capsule().fill(theme.accent.color)).foregroundStyle(.white)
                        .accessibilityLabel("\(a.pendingCount) à valider")
                }
```

- [ ] **Step 5 : vérifier le succès**

Run : `scripts/test.sh -only-testing:MacMoneyTests/ScreenSmokeTests`, puis `scripts/test.sh` → `TESTS OK`.

- [ ] **Step 6 : commit**

```bash
git add MacMoney/Views/Inbox/InboxSection.swift MacMoney/Views/Register/AccountDetailView.swift MacMoney/Views/Sidebar/SidebarView.swift MacMoneyTests/ScreenSmokeTests.swift
git commit -m "À valider : section du registre (valider, rapprocher, ignorer, règle), badge dans la barre latérale

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 7 : Import d'un relevé

**Files :**
- Create : `MacMoney/Views/Inbox/StatementImportSheet.swift`
- Modify : `MacMoney/Views/Import/ImportView.swift`
- Test : `MacMoneyTests/ScreenSmokeTests.swift` (ajout)

- [ ] **Step 1 : écrire le test**

```swift
    func testStatementImportRenders() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("releve-fictif-\(UUID().uuidString).csv")
        try "Date;Libellé;Montant\n05/12/2026;Boulangerie fictive;-6,40\n06/12/2026;Employeur fictif;1.500,00\n"
            .write(to: url, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: url) }
        renderInEveryTheme({ StatementImportSheet(fileURL: url, onDone: { _ in }) }, size: CGSize(width: 820, height: 680))
        renderInEveryTheme({ ImportView(storeURL: URL(fileURLWithPath: "/dev/null")) })
    }
```

- [ ] **Step 2 : vérifier l'échec**

Run : `scripts/test.sh -only-testing:MacMoneyTests/ScreenSmokeTests` → échec de compilation.

- [ ] **Step 3 : la feuille**

`MacMoney/Views/Inbox/StatementImportSheet.swift` :

```swift
import SwiftData
import SwiftUI

/// Import d'un relevé CSV : compte, colonnes (devinées, modifiables), aperçu, puis mise dans « À valider ».
struct StatementImportSheet: View {
    var fileURL: URL
    var onDone: (String) -> Void
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme
    @Query(sort: [SortDescriptor(\Account.order), SortDescriptor(\Account.name)]) private var accounts: [Account]
    @State private var text = ""
    @State private var rows: [[String]] = []
    @State private var profile = StatementProfile()
    @State private var accountKey = ""
    @State private var error: String?
    @State private var loaded = false

    private var parsed: (lines: [ImportLine], skipped: Int) { StatementProfile.lines(rows, profile: profile) }
    private var width: Int { rows.prefix(30).map(\.count).max() ?? 0 }
    private var selectableAccounts: [Account] { accounts.filter { !$0.hidden && $0.kind != .loan } }

    var body: some View {
        let p = theme.palette
        let result = parsed
        VStack(alignment: .leading, spacing: 10) {
            ThemedTitle(text: "Relevé : \(fileURL.lastPathComponent)")
            settings
            Divider()
            Text("Aperçu — \(result.lines.count) ligne(s) lisible(s)" + (result.skipped > 0 ? ", \(result.skipped) écartée(s) (date ou montant illisible)" : ""))
                .font(theme.font(12, weight: .semibold))
            preview(result.lines)
            if let error { Text(error).foregroundStyle(p.debit.color) }
            HStack {
                Text("Les lignes vont dans « À valider » du compte : rien n'entre au registre sans votre accord.")
                    .font(theme.font(11)).foregroundStyle(p.registerSecondaryText.color)
                Spacer()
                Button("Annuler") { dismiss() }.keyboardShortcut(.cancelAction).buttonStyle(ThemedButtonStyle())
                Button("Mettre dans « À valider »") { start(result.lines) }.keyboardShortcut(.defaultAction)
                    .buttonStyle(ThemedButtonStyle(prominent: true))
                    .disabled(result.lines.isEmpty || account == nil)
            }
        }
        .font(theme.bodyFont)
        .foregroundStyle(p.registerText.color)
        .padding(16).frame(width: 800)
        .themedSurface(.inspector)
        .onAppear(perform: load)
        .onChange(of: accountKey) { applySavedProfile() }
    }

    private var account: Account? { accounts.first { $0.key == accountKey } }

    private var settings: some View {
        Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 6) {
            GridRow {
                Text("Compte")
                Picker("", selection: $accountKey) {
                    ForEach(selectableAccounts) { Text($0.name).tag($0.key) }
                }
                .labelsHidden().frame(width: 260)
                Text("Séparateur")
                Picker("", selection: Binding(get: { profile.separator }, set: { profile.separator = $0; reparse() })) {
                    Text("point-virgule").tag(";")
                    Text("virgule").tag(",")
                    Text("tabulation").tag("\t")
                }
                .labelsHidden().frame(width: 150)
            }
            GridRow {
                Text("Date")
                columnPicker($profile.dateColumn)
                Text("Format")
                Picker("", selection: $profile.dateOrder) {
                    ForEach(StatementProfile.DateOrder.allCases) { Text($0.label).tag($0) }
                }
                .labelsHidden().frame(width: 150)
            }
            GridRow {
                Text("Montant")
                Picker("", selection: Binding(get: { profile.amountColumn != nil }, set: { signed in
                    if signed { profile.amountColumn = profile.amountColumn ?? profile.debitColumn ?? 0; profile.debitColumn = nil; profile.creditColumn = nil }
                    else { profile.debitColumn = profile.amountColumn; profile.amountColumn = nil }
                })) {
                    Text("une colonne signée").tag(true)
                    Text("débit et crédit").tag(false)
                }
                .labelsHidden().frame(width: 260)
                Toggle("Première ligne = titres", isOn: $profile.hasHeader).gridCellColumns(2)
            }
            GridRow {
                if profile.amountColumn != nil {
                    Text("Colonne")
                    optionalColumnPicker($profile.amountColumn, allowsNone: false)
                    Color.clear.frame(height: 1).gridCellColumns(2)
                } else {
                    Text("Débit")
                    optionalColumnPicker($profile.debitColumn, allowsNone: true)
                    Text("Crédit")
                    optionalColumnPicker($profile.creditColumn, allowsNone: true)
                }
            }
            GridRow {
                Text("Bénéficiaire")
                optionalColumnPicker(listBinding(\.payeeColumns, at: 0), allowsNone: true)
                Text("Complément")
                optionalColumnPicker(listBinding(\.payeeColumns, at: 1), allowsNone: true)
            }
            GridRow {
                Text("Communication")
                optionalColumnPicker(listBinding(\.memoColumns, at: 0), allowsNone: true)
                Text("Référence")
                optionalColumnPicker($profile.referenceColumn, allowsNone: true)
            }
        }
    }

    private func columnName(_ i: Int) -> String {
        let head = profile.hasHeader ? (rows.first.flatMap { i < $0.count ? $0[i] : nil } ?? "") : ""
        let sampleRow = rows.dropFirst(profile.hasHeader ? 1 : 0).first
        let sample = sampleRow.flatMap { i < $0.count ? $0[i] : nil } ?? ""
        let title = head.isEmpty ? "Colonne \(i + 1)" : head
        return sample.isEmpty ? title : "\(title) — \(sample.prefix(24))"
    }

    private func columnPicker(_ binding: Binding<Int>) -> some View {
        Picker("", selection: binding) {
            ForEach(0..<max(width, 1), id: \.self) { Text(columnName($0)).tag($0) }
        }
        .labelsHidden().frame(width: 260)
    }

    private func optionalColumnPicker(_ binding: Binding<Int?>, allowsNone: Bool) -> some View {
        Picker("", selection: binding) {
            if allowsNone { Text("—").tag(Int?.none) }
            ForEach(0..<max(width, 1), id: \.self) { Text(columnName($0)).tag(Int?.some($0)) }
        }
        .labelsHidden().frame(width: 260)
    }

    /// Élément `index` d'une liste de colonnes, vu comme une colonne facultative.
    private func listBinding(_ path: WritableKeyPath<StatementProfile, [Int]>, at index: Int) -> Binding<Int?> {
        Binding(get: { index < profile[keyPath: path].count ? profile[keyPath: path][index] : nil },
                set: { value in
                    var list = profile[keyPath: path]
                    while list.count <= index { list.append(-1) }
                    list[index] = value ?? -1
                    profile[keyPath: path] = list.filter { $0 >= 0 }
                })
    }

    private func preview(_ lines: [ImportLine]) -> some View {
        let p = theme.palette
        return VStack(spacing: 0) {
            ForEach(Array(lines.prefix(8).enumerated()), id: \.offset) { i, l in
                HStack {
                    Text(Day.format(l.date)).monospacedDigit().frame(width: 70, alignment: .leading)
                    Text(l.payee).lineLimit(1).frame(width: 260, alignment: .leading)
                    Text(l.memo).lineLimit(1).foregroundStyle(p.registerSecondaryText.color).frame(maxWidth: .infinity, alignment: .leading)
                    Text(Money.format(l.amountCents, currency: true)).monospacedDigit()
                        .foregroundStyle((l.amountCents < 0 ? p.debit : p.credit).color).frame(width: 110, alignment: .trailing)
                }
                .font(theme.font(12))
                .padding(.horizontal, 8).padding(.vertical, 3)
                .background((i % 2 == 0 ? p.paperAlt : p.paper).color)
            }
            if lines.isEmpty {
                Text("Aucune ligne lisible avec ces colonnes.").foregroundStyle(p.registerSecondaryText.color).padding(12)
            }
        }
        .background(PaperBackground())
        .frame(minHeight: 120, alignment: .top)
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        guard let data = try? Data(contentsOf: fileURL), let decoded = CSVText.decode(data) else {
            error = "Fichier illisible."
            return
        }
        text = decoded
        let sep = CSVText.guessSeparator(decoded)
        rows = CSVText.parse(decoded, separator: sep)
        profile = StatementProfile.guess(rows, separator: sep)
        accountKey = selectableAccounts.first?.key ?? ""
        applySavedProfile()
    }

    /// Profil mémorisé du compte, s'il convient à ce fichier (même séparateur, colonnes présentes, lignes lisibles).
    private func applySavedProfile() {
        guard let saved = StatementProfile.load(forAccount: accountKey), saved.separator == profile.separator,
              saved.dateColumn < width, !StatementProfile.lines(rows, profile: saved).lines.isEmpty else { return }
        profile = saved
    }

    private func reparse() {
        rows = CSVText.parse(text, separator: profile.separatorCharacter)
    }

    private func start(_ lines: [ImportLine]) {
        guard let account else { return }
        do {
            try context.save()
            try ImportInbox.backup(context: context, reason: "avant-import-releve")
            let r = try ImportInbox.stage(lines, into: account, origin: .file, context: context)
            profile.save(forAccount: account.key)
            var parts = ["\(r.added) ligne(s) ajoutée(s) dans « À valider » de \(account.name)"]
            if r.alreadyKnown > 0 { parts.append("\(r.alreadyKnown) déjà connue(s)") }
            if r.matches > 0 { parts.append("\(r.matches) à rapprocher d'une saisie") }
            if r.duplicates > 0 { parts.append("\(r.duplicates) doublon(s) probable(s)") }
            onDone(parts.joined(separator: ", ") + ".")
            dismiss()
        } catch {
            self.error = "Rien n'a été importé : \(error.localizedDescription)"
        }
    }
}
```

- [ ] **Step 4 : le bouton dans Importer**

Dans `MacMoney/Views/Import/ImportView.swift` :
- états : `@State private var statementURL: URL?` et `@State private var statementResult: String?` ;
- en tête du `VStack` principal, avant `ThemedTitle(text: "Reprendre les données d'iCompta")` :

```swift
            ThemedTitle(text: "Importer un relevé bancaire")
            Text("Fichier CSV exporté depuis le site ou l'application de votre banque. Les lignes vont dans « À valider » du compte choisi ; les lignes déjà importées sont reconnues.")
            HStack {
                Button("Choisir un relevé…", action: chooseStatement).buttonStyle(ThemedButtonStyle(prominent: true))
                    .disabled(running || accounts.isEmpty)
                if let statementResult { Text(statementResult).foregroundStyle(p.credit.color) }
            }
            Divider().padding(.vertical, 6)
```

- modifier : `.sheet(item: Binding(get: { statementURL.map(IdentifiedURL.init) }, set: { statementURL = $0?.url })) { StatementImportSheet(fileURL: $0.url, onDone: { statementResult = $0 }) }` sur la vue (après `.confirmationDialog`) ;
- fonction :

```swift
    private func chooseStatement() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.commaSeparatedText, .plainText, .init(filenameExtension: "csv") ?? .data]
        panel.allowsOtherFileTypes = true
        if panel.runModal() == .OK, let url = panel.url { statementResult = nil; statementURL = url }
    }
```

- en fin de fichier :

```swift
private struct IdentifiedURL: Identifiable {
    var url: URL
    var id: String { url.path }
}
```

- [ ] **Step 5 : vérifier le succès**

Run : `scripts/test.sh -only-testing:MacMoneyTests/ScreenSmokeTests`, puis `scripts/test.sh` → `TESTS OK`.

- [ ] **Step 6 : commit**

```bash
git add MacMoney/Views/Inbox/StatementImportSheet.swift MacMoney/Views/Import/ImportView.swift MacMoneyTests/ScreenSmokeTests.swift
git commit -m "Relevés : feuille d'import CSV (colonnes devinées et modifiables, aperçu) vers « À valider »

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 8 : Documentation, version, essai

**Files :**
- Modify : `project.yml`, `CHANGELOG.md`, `README.md`, `docs/GUIDE-UTILISATEUR.md`, `docs/ARCHITECTURE.md`

- [ ] **Step 1 : version et documentation**

- `project.yml` : `MARKETING_VERSION: "2.4"`, `CURRENT_PROJECT_VERSION: "5"`.
- `CHANGELOG.md`, en tête sous `# Journal des versions` :

```markdown
## 2.4 — décembre 2026 — Relevés et boîte « À valider »

- **import de relevés CSV** (Importer › Choisir un relevé…) : colonnes devinées d'après les titres
  (français, néerlandais, anglais) ou les valeurs, modifiables, mémorisées par compte ; aperçu avant
  import ; sauvegarde automatique de la base avant chaque import ;
- **boîte « À valider »** en tête du registre, avec un badge dans la barre latérale : Valider (entre
  au registre, pointée), Rapprocher (pointe l'opération déjà saisie), Ignorer (mémorisé), Tout valider ;
  bénéficiaire et catégorie modifiables avant validation ;
- lignes déjà importées reconnues (réimporter un relevé qui chevauche le précédent n'ajoute rien),
  doublons probables signalés ;
- **règles d'import** (écran Règles) : renommer le bénéficiaire et proposer une catégorie selon le
  libellé ; création depuis une ligne « À valider » (clic droit).
```

- `README.md` : après la phrase sur les billets : « Import de relevés CSV dans une boîte « À valider » par compte, règles d'import. »
- `docs/GUIDE-UTILISATEUR.md` : nouvelle section avant `## Importer iCompta` :

```markdown
## Relevés bancaires et boîte « À valider »

**Importer › Choisir un relevé…** ouvre un fichier CSV exporté depuis votre banque. Choisissez le
compte ; les colonnes (date, montant ou débit / crédit, bénéficiaire, communication, référence) sont
devinées : corrigez-les si l'aperçu est faux. Elles sont retenues pour ce compte. « Mettre dans
« À valider » » range les lignes en tête du registre du compte (une sauvegarde de la base est faite
avant) ; le nombre de lignes en attente s'affiche dans la barre latérale.

Pour chaque ligne :
- **Valider** : elle entre au registre, pointée, avec le bénéficiaire et la catégorie affichés
  (modifiables ; « [Compte] » pour un virement) ;
- **Rapprocher** (si une opération non pointée, saisie à la main, a le même montant à 5 jours près) :
  cette opération est pointée, aucune n'est créée ;
- **Ignorer** : la ligne disparaît et ne reviendra pas aux imports suivants.

« Tout valider » traite les lignes sans alerte. « Doublon probable » signale une opération déjà au
registre (même montant, dates proches, bénéficiaire ressemblant). Réimporter un relevé qui chevauche
le précédent n'ajoute que les nouvelles lignes.

### Règles

L'écran **Règles** liste les règles d'import : si le libellé ou la communication contient le motif
(sans tenir compte des majuscules ni des accents), le bénéficiaire est renommé et la catégorie
proposée. La première règle active dans l'ordre l'emporte (flèches pour réordonner). Sans règle, la
dernière catégorie utilisée pour ce bénéficiaire est proposée. Clic droit sur une ligne « À valider »
› « Créer une règle… » ; une règle enregistrée s'applique aussitôt aux lignes en attente.
```

- `docs/ARCHITECTURE.md` : sous `Logic/` ajouter `CSVText.swift  lecture CSV`, `StatementProfile.swift  colonnes d'un relevé, lignes`, `ImportPipeline.swift  chaîne d'import (empreintes, doublons, rapprochement, règles)` ; sous `Services/` ajouter `ImportInbox.swift  boîte « À valider »` ; sous `Views/` ajouter `Inbox/  section « À valider », import de relevé` et `Rules/  écran Règles`.

- [ ] **Step 2 : essai visuel sur données fictives**

Test temporaire **non commité** `MacMoneyTests/ZZEssaiRenduTests.swift` (extension de `ScreenSmokeTests`) : rendus PNG dans le dossier scratchpad de `InboxSection` (trois lignes : simple, à rapprocher, doublon probable), `StatementImportSheet` sur un CSV fictif, `RulesView` avec deux règles, en Livre coloré clair et macOS sombre. Regarder (rien ne déborde, alertes lisibles), corriger, puis **supprimer le fichier**.

- [ ] **Step 3 : tests complets et commit**

Run : `scripts/test.sh` → `TESTS OK` ; `git status --short` ne montre pas `ZZEssaiRenduTests.swift`.

```bash
git add project.yml CHANGELOG.md README.md docs/GUIDE-UTILISATEUR.md docs/ARCHITECTURE.md
git commit -m "Relevés et « À valider » : documentation, version 2.4

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

- [ ] **Step 4 : installation — seulement avec l'accord de l'utilisateur.**
