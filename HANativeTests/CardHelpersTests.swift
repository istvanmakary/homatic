import Foundation
import SwiftUI
import Testing
@testable import HANative

@Suite struct CardConfigTests {
    @Test func entityListAcceptsStringsAndObjects() {
        let l = entityList(["light.a", ["entity": "light.b", "name": "B"], ["type": "divider"]])
        #expect(l.map(\.0) == ["light.a", "light.b"])
        #expect(l.map(\.1) == [nil, "B"])
        #expect(entityList(nil).isEmpty)
    }

    @Test func tileFeatures() {
        let cfg: JSON = ["entity": "light.l", "features": [["type": "light-brightness"], ["type": "unsupported-thing"]]]
        #expect(TileFeatures.list(cfg).compactMap { $0["type"]?.string } == ["light-brightness"])
        let mushroom: JSON = ["entity": "light.l", "show_brightness_control": true]
        #expect(TileFeatures.list(mushroom).compactMap { $0["type"]?.string } == ["light-brightness"])
        #expect(TileFeatures.list(["entity": "switch.s", "show_brightness_control": true]).isEmpty)
        let player: JSON = ["entity": "media_player.m", "show_volume_control": true]
        #expect(TileFeatures.list(player, entity: entity("media_player.m", "playing")).count == 1)
        #expect(TileFeatures.list(player, entity: entity("media_player.m", "off")).isEmpty)
        #expect(TileFeatures.list(player, entity: entity("media_player.m", "standby")).isEmpty)
    }
}

@MainActor
@Suite struct SliderSpecTests {
    @Test func readsTheEntity() {
        let light = SliderSpec(["type": "light-brightness"])!
        #expect(light.read(entity("light.l", "on", ["brightness": 51])) == 0.2)
        #expect(light.read(entity("light.l", "on")) == 1) // on without brightness = full
        #expect(light.read(entity("light.l", "off", ["brightness": 51])) == 0)
        #expect(light.live && light.step == 0.05)
        let vol = SliderSpec(["type": "media-player-volume-slider"])!
        #expect(vol.read(entity("media_player.m", "on", ["volume_level": 0.4])) == 0.4)
        let cover = SliderSpec(["type": "cover-position"])!
        #expect(cover.read(entity("cover.c", "open", ["current_position": 30])) == 0.3)
        #expect(!cover.live) // the motor must not stop-start while dragging
        #expect(SliderSpec(["type": "nope"]) == nil)
    }

    @Test func writesTheRightService() async {
        let mock = MockBackend(states: ["light.l": state("on", ["brightness": 255]), "media_player.m": state("playing"),
                                        "cover.c": state("open", ["current_position": 100])])
        let store = await connectedStore(mock)
        let light = SliderSpec(["type": "light-brightness"])!
        light.write(store, store.entity("light.l"), 0.426)
        #expect(await waitUntil { mock.calls.count == 1 })
        light.write(store, store.entity("light.l"), 0.004)
        #expect(await waitUntil { mock.calls.count == 2 })
        light.write(store, store.entity("light.l"), 0.011)
        #expect(await waitUntil { mock.calls.count == 3 })
        SliderSpec(["type": "media-player-volume-slider"])!.write(store, store.entity("media_player.m"), 0.333)
        #expect(await waitUntil { mock.calls.count == 4 })
        SliderSpec(["type": "cover-position"])!.write(store, store.entity("cover.c"), 0.25)
        #expect(await waitUntil { mock.calls.count == 5 })
        #expect(mock.calls == ["light.turn_on light.l brightness_pct=43", "light.turn_off light.l",
                               "light.turn_on light.l brightness_pct=1", "media_player.volume_set media_player.m volume_level=0.33",
                               "cover.set_cover_position cover.c position=25"])
    }
}

@MainActor
@Suite struct SliderModelTests {
    @Test func localValueIsClampedAndWins() {
        let m = SliderModel()
        #expect(m.value(0.3) == 0.3)
        m.set(1.4)
        #expect(m.value(0.3) == 1)
        m.set(-1)
        #expect(m.value(0.3) == 0)
    }

