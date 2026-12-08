import AppIntents
import WidgetKit

/// States for the widgets: the App Group cache at once, then one REST round (local → remote) to refresh it.
/// No WebSocket here – a widget refresh must be short and cheap.
@MainActor
enum WidgetLoader {
    /// Widgets ask again after this long; the app pushes changes sooner while it runs (`WidgetSync`).
    static let refreshInterval: TimeInterval = 20 * 60

    struct Result {
        var states: [String: WidgetEntityState]
        var status: WidgetStatus
        /// Turned off in Profile → Siri, Widgets & Shortcuts since the widget was set up: not fetched, not shown.
        var disabled: Set<String> = []
    }

    /// Cached states only (previews, snapshots): no network.
    static func cached(_ ids: [String]) -> Result {
        let (allowed, disabled) = split(ids)
        let cache = WidgetStateCache.load()
        return Result(states: cache.filter { allowed.contains($0.key) },
                      status: Credentials.load() == nil ? .signedOut : .live, disabled: disabled)
    }

    static func load(_ ids: [String]) async -> Result {
        guard Credentials.load() != nil else { return Result(states: [:], status: .signedOut) }
        let (allowed, disabled) = split(ids)
        guard !allowed.isEmpty else { return Result(states: [:], status: .live, disabled: disabled) }
        WidgetStateCache.request(allowed)
        let cache = WidgetStateCache.load()
        do {
            let fresh = try await HAQuickClient.states(allowed).mapValues { WidgetEntityState($0) }
            WidgetStateCache.store(Array(fresh.values))
            return Result(states: cache.merging(fresh) { _, new in new }.filter { allowed.contains($0.key) }, status: .live,
                          disabled: disabled)
        } catch {
            return Result(states: cache.filter { allowed.contains($0.key) }, status: .offline, disabled: disabled)
        }
    }

    private static func split(_ ids: [String]) -> (allowed: [String], disabled: Set<String>) {
        let exposure = SiriExposure.load()
        return (ids.filter { exposure.isExposed($0) }, Set(ids.filter { !exposure.isExposed($0) }))
    }

    static func items(_ catalog: [EntityCatalog.Item], _ result: Result) -> [WidgetItem] {
        catalog.map { WidgetItem($0, state: result.states[$0.id], enabled: !result.disabled.contains($0.id)) }
    }
}

/// What a widget / control tap does. Every action is sent once over REST (`HAQuickClient`), then the cache is
/// updated optimistically and the widgets redraw; their next refresh brings the server's state.
@MainActor
enum WidgetActions {
    enum Failure: Error, CustomLocalizedStringResourceConvertible {
        case unsupported(String)
        case notEnabled(String)
        case failed(String)

        var localizedStringResource: LocalizedStringResource {
            switch self {
            case .unsupported(let id): return "\(id) can't do that."
            case .notEnabled(let id): return "\(id) isn't turned on. You can turn it on in Homatic: Profile → Siri, Widgets & Shortcuts."
            case .failed(let message): return "\(message)"
            }
        }
    }

    /// Also for widgets set up before: an entity taken out of the list doesn't run.
    private static func checkEnabled(_ entityID: String) throws {
        guard SiriExposure.load().isExposed(entityID) else { throw Failure.notEnabled(entityID) }
    }

    static func set(_ entityID: String, on: Bool) async throws {
        try checkEnabled(entityID)
        let domain = String(entityID.split(separator: ".").first ?? "")
        guard let call = on ? EntityService.turnOn(domain: domain) : EntityService.turnOff(domain: domain) else {
            throw Failure.unsupported(entityID)
        }
        try await send(call, entityID)
        if let s = optimisticState(domain: domain, on: on) { WidgetStateCache.optimistic(entityID, state: s) }
        reload()
    }

    /// Switches widget tile: flips the cached state (scenes / scripts / buttons: runs them).
    static func toggle(_ entityID: String) async throws {
        let domain = String(entityID.split(separator: ".").first ?? "")
        if WidgetDomains.actions.contains(domain) { return try await run(entityID) }
        let cached = WidgetStateCache.load()[entityID]
        let item = WidgetItem(id: entityID, name: entityID, symbol: "", state: cached)
        try await set(entityID, on: cached == nil ? true : !item.isOn)
    }

