import AppIntents
import Foundation

/// A Home Assistant entity as Siri / Shortcuts see it. The id is the `entity_id`.
struct HAEntityAppEntity: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Device"
    static var defaultQuery = HAEntityQuery()

    let id: String
    let name: String
    let symbol: String

    init(_ item: EntityCatalog.Item) {
        id = item.id
        name = item.name
        symbol = item.symbol
    }

    var domain: String { String(id.split(separator: ".").first ?? "") }

    /// Siri hears Hungarian names through an English ear: the accent-free name and the entity id help it match.
    var displayRepresentation: DisplayRepresentation {
        let objectID = String(id.split(separator: ".").last ?? "").replacingOccurrences(of: "_", with: " ")
        var synonyms: [LocalizedStringResource] = []
        for s in [name.folding(options: .diacriticInsensitive, locale: nil), objectID] where s != name {
            synonyms.append("\(s)")
        }
        return DisplayRepresentation(title: "\(name)", subtitle: "\(id)", image: .init(systemName: symbol), synonyms: synonyms)
    }
}

struct HAEntityQuery: EntityStringQuery {
    /// Saved shortcuts keep resolving for entities no longer in the catalog – the server decides if they still exist,
    /// `SiriExposure` whether they may run.
    @MainActor
    func entities(for identifiers: [String]) async throws -> [HAEntityAppEntity] {
        let byID = Dictionary(EntityCatalog.load().map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        return identifiers.filter { $0.contains(".") }.map { id in
            HAEntityAppEntity(byID[id] ?? EntityCatalog.Item(id: id, name: id, symbol: "square.grid.2x2"))
        }
    }

    /// What Siri learns names from (also the Shortcuts picker): the ones turned on in the Siri settings.
    @MainActor
    func suggestedEntities() async throws -> [HAEntityAppEntity] {
        try await EntityCatalog.exposed().map(HAEntityAppEntity.init)
    }

    @MainActor
    func entities(matching string: String) async throws -> [HAEntityAppEntity] {
        EntityCatalog.search(string, in: try await EntityCatalog.exposed()).map(HAEntityAppEntity.init)
    }
}
