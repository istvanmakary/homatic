import AppIntents
import UIKit

/// Why an intent didn't run – Siri reads it out.
enum EntityIntentError: Error, CustomLocalizedStringResourceConvertible {
    case unsupported(String)
    case unlockFirst(String)
    case notFound(String)
    case notExposed(String)
    case failed(String)

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .unsupported(let name): return "\(name) can't do that."
        case .unlockFirst(let name): return "Unlock your iPhone first, or say “Open \(name) in Homatic”."
        case .notFound(let name): return "\(name) isn't available in Home Assistant."
        case .notExposed(let name): return "\(name) isn't turned on for Siri. You can turn it on in Homatic: Profile → Siri, Widgets & Shortcuts."
        case .failed(let message): return "\(message)"
        }
    }
}

@MainActor
enum EntityIntentRunner {
    /// Sends `call` for the entity. Unlocking / opening a cover needs an unlocked phone, unless the intent itself made the
    /// user authenticate (`authenticated`).
    static func run(_ call: EntityService.Call, on entity: HAEntityAppEntity, state: String? = nil,
                    authenticated: Bool = false) async throws {
        try checkExposed(entity)
        if EntityService.isSensitive(call, state: state), !authenticated, !UIApplication.shared.isProtectedDataAvailable {
            throw EntityIntentError.unlockFirst(entity.name)
        }
        do { try await HAQuickClient.callService(call, entityID: entity.id) }
        catch { throw EntityIntentError.failed(error.localizedDescription) }
    }

    /// Also for saved shortcuts: an entity taken out of the Siri settings doesn't run.
    static func checkExposed(_ entity: HAEntityAppEntity) throws {
        guard SiriExposure.load().isExposed(entity.id) else { throw EntityIntentError.notExposed(entity.name) }
    }

    /// Current state, for actions that depend on it (lock toggle, cover toggle).
    static func state(of entity: HAEntityAppEntity) async throws -> EntityModel {
        try checkExposed(entity)
        let e: EntityModel?
        do { e = try await HAQuickClient.state(entity.id) }
        catch { throw EntityIntentError.failed(error.localizedDescription) }
        guard let e else { throw EntityIntentError.notFound(entity.name) }
        return e
    }
}

struct ToggleEntityIntent: AppIntent {
    static var title: LocalizedStringResource = "Toggle Device"
    static var description = IntentDescription("Turns a Home Assistant device on or off, or runs a scene, script or button.")

    @Parameter(title: "Device") var entity: HAEntityAppEntity

    static var parameterSummary: some ParameterSummary { Summary("Toggle \(\.$entity)") }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        var state: String?
        if ["lock", "cover"].contains(entity.domain) { state = try await EntityIntentRunner.state(of: entity).state }
        let call = EntityService.toggle(domain: entity.domain, state: state ?? "")
        try await EntityIntentRunner.run(call, on: entity, state: state)
        return .result(dialog: "Toggled \(entity.name).")
    }
}

struct TurnOnEntityIntent: AppIntent {
    static var title: LocalizedStringResource = "Turn On Device"
    static var description = IntentDescription("Turns on a Home Assistant device, opens a cover or runs a scene.")

    @Parameter(title: "Device") var entity: HAEntityAppEntity

    static var parameterSummary: some ParameterSummary { Summary("Turn on \(\.$entity)") }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let call = EntityService.turnOn(domain: entity.domain) else { throw EntityIntentError.unsupported(entity.name) }
        try await EntityIntentRunner.run(call, on: entity)
        return .result(dialog: "Turned on \(entity.name).")
    }
}

struct TurnOffEntityIntent: AppIntent {
    static var title: LocalizedStringResource = "Turn Off Device"
    static var description = IntentDescription("Turns off a Home Assistant device, closes a cover or locks a lock.")

    @Parameter(title: "Device") var entity: HAEntityAppEntity

    static var parameterSummary: some ParameterSummary { Summary("Turn off \(\.$entity)") }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let call = EntityService.turnOff(domain: entity.domain) else { throw EntityIntentError.unsupported(entity.name) }
        try await EntityIntentRunner.run(call, on: entity)
        return .result(dialog: "Turned off \(entity.name).")
    }
}

/// Unlock a lock / open a cover (garage door, gate) – always behind Face ID / passcode, even from the lock screen.
struct OpenEntityIntent: AppIntent {
    static var title: LocalizedStringResource = "Open or Unlock"
    static var description = IntentDescription("Unlocks a lock or opens a cover. Asks for Face ID or the passcode first.")
    static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Parameter(title: "Device") var entity: HAEntityAppEntity

    static var parameterSummary: some ParameterSummary { Summary("Open \(\.$entity)") }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        switch entity.domain {
        case "lock":
            try await EntityIntentRunner.run(("lock", "unlock"), on: entity, authenticated: true)
            return .result(dialog: "Unlocked \(entity.name).")
        case "cover":
            try await EntityIntentRunner.run(("cover", "open_cover"), on: entity, authenticated: true)
            return .result(dialog: "Opening \(entity.name).")
        default:
            throw EntityIntentError.unsupported(entity.name)
        }
    }
}

struct ActivateSceneIntent: AppIntent {
    static var title: LocalizedStringResource = "Run Scene or Script"
    static var description = IntentDescription("Activates a scene, runs a script or presses a button.")

    @Parameter(title: "Scene or script") var entity: HAEntityAppEntity

    static var parameterSummary: some ParameterSummary { Summary("Run \(\.$entity)") }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard ["scene", "script", "button", "input_button"].contains(entity.domain),
              let call = EntityService.turnOn(domain: entity.domain) else { throw EntityIntentError.unsupported(entity.name) }
        try await EntityIntentRunner.run(call, on: entity)
        return .result(dialog: "Activated \(entity.name).")
    }
}

struct GetEntityStateIntent: AppIntent {
    static var title: LocalizedStringResource = "Get Device State"
    static var description = IntentDescription("Tells the current state of a Home Assistant device or sensor.")

    @Parameter(title: "Device") var entity: HAEntityAppEntity

    static var parameterSummary: some ParameterSummary { Summary("Get the state of \(\.$entity)") }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let e = try await EntityIntentRunner.state(of: entity)
        var text = Format.stateText(e)
        // Climate: the mode alone ("Heat") doesn't answer "how warm is it".
        if e.domain == "climate", let t = Format.attributeText(e, "current_temperature") { text += ", \(t)" }
        return .result(value: text, dialog: "\(e.name) is \(text).")
    }
}
