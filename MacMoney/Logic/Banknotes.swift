import Foundation

/// Billets originaux « Mac Money » (style Moderne) : valeurs, couleurs, libellés, liasse de l'accueil.
enum Banknotes {
    static let values = [5, 10, 20, 50, 100, 200, 500]

    static func mainColor(_ value: Int) -> UInt32 {
        switch value {
        case 5: 0x2F7F86
        case 10: 0x5B3F8C
        case 20: 0x3F6B4E
        case 50: 0x8C2F39
        case 100: 0x2C4A7A
        case 200: 0x8A6418
        case 500: 0x3A3A40
        default: 0x3F6B4E
        }
    }

    static func words(_ value: Int) -> String {
        switch value {
        case 5: "CINQ"
        case 10: "DIX"
        case 20: "VINGT"
        case 50: "CINQUANTE"
        case 100: "CENT"
        case 200: "DEUX CENTS"
        case 500: "CINQ CENTS"
        default: String(value)
        }
    }

    /// Mélange de deux couleurs « 0xRRGGBB » : t = 0 → a, t = 1 → b.
    static func mix(_ a: UInt32, _ b: UInt32, _ t: Double) -> UInt32 {
        func channel(_ shift: UInt32) -> UInt32 {
            let x = Double((a >> shift) & 0xFF), y = Double((b >> shift) & 0xFF)
            return UInt32((x + (y - x) * t).rounded()) << shift
        }
        return channel(16) | channel(8) | channel(0)
    }

    struct Colors: Equatable {
        /// Aplat et textes sur le fond pâle.
        var main: UInt32
        /// Fond du billet.
        var pale: UInt32
        /// Textes posés sur le fond pâle (plus clair que l'aplat en apparence sombre).
        var ink: UInt32
    }

    static func colors(_ value: Int, dark: Bool) -> Colors {
        let main = mainColor(value)
        if dark { return Colors(main: mix(main, 0xFFFFFF, 0.18), pale: mix(main, 0x1C1C1E, 0.72), ink: mix(main, 0xFFFFFF, 0.55)) }
        return Colors(main: main, pale: mix(main, 0xFFFFFF, 0.88), ink: main)
    }

    /// « MM 0050 3950 » : stable pour une valeur donnée.
    static func serial(_ value: Int) -> String {
        "MM " + String(format: "%04d", value % 10_000) + " " + String(format: "%04d", (value * 7_919 + 1_234) % 10_000)
    }

    /// 0 : total négatif ; puis 1 à 5 selon le total (en centimes).
    static func tier(totalCents: Int) -> Int {
        switch totalCents {
        case ..<0: 0
        case ..<100_000: 1
        case ..<500_000: 2
        case ..<2_000_000: 3
        case ..<10_000_000: 4
        default: 5
        }
    }

    /// Billets de la liasse, du dessous au-dessus.
    static func stackValues(tier: Int) -> [Int] {
        Array([10, 20, 50, 100, 200].prefix(min(max(tier, 1), 5)))
    }
}
