import Foundation
import Observation

/// One entity's live state. Views observe these individually, so a state change only re-renders its own cards.
@Observable
final class EntityModel: Identifiable {
    let id: String
    var state: String = "unavailable"
    var attributes: [String: JSON] = [:]
    var lastChanged: Date = .distantPast
    var lastUpdated: Date = .distantPast
    var exists = false
    /// From the entity registry (`dp`), like the web UI's rounding.
    var displayPrecision: Int?

    init(id: String) { self.id = id }

    var domain: String { String(id.split(separator: ".").first ?? "") }
    var name: String { attributes["friendly_name"]?.string ?? id }
    var unit: String? { attributes["unit_of_measurement"]?.string }
    var deviceClass: String? { attributes["device_class"]?.string }
    var icon: String? { attributes["icon"]?.string }
    var numericState: Double? { Double(state) }
    var isUnavailable: Bool { state == "unavailable" || state == "unknown" }

    /// A detached copy with a past state (e.g. from history): keeps what formatting needs (device class, unit,
    /// precision) but no live attributes, so icons / colours / "active" reflect that state alone.
    func snapshot(state: String) -> EntityModel {
        let e = EntityModel(id: id)
        e.state = state
        for k in ["device_class", "unit_of_measurement", "state_class"] { if let v = attributes[k] { e.attributes[k] = v } }
        e.displayPrecision = displayPrecision
        return e
    }
}

/// Domain → service for the one-tap actions; shared by the cards (`HAStore.toggle`) and Siri / Shortcuts.
enum EntityService {
    typealias Call = (domain: String, service: String)

    static func toggle(domain: String, state: String) -> Call {
        switch domain {
        case "lock": return ("lock", state == "locked" ? "unlock" : "lock")
        case "cover": return ("cover", "toggle")
        case "button", "input_button": return (domain, "press")
        case "scene": return ("scene", "turn_on")
        case "script": return ("script", "turn_on")
        case "automation", "light", "switch", "fan", "input_boolean", "siren", "humidifier", "media_player":
            return (domain, "toggle")
        default: return ("homeassistant", "toggle")
        }
    }

    /// Nil: the domain has no "on" (e.g. a sensor).
    static func turnOn(domain: String) -> Call? {
        switch domain {
        case "lock": return ("lock", "unlock")
        case "cover": return ("cover", "open_cover")
        case "button", "input_button": return (domain, "press")
        case "scene", "script", "automation", "light", "switch", "fan", "input_boolean", "siren", "humidifier",
             "media_player", "climate":
            return (domain, "turn_on")
        default: return nil
        }
    }

    /// Nil: the domain has no "off" (scenes, buttons, sensors).
    static func turnOff(domain: String) -> Call? {
        switch domain {
        case "lock": return ("lock", "lock")
        case "cover": return ("cover", "close_cover")
        case "script", "automation", "light", "switch", "fan", "input_boolean", "siren", "humidifier",
             "media_player", "climate":
            return (domain, "turn_off")
        default: return nil
        }
    }

    /// Unlocking, or opening a cover (garage door, gate): from Siri only on an unlocked phone / after Face ID.
    static func isSensitive(_ call: Call, state: String?) -> Bool {
        switch (call.domain, call.service) {
        case ("lock", "unlock"), ("lock", "open"), ("cover", "open_cover"): return true
        case ("cover", "toggle"): return state != "open" && state != "opening"
        default: return false
        }
    }
}
