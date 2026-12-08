import Foundation
import Testing
@testable import HANative

@MainActor
@Suite struct WidgetItemTests {
    @Test func stateRoundTripsThroughModel() throws {
        let e = entity("sensor.t", "21", ["unit_of_measurement": "°C", "friendly_name": "T"], precision: 1)
        e.lastChanged = pinnedNow
        let s = WidgetEntityState(e, fetched: pinnedNow)
        let back = try JSONDecoder().decode(WidgetEntityState.self, from: JSONEncoder().encode(s))
        #expect(back == s)
        let m = back.model
        #expect(m.state == "21" && m.exists && m.displayPrecision == 1 && m.lastUpdated == pinnedNow)
        #expect(Format.stateText(m) == "21,0 °C")
    }

    @Test func itemTakesLiveNameAndIcon() {
        let catalog = EntityCatalog.Item(id: "light.x", name: "Régi név", symbol: "lightbulb")
        let state = WidgetEntityState(entity("light.x", "on", ["friendly_name": "Új név"]))
        let item = WidgetItem(catalog, state: state)
        #expect(item.name == "Új név")
        #expect(item.symbol == "lightbulb.fill")
        #expect(item.isOn && !item.isUnavailable && !item.isAction && !item.isGuarded)
    }

    @Test func disabledItemHasNoState() {
        let catalog = EntityCatalog.Item(id: "light.x", name: "N", symbol: "lightbulb")
        let item = WidgetItem(catalog, state: WidgetEntityState(entity("light.x", "on")), enabled: false)
        #expect(item.state == nil && item.name == "N" && !item.isOn && item.isUnavailable)
    }

    @Test func semantics() {
        func item(_ id: String, _ s: String, _ a: [String: JSON] = [:]) -> WidgetItem {
            WidgetItem(id: id, name: "", symbol: "", state: WidgetEntityState(entity(id, s, a)))
        }
        #expect(item("climate.c", "heat", ["hvac_action": "idle"]).isOn) // on = not off, whatever it is doing
        #expect(!item("climate.c", "off").isOn)
        #expect(item("lock.l", "unlocked").isOn && item("lock.l", "unlocked").isGuarded)
        #expect(item("scene.s", "x").isAction)
        #expect(WidgetDomains.guarded.isSubset(of: WidgetDomains.toggles))
        #expect(WidgetDomains.actions.isDisjoint(with: WidgetDomains.toggles))
    }
}

/// The widget cache file in the App Group (test simulator only); cleared before and after.
@MainActor
@Suite(.serialized) struct WidgetStateCacheTests {
    init() { WidgetStateCache.clear() }

    @Test func onlyRequestedEntitiesAreStored() {
        defer { WidgetStateCache.clear() }
        WidgetStateCache.request(["light.a"])
        WidgetStateCache.store([WidgetEntityState(entity("light.a", "on")), WidgetEntityState(entity("light.b", "on"))])
        #expect(WidgetStateCache.tracked() == ["light.a"])
        #expect(Set(WidgetStateCache.load().keys) == ["light.a"])
        WidgetStateCache.optimistic("light.a", state: "off")
        WidgetStateCache.optimistic("light.b", state: "off") // untracked: ignored
        #expect(WidgetStateCache.load()["light.a"]?.state == "off")
        #expect(WidgetStateCache.load()["light.b"] == nil)
        WidgetStateCache.clear()
        #expect(WidgetStateCache.load().isEmpty)
    }

    /// The app's socket keeps the widgets' entities current: everything tracked goes out on connect.
    @Test func syncWritesTrackedStatesOnConnect() async {
        defer { WidgetStateCache.clear() }
        WidgetStateCache.request(["light.a", "sensor.gone"])
        let store = await connectedStore(MockBackend(states: ["light.a": state("on"), "light.b": state("off")]))
        let sync = WidgetSync()
        sync.connected(store)
        let cached = WidgetStateCache.load()
        #expect(Set(cached.keys) == ["light.a"]) // untracked and missing ones left out
        #expect(cached["light.a"]?.state == "on")
    }
}

@MainActor
@Suite struct LiveActivityStateTests {
    typealias State = EntityActivityAttributes.ContentState

    @Test func progressSources() {
        #expect(State(entity("cover.c", "open", ["current_position": 40])).progress == 0.4)
        #expect(State(entity("light.l", "on", ["brightness": 255])).progress == 1)
        #expect(State(entity("light.l", "off", ["brightness": 255])).progress == nil)
        #expect(State(entity("sensor.b", "150", ["unit_of_measurement": "%"])).progress == 1) // clamped
        #expect(State(entity("sensor.x", "5")).progress == nil)
    }

    @Test func endDates() {
        let now = pinnedNow
        #expect(State(entity("sensor.w", "on", ["finishes_at": "2026-12-01T10:00:00Z"]), now: now).endDate == date("2026-12-01T10:00:00Z"))
        #expect(State(entity("sensor.w", "on", ["remaining_time": 30]), now: now).endDate == now.addingTimeInterval(1800))
        #expect(State(entity("sensor.w", "on", ["remaining_time": 0]), now: now).endDate == nil)
        #expect(State(entity("sensor.w", "on", ["remaining": "1:02:03"]), now: now).endDate == now.addingTimeInterval(3723))
        #expect(State(entity("sensor.w", "on", ["remaining": "1:30"]), now: now).endDate == now.addingTimeInterval(5400)) // h:mm
        #expect(State(entity("sensor.w", "on", ["remaining": "soon"]), now: now).endDate == nil)
        #expect(State(entity("sensor.t", "2026-12-01T11:00:00Z", ["device_class": "timestamp"]), now: now).endDate == date("2026-12-01T11:00:00Z"))
        #expect(State(entity("sensor.t", "2026-12-01T08:00:00Z", ["device_class": "timestamp"]), now: now).endDate == nil) // past
    }

    @Test func detailAndText() {
        let s = State(entity("media_player.m", "playing", ["media_title": "Song"]))
        #expect(s.detail == "Song")
        #expect(s.active)
        #expect(s.stateText == Format.tileSecondary(entity("media_player.m", "playing", ["media_title": "Song"])))
        #expect(State(entity("sensor.w", "run", ["status": "run"])).detail == nil) // same as state
    }
}
