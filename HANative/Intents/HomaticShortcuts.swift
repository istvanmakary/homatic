import AppIntents

/// Siri phrases. English only: Siri doesn't speak Hungarian (`AppShortcuts.xcstrings`).
struct HomaticShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: ToggleEntityIntent(), phrases: [
            "Toggle \(\.$entity) in \(.applicationName)",
            "Toggle the \(\.$entity) in \(.applicationName)",
            "Toggle \(\.$entity) with \(.applicationName)",
        ], shortTitle: "Toggle", systemImageName: "power")
        AppShortcut(intent: TurnOnEntityIntent(), phrases: [
            "Turn on \(\.$entity) in \(.applicationName)",
            "Turn on the \(\.$entity) in \(.applicationName)",
            "Switch on \(\.$entity) in \(.applicationName)",
        ], shortTitle: "Turn On", systemImageName: "lightbulb.max")
        AppShortcut(intent: TurnOffEntityIntent(), phrases: [
            "Turn off \(\.$entity) in \(.applicationName)",
            "Turn off the \(\.$entity) in \(.applicationName)",
            "Switch off \(\.$entity) in \(.applicationName)",
        ], shortTitle: "Turn Off", systemImageName: "lightbulb.slash")
        AppShortcut(intent: OpenEntityIntent(), phrases: [
            "Open \(\.$entity) in \(.applicationName)",
            "Open the \(\.$entity) in \(.applicationName)",
            "Unlock \(\.$entity) in \(.applicationName)",
        ], shortTitle: "Open or Unlock", systemImageName: "lock.open")
        AppShortcut(intent: ActivateSceneIntent(), phrases: [
            "Activate \(\.$entity) in \(.applicationName)",
            "Run \(\.$entity) in \(.applicationName)",
        ], shortTitle: "Run Scene", systemImageName: "theatermasks")
        AppShortcut(intent: GetEntityStateIntent(), phrases: [
            "What's \(\.$entity) in \(.applicationName)",
            "What is the state of \(\.$entity) in \(.applicationName)",
            "Check \(\.$entity) in \(.applicationName)",
        ], shortTitle: "Device State", systemImageName: "info.circle")
    }
}
