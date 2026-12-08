import Foundation
@testable import HANative

/// Polls (main actor) until `condition` holds or `timeout` runs out; returns whether it held.
@MainActor @discardableResult
func waitUntil(timeout: TimeInterval = 5, _ condition: @MainActor () -> Bool) async -> Bool {
    let end = Date().addingTimeInterval(timeout)
    while !condition() {
        if Date() > end { return false }
        try? await Task.sleep(nanoseconds: 5_000_000)
    }
    return true
}

/// An offline store on `mock`, connected (subscriptions in, dashboards loaded) – the catalog's setup.
@MainActor
func connectedStore(_ mock: MockBackend) async -> HAStore {
    let store = HAStore(mock: mock)
    store.start()
    await waitUntil { store.epoch > 0 }
    return store
}

/// A compressed `subscribe_entities` state.
func state(_ s: String, _ a: [String: JSON] = [:]) -> JSON { ["s": .string(s), "a": .object(a)] }