    static func run(_ entityID: String) async throws {
        try checkEnabled(entityID)
        let domain = String(entityID.split(separator: ".").first ?? "")
        guard WidgetDomains.actions.contains(domain), let call = EntityService.turnOn(domain: domain) else {
            throw Failure.unsupported(entityID)
        }
        try await send(call, entityID)
        reload()
    }

    private static func send(_ call: EntityService.Call, _ entityID: String) async throws {
        do { try await HAQuickClient.callService(call, entityID: entityID) }
        catch { throw Failure.failed(error.localizedDescription) }
    }

    /// The state a plain on / off leads to; nil where it isn't known in advance (climate mode, media).
    private static func optimisticState(domain: String, on: Bool) -> String? {
        switch domain {
        case "lock": return on ? "unlocking" : "locking"
        case "cover": return on ? "opening" : "closing"
        case "climate", "media_player": return nil
        default: return on ? "on" : "off"
        }
    }

    /// Intents without the unlock requirement never touch locks / covers, whatever id they were built with.
    static func checkUnguarded(_ entityID: String) throws {
        if WidgetDomains.guarded.contains(String(entityID.split(separator: ".").first ?? "")) {
            throw Failure.unsupported(entityID)
        }
    }

    static func reload() {
        WidgetCenter.shared.reloadAllTimelines()
        ControlCenter.shared.reloadAllControls()
    }
}

// MARK: - Intents

/// Control Center / lock screen / Action button toggle.
struct SetEntityStateIntent: SetValueIntent {
    static var title: LocalizedStringResource = "Turn Device On or Off"
    static var isDiscoverable = false

    @Parameter(title: "Device") var entity: ToggleEntity?
    @Parameter(title: "On") var value: Bool

    init() {}
    init(_ entity: ToggleEntity?) { self.entity = entity }

    @MainActor
    func perform() async throws -> some IntentResult {
        guard let entity else { throw WidgetActions.Failure.unsupported("–") }
        try WidgetActions.checkUnguarded(entity.id)
        try await WidgetActions.set(entity.id, on: value)
        return .result()
    }
}

/// The same for locks and covers: from the lock screen, unlocking / opening needs Face ID or the passcode first
/// (`EntityService.isSensitive`; one policy per intent type, so locking / closing asks too).
struct SetGuardedEntityStateIntent: SetValueIntent {
    static var title: LocalizedStringResource = "Open or Close"
    static var isDiscoverable = false
    static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Parameter(title: "Lock or cover") var entity: GuardedEntity?
    @Parameter(title: "Open") var value: Bool

    init() {}
    init(_ entity: GuardedEntity?) { self.entity = entity }

    @MainActor
    func perform() async throws -> some IntentResult {
        guard let entity else { throw WidgetActions.Failure.unsupported("–") }
        try await WidgetActions.set(entity.id, on: value)
        return .result()
    }
}

/// Control Center button: a scene, script or button.
struct RunEntityIntent: AppIntent {
    static var title: LocalizedStringResource = "Run Scene or Script"
    static var isDiscoverable = false

    @Parameter(title: "Scene or script") var entity: ActionEntity?

    init() {}
    init(_ entity: ActionEntity?) { self.entity = entity }

    @MainActor
    func perform() async throws -> some IntentResult {
        guard let entity else { throw WidgetActions.Failure.unsupported("–") }
        try await WidgetActions.run(entity.id)
        return .result()
    }
}

/// Home screen switches tile.
struct ToggleWidgetEntityIntent: AppIntent {
    static var title: LocalizedStringResource = "Toggle Device"
    static var isDiscoverable = false

    @Parameter(title: "Device") var entityID: String

    init() {}
    init(_ entityID: String) { self.entityID = entityID }

    @MainActor
    func perform() async throws -> some IntentResult {
        try WidgetActions.checkUnguarded(entityID)
        try await WidgetActions.toggle(entityID)
        return .result()
    }
}

/// Home screen tile of a lock or cover: needs an unlocked phone (Face ID / passcode), like the control.
struct ToggleGuardedWidgetEntityIntent: AppIntent {
    static var title: LocalizedStringResource = "Open or Close"
    static var isDiscoverable = false
    static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Parameter(title: "Device") var entityID: String

    init() {}
    init(_ entityID: String) { self.entityID = entityID }

    @MainActor
    func perform() async throws -> some IntentResult {
        try await WidgetActions.toggle(entityID)
        return .result()
    }
}
