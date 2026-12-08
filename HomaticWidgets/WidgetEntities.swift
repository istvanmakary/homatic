import AppIntents
import Foundation

// The entity pickers of Edit Widget / the control's settings: the catalog (`EntityCatalog`, saved by the app), only
// what is turned on in Profile → Siri, Widgets & Shortcuts (`SiriExposure` – the same list as Siri's).
// One type per kind of widget, so each picker only offers what that widget can do.

@MainActor
enum CatalogPicker {
    /// The turned-on part of the saved catalog (built from the server once if the app hasn't saved one yet).
    static func items(_ domains: Set<String>?) async -> [EntityCatalog.Item] {
        let all = (try? await EntityCatalog.exposed()) ?? []
        guard let domains else { return all }
        return all.filter { domains.contains($0.domain) }
    }

    /// Saved widgets keep resolving for entities no longer in the catalog or turned off (they then show
    /// "not turned on", `WidgetLoader`).
    static func resolve(_ ids: [String]) -> [EntityCatalog.Item] {
        let byID = Dictionary(EntityCatalog.load().map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        return ids.filter { $0.contains(".") }.map { byID[$0] ?? EntityCatalog.Item(id: $0, name: $0, symbol: "square.grid.2x2") }
    }

    static func search(_ query: String, _ domains: Set<String>?) async -> [EntityCatalog.Item] {
        EntityCatalog.search(query, in: await items(domains))
    }

    nonisolated static func display(_ item: (id: String, name: String, symbol: String)) -> DisplayRepresentation {
        DisplayRepresentation(title: "\(item.name)", subtitle: "\(item.id)", image: .init(systemName: item.symbol))
    }
}

/// Something with on / off: lights, switches, fans… (locks and covers: `GuardedEntity`).
struct ToggleEntity: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Device"
    static var defaultQuery = ToggleEntityQuery()
    static let domains = WidgetDomains.toggles.subtracting(WidgetDomains.guarded)

    let id: String
    let name: String
    let symbol: String

    init(_ item: EntityCatalog.Item) { id = item.id; name = item.name; symbol = item.symbol }

    var domain: String { String(id.split(separator: ".").first ?? "") }
    var displayRepresentation: DisplayRepresentation { CatalogPicker.display((id, name, symbol)) }
}

struct ToggleEntityQuery: EntityStringQuery {
    @MainActor func entities(for identifiers: [String]) async throws -> [ToggleEntity] {
        CatalogPicker.resolve(identifiers).map(ToggleEntity.init)
    }
    @MainActor func suggestedEntities() async throws -> [ToggleEntity] {
        await CatalogPicker.items(ToggleEntity.domains).map(ToggleEntity.init)
    }
    @MainActor func entities(matching string: String) async throws -> [ToggleEntity] {
        await CatalogPicker.search(string, ToggleEntity.domains).map(ToggleEntity.init)
    }
}

/// Locks and covers: their controls ask to unlock the phone first.
struct GuardedEntity: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Lock or cover"
    static var defaultQuery = GuardedEntityQuery()
    static let domains = WidgetDomains.guarded

    let id: String
    let name: String
    let symbol: String

    init(_ item: EntityCatalog.Item) { id = item.id; name = item.name; symbol = item.symbol }

    var displayRepresentation: DisplayRepresentation { CatalogPicker.display((id, name, symbol)) }
}

struct GuardedEntityQuery: EntityStringQuery {
    @MainActor func entities(for identifiers: [String]) async throws -> [GuardedEntity] {
        CatalogPicker.resolve(identifiers).map(GuardedEntity.init)
    }
    @MainActor func suggestedEntities() async throws -> [GuardedEntity] {
        await CatalogPicker.items(GuardedEntity.domains).map(GuardedEntity.init)
    }
    @MainActor func entities(matching string: String) async throws -> [GuardedEntity] {
        await CatalogPicker.search(string, GuardedEntity.domains).map(GuardedEntity.init)
    }
}

/// Run with a tap: scenes, scripts, buttons.
struct ActionEntity: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Scene or script"
    static var defaultQuery = ActionEntityQuery()
    static let domains = WidgetDomains.actions

    let id: String
    let name: String
    let symbol: String

    init(_ item: EntityCatalog.Item) { id = item.id; name = item.name; symbol = item.symbol }

    var domain: String { String(id.split(separator: ".").first ?? "") }
    var displayRepresentation: DisplayRepresentation { CatalogPicker.display((id, name, symbol)) }
}

struct ActionEntityQuery: EntityStringQuery {
    @MainActor func entities(for identifiers: [String]) async throws -> [ActionEntity] {
        CatalogPicker.resolve(identifiers).map(ActionEntity.init)
    }
    @MainActor func suggestedEntities() async throws -> [ActionEntity] {
        await CatalogPicker.items(ActionEntity.domains).map(ActionEntity.init)
    }
    @MainActor func entities(matching string: String) async throws -> [ActionEntity] {
        await CatalogPicker.search(string, ActionEntity.domains).map(ActionEntity.init)
    }
}

/// A switches widget tile: on / off, or run with a tap.
struct SwitchEntity: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Device"
    static var defaultQuery = SwitchEntityQuery()
    static let domains = WidgetDomains.toggles.union(WidgetDomains.actions)

    let id: String
    let name: String
    let symbol: String

    init(_ item: EntityCatalog.Item) { id = item.id; name = item.name; symbol = item.symbol }

    var displayRepresentation: DisplayRepresentation { CatalogPicker.display((id, name, symbol)) }
}

struct SwitchEntityQuery: EntityStringQuery {
    @MainActor func entities(for identifiers: [String]) async throws -> [SwitchEntity] {
        CatalogPicker.resolve(identifiers).map(SwitchEntity.init)
    }
    @MainActor func suggestedEntities() async throws -> [SwitchEntity] {
        await CatalogPicker.items(SwitchEntity.domains).map(SwitchEntity.init)
    }
    @MainActor func entities(matching string: String) async throws -> [SwitchEntity] {
        await CatalogPicker.search(string, SwitchEntity.domains).map(SwitchEntity.init)
    }
}

/// Anything with a state worth showing: sensors first, then the rest.
struct SensorEntity: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Sensor or device"
    static var defaultQuery = SensorEntityQuery()

    let id: String
    let name: String
    let symbol: String

    init(_ item: EntityCatalog.Item) { id = item.id; name = item.name; symbol = item.symbol }

    var displayRepresentation: DisplayRepresentation { CatalogPicker.display((id, name, symbol)) }
}

struct SensorEntityQuery: EntityStringQuery {
    private static func sensorsFirst(_ items: [EntityCatalog.Item]) -> [EntityCatalog.Item] {
        let sensors: Set<String> = ["sensor", "binary_sensor"]
        return items.filter { sensors.contains($0.domain) } + items.filter { !sensors.contains($0.domain) }
    }
    @MainActor func entities(for identifiers: [String]) async throws -> [SensorEntity] {
        CatalogPicker.resolve(identifiers).map(SensorEntity.init)
    }
    @MainActor func suggestedEntities() async throws -> [SensorEntity] {
        Self.sensorsFirst(await CatalogPicker.items(nil)).map(SensorEntity.init)
    }
    @MainActor func entities(matching string: String) async throws -> [SensorEntity] {
        await CatalogPicker.search(string, nil).map(SensorEntity.init)
    }
}
