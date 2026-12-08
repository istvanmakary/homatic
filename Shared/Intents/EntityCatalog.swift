import AppIntents
import Foundation

/// The entities Siri / Shortcuts and the widget pickers can pick from, saved after every connect: listing them must be
/// fast and work without the app (or the server) being up. Only names, ids and icons – no states, no secrets.
/// In the App Group, so the widget extension reads the same file.
@MainActor
enum EntityCatalog {
    struct Item: Codable, Hashable {
        let id: String
        let name: String
        /// SF Symbol (`Icons`).
        let symbol: String

        var domain: String { String(id.split(separator: ".").first ?? "") }

        init(id: String, name: String, symbol: String) {
            self.id = id
            self.name = name
            self.symbol = symbol
        }

        /// Nil for domains Siri has nothing to do with.
        init?(_ e: EntityModel) {
            guard EntityCatalog.domains.contains(e.domain) else { return nil }
            // The resting state's icon: a light switching on must not count as a catalog change.
            let resting = e.snapshot(state: e.domain == "lock" ? "locked" : "off")
            self.init(id: e.id, name: e.name, symbol: Icons.symbol(mdi: e.icon, entity: resting))
        }
    }

    /// Everything the Siri settings offer; which of them Siri may use is `SiriExposure`.
    nonisolated static let domains = Set(SiriCategory.all.flatMap(\.domains))

    private static var cached: [Item]?

    private static var url: URL { AppGroup.container.appendingPathComponent("siri-catalog.json") }
    /// Where builds before the widgets kept it (the app's own container).
    private static var legacyURL: URL { URL.applicationSupportDirectory.appendingPathComponent("siri-catalog.json") }

    /// Set by the app: Siri relearns the entity names in the phrases.
    static var didChange: (() -> Void)?

    static func load() -> [Item] {
        if let cached { return cached }
        if url != legacyURL, !FileManager.default.fileExists(atPath: url.path),
           let old = try? Data(contentsOf: legacyURL), (try? AppGroup.write(old, to: url)) != nil {
            try? FileManager.default.removeItem(at: legacyURL)
        }
        let items = (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode([Item].self, from: $0) } ?? []
        cached = items
        return items
    }

    /// Writes only when something changed, then lets Siri relearn the entity names in the phrases.
    static func save(_ items: [Item]) {
        guard items != load() else { return }
        cached = items
        do {
            try AppGroup.write(try JSONEncoder().encode(items), to: url)
        } catch {
            print("EntityCatalog: save failed: \(error)")
        }
        didChange?()
    }

    /// Sign out: the next account's entities come with its first connect.
    static func clear() {
        cached = []
        try? FileManager.default.removeItem(at: url)
        didChange?()
    }

    /// The entities the user turned on for Siri (`SiriExposure`).
    static func exposed() async throws -> [Item] {
        let exposure = SiriExposure.load()
        return try await loadOrFetch().filter { exposure.isExposed($0.id) }
    }

    /// Never opened since installing this version: build it from the server once.
    static func loadOrFetch() async throws -> [Item] {
        let items = load()
        if !items.isEmpty { return items }
        let fetched = try await HAQuickClient.allStates().compactMap(Item.init).sorted { $0.id < $1.id }
        save(fetched)
        return fetched
    }

    // MARK: - Matching

    /// Case-, accent- and separator-blind: "Nappali lámpa", "nappali lampa" and "nappali_lampa" are the same.
    static func fold(_ s: String) -> String {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
            .replacingOccurrences(of: "_", with: " ")
    }

    /// Every word of `query` in the name or the entity id; exact and prefix matches first.
    static func search(_ query: String, in items: [Item]) -> [Item] {
        let q = fold(query).trimmingCharacters(in: .whitespacesAndNewlines)
        let words = q.split(whereSeparator: \.isWhitespace).map(String.init)
        guard !words.isEmpty else { return items }
        func rank(_ i: Item) -> Int? {
            let name = fold(i.name), id = fold(i.id)
            guard words.allSatisfy({ name.contains($0) || id.contains($0) }) else { return nil }
            return name == q ? 0 : name.hasPrefix(q) ? 1 : 2
        }
        return items.compactMap { i in rank(i).map { (i, $0) } }.sorted { $0.1 < $1.1 }.map(\.0)
    }
}
