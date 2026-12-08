import Foundation

/// An entity's last known state, as the widgets draw it. Kept in the App Group (`WidgetStateCache`) so a widget
/// renders at once – and offline – before (or without) asking the server.
struct WidgetEntityState: Codable, Hashable {
    let id: String
    var state: String
    var attributes: [String: JSON]
    var lastChanged: Date
    var displayPrecision: Int?
    /// When it came from the server (or the app's socket).
    var fetched: Date

    init(_ e: EntityModel, fetched: Date = Date()) {
        id = e.id
        state = e.state
        attributes = e.attributes
        lastChanged = e.lastChanged
        displayPrecision = e.displayPrecision
        self.fetched = fetched
    }

    /// A model for the shared formatting (`Format`, `Icons`).
    var model: EntityModel {
        let e = EntityModel(id: id)
        e.exists = true
        e.state = state
        e.attributes = attributes
        e.lastChanged = lastChanged
        e.lastUpdated = lastChanged
        e.displayPrecision = displayPrecision
        return e
    }
}

/// What a widget tile shows: the cached state if any, else the catalog's name and icon.
struct WidgetItem: Identifiable, Hashable {
    let id: String
    var name: String
    var symbol: String
    var state: WidgetEntityState?
    /// Turned off in Profile → Siri, Widgets & Shortcuts: no state, no action.
    var enabled = true

    init(id: String, name: String, symbol: String, state: WidgetEntityState?, enabled: Bool = true) {
        self.id = id
        self.name = name
        self.symbol = symbol
        self.state = state
        self.enabled = enabled
    }

    @MainActor
    init(_ item: EntityCatalog.Item, state: WidgetEntityState?, enabled: Bool = true) {
        self.init(id: item.id, name: item.name, symbol: item.symbol, state: enabled ? state : nil, enabled: enabled)
        guard enabled else { return }
        if let state {
            let e = state.model
            name = e.name
            symbol = Icons.symbol(mdi: e.icon, entity: e)
        }
    }

    var domain: String { String(id.split(separator: ".").first ?? "") }

    /// Toggle semantics: on = what `EntityService.turnOn` leads to (light on, lock unlocked, cover open).
    var isOn: Bool {
        guard let e = state?.model else { return false }
        if e.domain == "climate" { return !e.isUnavailable && e.state != "off" }
        return Format.isActive(e)
    }

    var isUnavailable: Bool { state?.model.isUnavailable ?? true }

    /// Scenes, scripts, buttons: a tap runs them, there is no on / off.
    var isAction: Bool { WidgetDomains.actions.contains(domain) }

    /// Unlocking a lock / opening a cover: only on an unlocked phone (Face ID / passcode).
    var isGuarded: Bool { WidgetDomains.guarded.contains(domain) }
}

enum WidgetDomains {
    /// On / off from a widget or Control Center.
    static let toggles: Set<String> = ["light", "switch", "input_boolean", "fan", "lock", "cover", "media_player",
                                       "climate", "siren", "humidifier", "automation"]
    /// Run with a tap.
    static let actions: Set<String> = ["scene", "script", "button", "input_button"]
    /// Turning these "on" opens something (`EntityService.isSensitive`): their widget actions need an unlocked phone (Face ID / passcode).
    static let guarded: Set<String> = ["lock", "cover"]
}

/// `widget-states.json` in the App Group: the last known state of every entity a widget / control shows.
/// The extension adds the entities it is asked for; the app keeps them current while its socket is up (`WidgetSync`).
/// Readable while locked after the first unlock, like the token.
@MainActor
enum WidgetStateCache {
    private struct File: Codable {
        var states: [String: WidgetEntityState] = [:]
        /// When a widget last asked for the entity: ones no widget wants for a while are dropped.
        var requested: [String: Date] = [:]
    }

    private static var url: URL { AppGroup.container.appendingPathComponent("widget-states.json") }
    private static let keep: TimeInterval = 3 * 24 * 3600

    private static func read() -> File {
        (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode(File.self, from: $0) } ?? File()
    }

    private static func write(_ f: File) {
        do { try AppGroup.write(try JSONEncoder().encode(f), to: url) }
        catch { print("WidgetStateCache: save failed: \(error)") }
    }

    static func load() -> [String: WidgetEntityState] { read().states }

    /// The entities some widget has asked for recently (what the app keeps current).
    static func tracked() -> Set<String> { Set(read().requested.keys) }

    /// A widget wants these: tracked from now on.
    static func request(_ ids: [String]) {
        var f = read()
        let now = Date()
        for id in ids { f.requested[id] = now }
        f.requested = f.requested.filter { now.timeIntervalSince($0.value) < keep }
        f.states = f.states.filter { f.requested[$0.key] != nil }
        write(f)
    }

    /// New states for tracked entities (others are ignored).
    static func store(_ states: [WidgetEntityState]) {
        guard !states.isEmpty else { return }
        var f = read()
        for s in states where f.requested[s.id] != nil { f.states[s.id] = s }
        write(f)
    }

    /// Right after a widget / control action, before the server's answer is in.
    static func optimistic(_ id: String, state: String) {
        var f = read()
        guard var s = f.states[id] else { return }
        s.state = state
        s.lastChanged = Date()
        f.states[id] = s
        write(f)
    }

    /// Sign out: nothing of the old account stays on the home screen.
    static func clear() {
        try? FileManager.default.removeItem(at: url)
    }
}
