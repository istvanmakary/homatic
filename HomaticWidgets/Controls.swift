import AppIntents
import SwiftUI
import WidgetKit

// Control Center / lock screen / Action button (iOS 18): an on / off toggle, or a button for scenes and scripts.
// The entity is picked in the control's settings.

struct ToggleControlConfiguration: ControlConfigurationIntent {
    static var title: LocalizedStringResource = "Device"
    static var isDiscoverable = false

    @Parameter(title: "Device") var entity: ToggleEntity?
}

struct GuardedControlConfiguration: ControlConfigurationIntent {
    static var title: LocalizedStringResource = "Lock or cover"
    static var isDiscoverable = false

    @Parameter(title: "Lock or cover") var entity: GuardedEntity?
}

struct ToggleControlValue<Entity> {
    var entity: Entity?
    var name: String
    var symbol: String
    var isOn = false
    var stateText: String?
}

/// The server's state if it answers in time, else the cached one.
@MainActor
private func controlValue<E>(_ entity: E?, id: String?, name: String?, symbol: String?,
                             fallbackName: String, fallbackSymbol: String) async -> ToggleControlValue<E> {
    guard let entity, let id, let name, let symbol else {
        return ToggleControlValue(entity: nil, name: fallbackName, symbol: fallbackSymbol)
    }
    let result = await WidgetLoader.load([id])
    let item = WidgetItem(EntityCatalog.Item(id: id, name: name, symbol: symbol), state: result.states[id],
                          enabled: !result.disabled.contains(id))
    return ToggleControlValue(entity: entity, name: item.name, symbol: item.symbol, isOn: item.isOn,
                              stateText: item.enabled ? item.state.map { Format.stateText($0.model) }
                                                      : String(localized: "Not turned on"))
}

struct ToggleControlProvider: AppIntentControlValueProvider {
    func previewValue(configuration c: ToggleControlConfiguration) -> ToggleControlValue<ToggleEntity> {
        ToggleControlValue(entity: c.entity, name: c.entity?.name ?? String(localized: "Device"),
                           symbol: c.entity?.symbol ?? "lightbulb")
    }

    func currentValue(configuration c: ToggleControlConfiguration) async throws -> ToggleControlValue<ToggleEntity> {
        await controlValue(c.entity, id: c.entity?.id, name: c.entity?.name, symbol: c.entity?.symbol,
                           fallbackName: String(localized: "Device"), fallbackSymbol: "lightbulb")
    }
}

struct GuardedControlProvider: AppIntentControlValueProvider {
    func previewValue(configuration c: GuardedControlConfiguration) -> ToggleControlValue<GuardedEntity> {
        ToggleControlValue(entity: c.entity, name: c.entity?.name ?? String(localized: "Lock or cover"),
                           symbol: c.entity?.symbol ?? "lock")
    }

    func currentValue(configuration c: GuardedControlConfiguration) async throws -> ToggleControlValue<GuardedEntity> {
        await controlValue(c.entity, id: c.entity?.id, name: c.entity?.name, symbol: c.entity?.symbol,
                           fallbackName: String(localized: "Lock or cover"), fallbackSymbol: "lock")
    }
}

struct EntityToggleControl: ControlWidget {
    static let kind = "com.istvanmakary.homatic.control.toggle"

    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(kind: Self.kind, provider: ToggleControlProvider()) { value in
            ControlWidgetToggle(isOn: value.isOn, action: SetEntityStateIntent(value.entity)) {
                Label(value.name, systemImage: value.symbol)
            } valueLabel: { _ in
                Text(value.stateText ?? "–")
            }
        }
        .displayName("Home Assistant device")
        .description("Turns a light, switch or fan on or off.")
        .promptsForUserConfiguration()
    }
}

/// Locks, garage doors, gates: opening / unlocking from the lock screen needs Face ID or the passcode.
struct GuardedToggleControl: ControlWidget {
    static let kind = "com.istvanmakary.homatic.control.guarded"

    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(kind: Self.kind, provider: GuardedControlProvider()) { value in
            ControlWidgetToggle(isOn: value.isOn, action: SetGuardedEntityStateIntent(value.entity)) {
                Label(value.name, systemImage: value.symbol)
            } valueLabel: { _ in
                Text(value.stateText ?? "–")
            }
        }
        .displayName("Lock or cover")
        .description("Locks or unlocks a lock, opens or closes a garage door or gate. Asks for Face ID on the lock screen.")
        .promptsForUserConfiguration()
    }
}

struct ActionControlConfiguration: ControlConfigurationIntent {
    static var title: LocalizedStringResource = "Scene or script"
    static var isDiscoverable = false

    @Parameter(title: "Scene or script") var entity: ActionEntity?
}

struct ActionControlProvider: AppIntentControlValueProvider {
    func previewValue(configuration: ActionControlConfiguration) -> ActionEntity? { configuration.entity }
    func currentValue(configuration: ActionControlConfiguration) async throws -> ActionEntity? { configuration.entity }
}

struct EntityActionControl: ControlWidget {
    static let kind = "com.istvanmakary.homatic.control.action"

    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(kind: Self.kind, provider: ActionControlProvider()) { entity in
            ControlWidgetButton(action: RunEntityIntent(entity)) {
                Label(entity?.name ?? String(localized: "Scene or script"), systemImage: entity?.symbol ?? "theatermasks")
            }
        }
        .displayName("Home Assistant scene")
        .description("Activates a scene, runs a script or presses a button.")
        .promptsForUserConfiguration()
    }
}
