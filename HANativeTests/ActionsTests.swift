import Foundation
import Testing
@testable import HANative

@MainActor
@Suite struct ActionsKeyTests {
    @Test func sourceKey() {
        #expect(Actions.sourceKey(["type": "button"], entityID: "light.x") == "light.x")
        let svc: JSON = ["tap_action": ["action": "perform-action", "target": ["entity_id": ["script.a", "script.b"]]]]
        #expect(Actions.sourceKey(svc, entityID: nil) == "script.a")
        let hold: JSON = ["hold_action": ["action": "call-service", "service_data": ["entity_id": "scene.s"]]]
        #expect(Actions.sourceKey(hold, entityID: nil) == "scene.s")
        // no entity at all: a stable hash, independent of key order
        let a: JSON = ["type": "button", "name": "Go"], b: JSON = .object(["name": "Go", "type": "button"])
        #expect(Actions.sourceKey(a, entityID: nil).hasPrefix("card:"))
        #expect(Actions.sourceKey(a, entityID: nil) == Actions.sourceKey(b, entityID: nil))
        #expect(Actions.sourceKey(a, entityID: nil) != Actions.sourceKey(["type": "button", "name": "Stop"], entityID: nil))
    }

    @Test func toggleable() {
        #expect(Actions.isToggleable("light"))
        #expect(Actions.isToggleable("lock"))
        #expect(!Actions.isToggleable("sensor"))
        #expect(!Actions.isToggleable("scene"))
    }

    @Test func popupIndex() {
        let ctx = DashboardContext()
        ctx.indexPopups(["views": [["cards": [
            ["type": "vertical-stack", "cards": [["type": "custom:bubble-card", "card_type": "pop-up", "hash": "#konyha"]]],
            ["type": "custom:bubble-card", "card_type": "button", "hash": "#nope"],
            ["type": "custom:bubble-card", "card_type": "pop-up", "hash": "#nappali", "cards": []],
        ]]]])
        #expect(Set(ctx.popups.keys) == ["#konyha", "#nappali"])
    }
}

/// Card actions on an offline store: what reaches the (mock) server and what the dashboard context shows.
@MainActor
@Suite struct ActionsPerformTests {
    let mock = MockBackend(states: ["light.l": state("off", ["friendly_name": "Lámpa"]), "script.s": state("off"),
                                    "lock.z": state("locked")])
    let ctx = DashboardContext()

    @Test func toggleDefault() async {
        let store = await connectedStore(mock)
        Actions.perform(nil, defaultAction: "toggle", entityID: "light.l", store: store, ctx: ctx)
        #expect(await waitUntil { store.entity("light.l").state == "on" })
        #expect(mock.calls == ["light.toggle light.l"])
    }

    @Test func toggleOtherEntity() async {
        let store = await connectedStore(mock)
        Actions.perform(["action": "toggle", "entity": "lock.z"], defaultAction: "more-info", entityID: "light.l", store: store, ctx: ctx)
        #expect(await waitUntil { !mock.calls.isEmpty })
        #expect(mock.calls == ["lock.unlock lock.z"])
    }

    @Test func moreInfoKeepsTheCardIconOnlyForItsOwnEntity() async {
        let store = await connectedStore(mock)
        Actions.perform(["action": "more-info"], defaultAction: "toggle", entityID: "light.l", store: store, ctx: ctx, icon: "mdi:lamp")
        #expect(ctx.moreInfoEntity == "light.l" && ctx.moreInfoIcon == "mdi:lamp")
        Actions.perform(["action": "more-info", "entity": "lock.z"], defaultAction: "toggle", entityID: "light.l", store: store, ctx: ctx,
                        icon: "mdi:lamp")
        #expect(ctx.moreInfoEntity == "lock.z" && ctx.moreInfoIcon == nil)
        #expect(mock.calls.isEmpty)
    }

    @Test func navigate() async {
        let store = await connectedStore(mock)
        Actions.perform(["action": "navigate", "navigation_path": "#konyha"], defaultAction: "none", entityID: nil, store: store, ctx: ctx)
        #expect(ctx.presentedPopup == "#konyha" && ctx.navigateToPath == nil)
        Actions.perform(["action": "navigate", "navigation_path": "/lovelace/1"], defaultAction: "none", entityID: nil, store: store, ctx: ctx)
        #expect(ctx.navigateToPath == "/lovelace/1")
    }

    @Test func performActionMergesTargetIntoData() async {
        let store = await connectedStore(mock)
        let action: JSON = ["action": "perform-action", "perform_action": "light.turn_on",
                            "data": ["brightness_pct": 50], "target": ["entity_id": "light.l"]]
        Actions.perform(action, defaultAction: "none", entityID: nil, store: store, ctx: ctx)
        #expect(await waitUntil { store.entity("light.l").state == "on" })
        #expect(mock.calls == ["light.turn_on light.l brightness_pct=50"])
        #expect((127...128).contains(store.entity("light.l").attributes["brightness"]?.double ?? 0)) // 50 % of 255
    }

    @Test func legacyCallService() async {
        let store = await connectedStore(mock)
        Actions.perform(["action": "call-service", "service": "script.turn_on", "service_data": ["entity_id": "script.s"]],
                        defaultAction: "none", entityID: nil, store: store, ctx: ctx)
        #expect(await waitUntil { !mock.calls.isEmpty })
        #expect(mock.calls == ["script.turn_on script.s"])
    }

    @Test func malformedServiceIsIgnored() async {
        let store = await connectedStore(mock)
        Actions.perform(["action": "perform-action", "perform_action": "nodot"], defaultAction: "none", entityID: nil, store: store, ctx: ctx)
        Actions.perform(["action": "none"], defaultAction: "toggle", entityID: "light.l", store: store, ctx: ctx)
        try? await Task.sleep(nanoseconds: 100_000_000)
        #expect(mock.calls.isEmpty)
    }

    @Test func confirmationWaitsForTheUser() async {
        let store = await connectedStore(mock)
        Actions.perform(["action": "toggle", "confirmation": ["text": "Biztos?"]], defaultAction: "none", entityID: "lock.z",
                        store: store, ctx: ctx)
        #expect(ctx.pendingConfirmation?.text == "Biztos?")
        try? await Task.sleep(nanoseconds: 50_000_000)
        #expect(mock.calls.isEmpty)
        ctx.pendingConfirmation?.run()
        #expect(await waitUntil { store.entity("lock.z").state == "unlocked" })
    }

    @Test func confirmationFalseOrMoreInfoRunsAtOnce() async {
        let store = await connectedStore(mock)
        Actions.perform(["action": "more-info", "confirmation": true], defaultAction: "none", entityID: "light.l", store: store, ctx: ctx)
        #expect(ctx.pendingConfirmation == nil && ctx.moreInfoEntity == "light.l")
        Actions.perform(["action": "toggle", "confirmation": false], defaultAction: "none", entityID: "light.l", store: store, ctx: ctx)
        #expect(ctx.pendingConfirmation == nil)
        #expect(await waitUntil { !mock.calls.isEmpty })
        // default text
        Actions.perform(["action": "toggle", "confirmation": true], defaultAction: "none", entityID: "light.l", store: store, ctx: ctx)
        #expect(ctx.pendingConfirmation?.text == String(localized: "Are you sure?"))
    }
}