    @Test func commitSendsTheLatestValueOnce() async {
        let m = SliderModel()
        var sent: [Double] = []
        m.set(0.2)
        m.commit(after: 0.05) { sent.append($0) }
        m.set(0.4)
        m.commit(after: 0.05) { sent.append($0) } // debounced: replaces the first
        #expect(await waitUntil { !sent.isEmpty })
        try? await Task.sleep(nanoseconds: 100_000_000)
        #expect(sent == [0.4])
        #expect(m.local == 0.4) // held until HA reports it
    }

    @Test func entityChangeDropsTheLocalValueOnlyWhenIdle() {
        let m = SliderModel()
        m.set(0.5)
        m.entityChanged()
        #expect(m.local == 0.5) // not sent yet
        m.adjusting = true
        m.entityChanged()
        #expect(m.local == 0.5)
    }

    @Test func entityChangeAfterSendClears() async {
        let m = SliderModel()
        m.set(0.5)
        m.commit { _ in }
        #expect(await waitUntil { true })
        try? await Task.sleep(nanoseconds: 20_000_000)
        m.entityChanged()
        #expect(m.local == nil)
    }

    @Test func liveSendIsThrottledAndSkipsRepeats() async {
        let m = SliderModel()
        var sent: [Double] = []
        m.adjusting = true
        m.set(0.1)
        m.sendLive(every: 0.05) { sent.append($0) }
        m.set(0.2)
        m.sendLive(every: 0.05) { sent.append($0) } // a send is already scheduled: ignored
        #expect(await waitUntil { sent.count == 1 })
        #expect(sent == [0.2])
        m.sendLive(every: 0.05) { sent.append($0) } // same value: not sent again
        try? await Task.sleep(nanoseconds: 150_000_000)
        #expect(sent == [0.2])
        m.adjusting = false
        m.set(0.3)
        m.sendLive(every: 0.05) { sent.append($0) } // not dragging any more
        try? await Task.sleep(nanoseconds: 150_000_000)
        #expect(sent == [0.2])
    }

    @Test func steppers() {
        let m = SliderModel()
        m.showSteppers()
        #expect(m.steppers)
        m.hideSteppers()
        #expect(!m.steppers)
    }
}

@Suite struct DialTests {
    let c = CGPoint(x: 100, y: 100)
    /// A point on the ring at `deg` (0° = right, clockwise – screen coordinates).
    func at(_ deg: Double, r: Double = 80) -> CGPoint {
        CGPoint(x: 100 + r * cos(deg * .pi / 180), y: 100 + r * sin(deg * .pi / 180))
    }

    @Test func angleToValue() {
        #expect(abs(DialRing<EmptyView>.value(at: at(135), center: c, previous: 0)! - 0) < 1e-9) // ring start (bottom left)
        #expect(abs(DialRing<EmptyView>.value(at: at(270), center: c, previous: 0.4)! - 0.5) < 1e-9) // top
        #expect(abs(DialRing<EmptyView>.value(at: at(45), center: c, previous: 0.9)! - 1) < 1e-9) // end (bottom right)
    }

    @Test func centreGivesNothing() {
        #expect(DialRing<EmptyView>.value(at: CGPoint(x: 105, y: 105), center: c, previous: 0.5) == nil)
    }

    @Test func gapHoldsTheNearEnd() {
        #expect(DialRing<EmptyView>.value(at: at(90), center: c, previous: 0.9) == 1)
        #expect(DialRing<EmptyView>.value(at: at(90), center: c, previous: 0.1) == 0)
    }

    @Test func noJumpAcrossTheGap() {
        // from near the end straight to near the start: stays at the end
        #expect(DialRing<EmptyView>.value(at: at(140), center: c, previous: 0.95) == 1)
        #expect(DialRing<EmptyView>.value(at: at(40), center: c, previous: 0.05) == 0)
    }

    @Test func fraction() {
        #expect((10.0...30.0).fraction(20) == 0.5)
        #expect((10.0...30.0).fraction(5) == 0)
        #expect((10.0...30.0).fraction(50) == 1)
        #expect((10.0...10.0).fraction(10) == 0)
    }
}

