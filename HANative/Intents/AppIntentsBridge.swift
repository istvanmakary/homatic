import UIKit

/// The app's live store, while there is one: Siri / Shortcuts use its connection instead of opening a second one.
@MainActor
final class AppIntentsBridge: HALiveSource {
    static let shared = AppIntentsBridge()
    weak var store: HAStore?

    /// Hooks the shared REST client (`HAQuickClient`, `HARoute`) up to what only the app has.
    func install() {
        HAQuickClient.liveSource = { AppIntentsBridge.shared.live }
        HARoute.currentSSID = { await WiFi.currentSSID() }
        EntityCatalog.didChange = { HomaticShortcuts.updateAppShortcutParameters() }
    }

    /// Only a foreground, connected app: a backgrounded app's socket may be dead without knowing it yet.
    private var live: HALiveSource? {
        guard let store, store.connection.status == .connected,
              UIApplication.shared.applicationState == .active else { return nil }
        return self
    }

    func callService(_ call: EntityService.Call, entityID: String) async throws {
        guard let store else { throw HAError.notConnected }
        try await store.connection.performService(call.domain, call.service, entityID: entityID)
    }

    func existingEntity(_ id: String) -> EntityModel? { store?.existingEntity(id) }

    func allEntities() -> [EntityModel] {
        guard let store else { return [] }
        return store.entityIDs.compactMap(store.existingEntity)
    }
}
