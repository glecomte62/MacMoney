import Foundation

/// Lecture minimale d'un classeur Excel (.xlsx / .xlsm) : valeurs des cellules par feuille. Le fichier est
/// décompressé dans un dossier temporaire (outil système `ditto`), seul le XML est lu : les macros ne sont
/// jamais exécutées.
enum XLSXReader {
    enum Value: Equatable {
        case text(String)
        case number(Double)

        var text: String? { if case .text(let s) = self { s } else { nil } }
        var number: Double? { if case .number(let d) = self { d } else { nil } }
    }

    typealias Sheet = [String: Value]

    enum ReadError: Error, LocalizedError {
        case unzip, missing(String)
        var errorDescription: String? {
            switch self {
            case .unzip: "Le classeur n'a pas pu être ouvert (fichier Excel illisible)."
            case .missing(let p): "Le classeur est incomplet (\(p))."
            }
        }
    }

    /// Feuilles par nom.
    static func read(_ url: URL) throws -> [String: Sheet] {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent("xlsx-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: dir) }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        p.arguments = ["-x", "-k", url.path, dir.path]
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        try p.run()
        p.waitUntilExit()
        guard p.terminationStatus == 0 else { throw ReadError.unzip }

        let shared = (try? Data(contentsOf: dir.appendingPathComponent("xl/sharedStrings.xml"))).map(SharedStrings.parse) ?? []
        guard let wb = try? Data(contentsOf: dir.appendingPathComponent("xl/workbook.xml")) else { throw ReadError.missing("workbook") }
        let rels = (try? Data(contentsOf: dir.appendingPathComponent("xl/_rels/workbook.xml.rels"))).map(Relations.parse) ?? [:]
        var out: [String: Sheet] = [:]
        for (name, rid) in Workbook.parse(wb) {
            guard var target = rels[rid] else { continue }
            if target.hasPrefix("/") { target.removeFirst() } else { target = "xl/" + target }
            guard let data = try? Data(contentsOf: dir.appendingPathComponent(target)) else { continue }
            out[name] = Cells.parse(data, shared: shared)
        }
        return out
    }

    /// « B12 » → (colonne « B », ligne 12).
    static func split(_ ref: String) -> (column: String, row: Int)? {
        let letters = ref.prefix { $0.isLetter }
        guard let row = Int(ref.dropFirst(letters.count)), !letters.isEmpty else { return nil }
        return (String(letters), row)
    }

    // MARK: - Analyseurs XML

    private final class SharedStrings: NSObject, XMLParserDelegate {
        var items: [String] = []
        var current = ""
        var inSI = false, inT = false
        static func parse(_ data: Data) -> [String] {
            let d = SharedStrings(); let p = XMLParser(data: data); p.delegate = d; p.parse(); return d.items
        }
        func parser(_ parser: XMLParser, didStartElement e: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String] = [:]) {
            if e == "si" { inSI = true; current = "" } else if e == "t" && inSI { inT = true }
        }
        func parser(_ parser: XMLParser, foundCharacters string: String) { if inT { current += string } }
        func parser(_ parser: XMLParser, didEndElement e: String, namespaceURI: String?, qualifiedName: String?) {
            if e == "t" { inT = false } else if e == "si" { items.append(current); inSI = false }
        }
    }

    private final class Workbook: NSObject, XMLParserDelegate {
        var sheets: [(String, String)] = []
        static func parse(_ data: Data) -> [(String, String)] {
            let d = Workbook(); let p = XMLParser(data: data); p.delegate = d; p.parse(); return d.sheets
        }
        func parser(_ parser: XMLParser, didStartElement e: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String] = [:]) {
            guard e == "sheet", let name = attributes["name"], let rid = attributes["r:id"] else { return }
            sheets.append((name, rid))
        }
    }

    private final class Relations: NSObject, XMLParserDelegate {
        var map: [String: String] = [:]
        static func parse(_ data: Data) -> [String: String] {
            let d = Relations(); let p = XMLParser(data: data); p.delegate = d; p.parse(); return d.map
        }
        func parser(_ parser: XMLParser, didStartElement e: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String] = [:]) {
            if e == "Relationship", let id = attributes["Id"], let target = attributes["Target"] { map[id] = target }
        }
    }

    private final class Cells: NSObject, XMLParserDelegate {
        let shared: [String]
        var cells: Sheet = [:]
        var ref = "", type = "", text = ""
        var inValue = false, inInline = false
        init(shared: [String]) { self.shared = shared }
        static func parse(_ data: Data, shared: [String]) -> Sheet {
            let d = Cells(shared: shared); let p = XMLParser(data: data); p.delegate = d; p.parse(); return d.cells
        }
        func parser(_ parser: XMLParser, didStartElement e: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String] = [:]) {
            switch e {
            case "c": ref = attributes["r"] ?? ""; type = attributes["t"] ?? ""; text = ""
            case "v": inValue = true
            case "t": if type == "inlineStr" { inInline = true }
            default: break
            }
        }
        func parser(_ parser: XMLParser, foundCharacters string: String) { if inValue || inInline { text += string } }
        func parser(_ parser: XMLParser, didEndElement e: String, namespaceURI: String?, qualifiedName: String?) {
            switch e {
            case "v": inValue = false
            case "t": inInline = false
            case "c":
                guard !ref.isEmpty, !text.isEmpty else { return }
                switch type {
                case "s": if let i = Int(text), shared.indices.contains(i) { cells[ref] = .text(shared[i]) }
                case "inlineStr", "str": cells[ref] = .text(text)
                case "b", "e": break
                default: if let d = Double(text) { cells[ref] = .number(d) }
                }
            default: break
            }
        }
    }
}