@Suite struct ListCardTests {
    @Test func calendarDates() {
        let timed = CalendarCard.parse("2026-12-08T07:00:00+01:00")
        #expect(timed?.0 == date("2026-12-08T06:00:00Z") && timed?.1 == false)
        let allDay = CalendarCard.parse("2026-12-08")
        #expect(allDay?.1 == true)
        #expect(Calendar.current.dateComponents([.year, .month, .day, .hour], from: allDay!.0)
                == DateComponents(year: 2026, month: 12, day: 8, hour: 0))
        #expect(CalendarCard.parse("holnap") == nil)
    }

    @Test func todoDue() {
        #expect(TodoListCard.dueText("valamikor") == "valamikor")
        #expect(TodoListCard.dueText("2026-12-24") == date("2026-12-23T23:00:00Z").formatted(.dateTime.month(.abbreviated).day()))
        let t = TodoListCard.dueText("2026-12-24T18:00:00Z")
        #expect(t == date("2026-12-24T18:00:00Z").formatted(.dateTime.month(.abbreviated).day().hour().minute()))
    }
}

@Suite struct EntityFilterTests {
    @Test func conditions() {
        let t = entity("sensor.t", "21")
        #expect(EntityFilterCard.condition(["condition": "numeric_state", "above": 20, "below": 22], t))
        #expect(!EntityFilterCard.condition(["condition": "numeric_state", "above": 21], t))
        #expect(!EntityFilterCard.condition(["condition": "numeric_state", "below": 21], t))
        #expect(!EntityFilterCard.condition(["condition": "numeric_state", "above": 0], entity("light.l", "on")))
        let l = entity("light.l", "on")
        #expect(EntityFilterCard.condition(["condition": "state", "state": "on"], l))
        #expect(EntityFilterCard.condition(["state": ["off", "on"]], l))
        #expect(!EntityFilterCard.condition(["state_not": "on"], l))
        #expect(EntityFilterCard.condition([:], l))
    }

    @Test func legacyFilters() {
        let l = entity("light.l", "on", ["brightness": 100, "mode": "auto"])
        #expect(EntityFilterCard.legacy("on", l))
        #expect(!EntityFilterCard.legacy("off", l))
        #expect(EntityFilterCard.legacy(["attribute": "brightness", "value": 50, "operator": ">"], l))
        #expect(!EntityFilterCard.legacy(["attribute": "brightness", "value": 100, "operator": "<"], l))
        #expect(EntityFilterCard.legacy(["attribute": "brightness", "value": 100, "operator": "<="], l))
        #expect(EntityFilterCard.legacy(["attribute": "brightness", "value": 99, "operator": "!="], l))
        #expect(EntityFilterCard.legacy(["value": "o.", "operator": "regex"], l))
        #expect(!EntityFilterCard.legacy(["value": "(", "operator": "regex"], l)) // invalid regex: no match
        #expect(EntityFilterCard.legacy(["value": ["off", "on"], "operator": "in"], l))
        #expect(EntityFilterCard.legacy(["value": ["off"], "operator": "not in"], l))
        #expect(EntityFilterCard.legacy(["attribute": "mode", "value": "auto"], l))
        #expect(EntityFilterCard.legacy(["attribute": "mode", "value": "eco", "operator": "!="], l))
    }
}

@Suite struct InfoCardTests {
    @Test func cssColors() {
        #expect(MiniGraphCard.cssColor("#ff9800") == HAColor.hex(0xFF9800))
        #expect(MiniGraphCard.cssColor("red") == HAColor.red)
        #expect(MiniGraphCard.cssColor("var(--accent-color)") == nil)
    }

    @Test func alarmPanel() {
        #expect(AlarmPanelCard.label("arm_home") == String(localized: "Arm home"))
        #expect(AlarmPanelCard.label("arm_something") == "Arm something")
        #expect(AlarmPanelCard.color("disarmed") == HAColor.green)
        #expect(AlarmPanelCard.color("armed_away") == HAColor.red)
        #expect(AlarmPanelCard.color("pending") == HAColor.orange)
        #expect(AlarmPanelCard.symbol("armed_night") == "moon.fill")
        #expect(AlarmPanelCard.symbol("armed_away") == "lock.shield.fill")
    }
}
