import Foundation
import Testing
@testable import HANative

@Suite struct EntityModelTests {
    @Test func derivedProperties() {
        let e = entity("sensor.temp", "21.5", ["friendly_name": "Nappali", "unit_of_measurement": "°C",
                                              "device_class": "temperature", "icon": "mdi:thermometer"])
        #expect(e.domain == "sensor")
        #expect(e.name == "Nappali")
        #expect(e.unit == "°C")
        #expect(e.deviceClass == "temperature")
        #expect(e.icon == "mdi:thermometer")
        #expect(e.numericState == 21.5)
        #expect(!e.isUnavailable)
        #expect(entity("light.x", "unknown").isUnavailable)
        #expect(EntityModel(id: "light.x").isUnavailable) // default state
        #expect(EntityModel(id: "light.x").name == "light.x")
    }

    @Test func snapshotKeepsOnlyFormattingAttributes() {
        let e = entity("sensor.p", "5", ["device_class": "power", "unit_of_measurement": "W", "state_class": "measurement",
                                         "friendly_name": "P", "icon": "mdi:flash"], precision: 1)
        let s = e.snapshot(state: "7")
        #expect(s.state == "7")
        #expect(s.id == e.id)
        #expect(s.displayPrecision == 1)
        #expect(Set(s.attributes.keys) == ["device_class", "unit_of_measurement", "state_class"])
        #expect(e.state == "5") // original untouched
    }
}

@Suite struct EntityServiceTests {
    @Test(arguments: [
        ("lock", "locked", "lock", "unlock"), ("lock", "unlocked", "lock", "lock"),
        ("cover", "open", "cover", "toggle"), ("button", "unknown", "button", "press"),
        ("input_button", "unknown", "input_button", "press"), ("scene", "x", "scene", "turn_on"),
        ("script", "off", "script", "turn_on"), ("light", "on", "light", "toggle"), ("media_player", "on", "media_player", "toggle"),
        ("sensor", "1", "homeassistant", "toggle"),
    ])
    func toggle(domain: String, state: String, expDomain: String, expService: String) {
        let c = EntityService.toggle(domain: domain, state: state)
        #expect(c.domain == expDomain && c.service == expService)
    }

    @Test func turnOnOff() {
        #expect(EntityService.turnOn(domain: "lock")! == ("lock", "unlock"))
        #expect(EntityService.turnOn(domain: "cover")! == ("cover", "open_cover"))
        #expect(EntityService.turnOn(domain: "climate")! == ("climate", "turn_on"))
        #expect(EntityService.turnOn(domain: "button")! == ("button", "press"))
        #expect(EntityService.turnOn(domain: "sensor") == nil)
        #expect(EntityService.turnOff(domain: "lock")! == ("lock", "lock"))
        #expect(EntityService.turnOff(domain: "cover")! == ("cover", "close_cover"))
        #expect(EntityService.turnOff(domain: "light")! == ("light", "turn_off"))
        #expect(EntityService.turnOff(domain: "scene") == nil)
        #expect(EntityService.turnOff(domain: "button") == nil)
    }

    @Test func sensitiveCalls() {
        #expect(EntityService.isSensitive(("lock", "unlock"), state: "locked"))
        #expect(EntityService.isSensitive(("lock", "open"), state: nil))
        #expect(!EntityService.isSensitive(("lock", "lock"), state: "unlocked"))
        #expect(EntityService.isSensitive(("cover", "open_cover"), state: "closed"))
        #expect(!EntityService.isSensitive(("cover", "close_cover"), state: "open"))
        // a toggle opens unless the cover is already open / opening
        #expect(EntityService.isSensitive(("cover", "toggle"), state: "closed"))
        #expect(!EntityService.isSensitive(("cover", "toggle"), state: "open"))
        #expect(!EntityService.isSensitive(("cover", "toggle"), state: "opening"))
        #expect(!EntityService.isSensitive(("light", "toggle"), state: "off"))
    }
}
