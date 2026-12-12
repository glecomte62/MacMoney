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
