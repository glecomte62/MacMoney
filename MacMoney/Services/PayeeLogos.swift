import AppKit
import Observation
import SwiftData

/// Logos des bénéficiaires pour l'affichage : chargés une fois, choix gardé par libellé, recherches automatiques
/// (annuaire des enseignes) groupées puis enregistrées en une fois. Écrit dans son propre contexte : n'enregistre
/// jamais une saisie en cours de l'utilisateur.
@MainActor @Observable
final class PayeeLogos {
    enum Logo {
        case image(NSImage)
        case symbol(String)
    }

    /// Lu par chaque accès : les vues sont redessinées quand les logos changent.
    private(set) var version = 0
    @ObservationIgnored private var container: ModelContainer?
    @ObservationIgnored private var entries: [PayeeLogoMatch.Entry] = []
    @ObservationIgnored private var logos: [String: Logo] = [:]
    @ObservationIgnored private var resolved: [String: Logo] = [:]
    @ObservationIgnored private var resolvedNone: Set<String> = []
    @ObservationIgnored private var inFlight: Set<String> = []
    @ObservationIgnored private var fetched: [(merchant: MerchantDirectory.Merchant, data: Data?)] = []
    /// Recherche du logo d'un site ; nil = jamais de recherche automatique.
    @ObservationIgnored private let fetcher: ((String) async -> Data?)?
    /// Recherches automatiques terminées et enregistrées (tests).
    @ObservationIgnored var onBatchSaved: (() -> Void)?

    init(fetcher: ((String) async -> Data?)? = { await BankLogo.find(domain: $0, fetch: BankLogo.fetchFromNetwork) }) {
        self.fetcher = fetcher
    }

    func attach(_ container: ModelContainer) {
        self.container = container
        reload()
    }

    func reload() {
        guard let container else { return }
        let all = (try? ModelContext(container).fetch(FetchDescriptor<PayeeLogo>())) ?? []
        entries = all.map {
            PayeeLogoMatch.Entry(id: $0.uid.uuidString, pattern: $0.pattern, domain: $0.domain, hasImage: $0.imageData != nil,
                                 symbolName: $0.symbolName, isManual: $0.isManual, isDisabled: $0.isDisabled, lastAttempt: $0.lastAttempt)
        }
        logos = [:]
        for l in all {
            if let data = l.imageData, let image = NSImage(data: data) { logos[l.uid.uuidString] = .image(image) }
            else if let s = l.symbolName { logos[l.uid.uuidString] = .symbol(s) }
        }
        resolved = [:]
        resolvedNone = []
        version += 1
    }

    /// Premier libellé de la liste qui a un logo (ex. bénéficiaire renommé puis libellé de la banque).
    func logo(for payees: [String]) -> Logo? {
        for p in payees where !p.isEmpty {
            if let l = logo(for: p) { return l }
        }
        return nil
    }

    func logo(for payee: String) -> Logo? {
        _ = version
        let key = ImportPipeline.normalize(payee)
        if let l = resolved[key] { return l }
        if resolvedNone.contains(key) { return nil }
        var result: Logo?
        switch PayeeLogoMatch.resolve(payee: key, entries: entries, today: Date()) {
        case .show(let id): result = logos[id]
        case .none: result = nil
        case .fetch(let merchant): schedule(merchant)
        }
        if let result { resolved[key] = result } else { resolvedNone.insert(key) }
        return result
    }

    private func schedule(_ merchant: MerchantDirectory.Merchant) {
        guard let fetcher, container != nil, inFlight.insert(merchant.domain).inserted else { return }
        Task {
            let data = await fetcher(merchant.domain)
            self.finish(merchant, data: data)
        }
    }

    private func finish(_ merchant: MerchantDirectory.Merchant, data: Data?) {
        fetched.append((merchant, data))
        inFlight.remove(merchant.domain)
        guard inFlight.isEmpty, let container else { return }
        let ctx = ModelContext(container)
        let existing = (try? ctx.fetch(FetchDescriptor<PayeeLogo>(predicate: #Predicate { !$0.isManual }))) ?? []
        for (m, data) in fetched {
            let record = existing.first { $0.domain == m.domain } ?? {
                let r = PayeeLogo(pattern: ImportPipeline.normalize(m.keywords[0]), domain: m.domain, isManual: false)
                ctx.insert(r)
                return r
            }()
            if let data { record.imageData = data }
            record.lastAttempt = Date()
        }
        fetched = []
        try? ctx.save()
        reload()
        onBatchSaved?()
    }

    /// Réglage manuel existant pour ce mot repère.
    func manual(pattern: String) -> PayeeLogo? {
        guard let container else { return nil }
        let key = ImportPipeline.normalize(pattern)
        return try? ModelContext(container).fetch(FetchDescriptor<PayeeLogo>(predicate: #Predicate { $0.isManual && $0.pattern == key })).first
    }

    enum LogoError: LocalizedError, Equatable {
        case emptyPattern, nothingChosen, unavailable
        var errorDescription: String? {
            switch self {
            case .emptyPattern: "Indiquez le mot repère (un mot du libellé)."
            case .nothingChosen: "Choisissez un logo, une image, un symbole ou « Pas de logo »."
            case .unavailable: "Les logos ne sont pas disponibles."
            }
        }
    }

    /// Crée ou remplace le réglage manuel du mot repère.
    func setManual(pattern: String, domain: String, imageData: Data?, symbolName: String?, disabled: Bool) throws {
        guard let container else { throw LogoError.unavailable }
        let key = ImportPipeline.normalize(pattern)
        guard !key.isEmpty else { throw LogoError.emptyPattern }
        guard disabled || imageData != nil || symbolName != nil else { throw LogoError.nothingChosen }
        let ctx = ModelContext(container)
        let record = (try? ctx.fetch(FetchDescriptor<PayeeLogo>(predicate: #Predicate { $0.isManual && $0.pattern == key })).first) ?? {
            let r = PayeeLogo(pattern: key, domain: "", isManual: true)
            ctx.insert(r)
            return r
        }()
        record.domain = BankLogo.normalizeDomain(domain) ?? ""
        record.imageData = disabled ? nil : imageData
        record.symbolName = disabled || imageData != nil ? nil : symbolName
        record.isDisabled = disabled
        try ctx.save()
        reload()
    }

    /// Retire le réglage manuel : l'annuaire reprend la main.
    func removeManual(pattern: String) throws {
        guard let container else { throw LogoError.unavailable }
        let key = ImportPipeline.normalize(pattern)
        let ctx = ModelContext(container)
        for r in try ctx.fetch(FetchDescriptor<PayeeLogo>(predicate: #Predicate { $0.isManual && $0.pattern == key })) { ctx.delete(r) }
        try ctx.save()
        reload()
    }
}
