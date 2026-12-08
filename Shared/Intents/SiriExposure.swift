import Foundation

/// Entity groups of the Siri settings; one "all" switch each.
struct SiriCategory: Identifiable, Hashable {
    let id: String
    let title: String
    let symbol: String
    let domains: Set<String>

    static let all: [SiriCategory] = [
        SiriCategory(id: "light", title: String(localized: "Lights"), symbol: "lightbulb", domains: ["light"]),
        SiriCategory(id: "switch", title: String(localized: "Switches"), symbol: "power.circle", domains: ["switch", "input_boolean"]),
        SiriCategory(id: "fan", title: String(localized: "Fans"), symbol: "fan", domains: ["fan"]),
        SiriCategory(id: "cover", title: String(localized: "Covers and gates"), symbol: "blinds.vertical.closed", domains: ["cover"]),
        SiriCategory(id: "lock", title: String(localized: "Locks"), symbol: "lock", domains: ["lock"]),
        SiriCategory(id: "climate", title: String(localized: "Climate"), symbol: "thermometer.medium", domains: ["climate"]),
        SiriCategory(id: "media_player", title: String(localized: "Media players"), symbol: "hifispeaker", domains: ["media_player"]),
        SiriCategory(id: "scene", title: String(localized: "Scenes"), symbol: "theatermasks", domains: ["scene"]),
        SiriCategory(id: "script", title: String(localized: "Scripts"), symbol: "scroll", domains: ["script"]),
        SiriCategory(id: "button", title: String(localized: "Buttons"), symbol: "button.programmable", domains: ["button", "input_button"]),
        SiriCategory(id: "sensor", title: String(localized: "Sensors"), symbol: "chart.line.uptrend.xyaxis", domains: ["sensor", "binary_sensor"]),
    ]

    static func of(entityID: String) -> SiriCategory? {
        let domain = String(entityID.split(separator: ".").first ?? "")
        return all.first { $0.domains.contains(domain) }
    }
}

/// Which entities Siri / Shortcuts and the widgets / controls may use. Nothing until the user turns it on
/// (Profile → Siri, Widgets & Shortcuts). In the App Group, so the widget extension reads the same choice.
/// A category's "all" covers entities added to HA later too; single entities can be taken out of it, or picked
/// without it. Stored only on this device – HA isn't touched.
struct SiriExposure: Codable, Equatable {
    /// Categories with "all" on.
    var allCategories: Set<String> = []
    /// On, in a category without "all".
    var included: Set<String> = []
    /// Off, in a category with "all".
    var excluded: Set<String> = []

    static let key = "siri_exposure"

    static func load() -> SiriExposure {
        migrateToGroup()
        return AppGroup.defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(SiriExposure.self, from: $0) }
            ?? SiriExposure()
    }

    func save() {
        AppGroup.defaults.set(try? JSONEncoder().encode(self), forKey: Self.key)
    }

    /// Builds before the widgets kept it in the app's own defaults: moved once (no flag – the extension's own
    /// defaults are empty, so it can't mark it done before the app has run).
    private static func migrateToGroup() {
        let old = UserDefaults.standard, new = AppGroup.defaults
        guard old !== new, new.data(forKey: key) == nil, let data = old.data(forKey: key) else { return }
        new.set(data, forKey: key)
        old.removeObject(forKey: key)
    }

    func isExposed(_ entityID: String) -> Bool {
        guard let c = SiriCategory.of(entityID: entityID) else { return false }
        return allCategories.contains(c.id) ? !excluded.contains(entityID) : included.contains(entityID)
    }

    /// "All" on / off: the category's single-entity choices are dropped either way.
    mutating func setAll(_ on: Bool, _ category: SiriCategory) {
        let inCategory = { (id: String) in SiriCategory.of(entityID: id) == category }
        included = included.filter { !inCategory($0) }
        excluded = excluded.filter { !inCategory($0) }
        if on { allCategories.insert(category.id) } else { allCategories.remove(category.id) }
    }

    mutating func set(_ on: Bool, _ entityID: String) {
        guard let c = SiriCategory.of(entityID: entityID) else { return }
        if allCategories.contains(c.id) {
            if on { excluded.remove(entityID) } else { excluded.insert(entityID) }
        } else {
            if on { included.insert(entityID) } else { included.remove(entityID) }
        }
    }
}
