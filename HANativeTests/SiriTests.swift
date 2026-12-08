import Foundation
import Testing
@testable import HANative

@Suite struct SiriCategoryTests {
    @Test func categoryOfEntity() {
        #expect(SiriCategory.of(entityID: "light.x")?.id == "light")
        #expect(SiriCategory.of(entityID: "input_boolean.x")?.id == "switch")
        #expect(SiriCategory.of(entityID: "binary_sensor.x")?.id == "sensor")
        #expect(SiriCategory.of(entityID: "input_button.x")?.id == "button")
        #expect(SiriCategory.of(entityID: "weather.x") == nil)
        #expect(Set(SiriCategory.all.map(\.id)).count == SiriCategory.all.count)
    }
}

@Suite struct SiriExposureTests {
    let lights = SiriCategory.all.first { $0.id == "light" }!

    @Test func nothingByDefault() {
        #expect(!SiriExposure().isExposed("light.x"))
        #expect(!SiriExposure(allCategories: ["light"]).isExposed("weather.home"))
    }

    @Test func allWithExceptions() {
        var x = SiriExposure()
        x.setAll(true, lights)
        #expect(x.isExposed("light.a"))
        x.set(false, "light.a")
        #expect(!x.isExposed("light.a"))
        #expect(x.isExposed("light.b"))
        x.set(true, "light.a")
        #expect(x.isExposed("light.a"))
    }

    @Test func singlePicksWithoutAll() {
        var x = SiriExposure()
        x.set(true, "light.a")
        #expect(x.isExposed("light.a"))
        #expect(!x.isExposed("light.b"))
        x.set(false, "light.a")
        #expect(!x.isExposed("light.a"))
        x.set(true, "weather.x") // no category: ignored
        #expect(x == SiriExposure())
    }

    @Test func togglingAllDropsSingleChoicesOfThatCategoryOnly() {
        var x = SiriExposure(included: ["light.a", "switch.s"])
        x.setAll(true, lights)
        #expect(x.included == ["switch.s"])
        x.set(false, "light.b")
        x.setAll(false, lights)
        #expect(x.excluded.isEmpty)
        #expect(!x.isExposed("light.a"))
        #expect(x.isExposed("switch.s"))
    }

    @Test func codable() throws {
        let x = SiriExposure(allCategories: ["light"], included: ["switch.a"], excluded: ["light.b"])
        #expect(try JSONDecoder().decode(SiriExposure.self, from: JSONEncoder().encode(x)) == x)
    }
}

@MainActor
@Suite struct EntityCatalogTests {
    typealias Item = EntityCatalog.Item
    let items = [
        Item(id: "light.nappali_lampa", name: "Nappali lámpa", symbol: "lightbulb"),
        Item(id: "light.nappali_led", name: "Nappali LED szalag", symbol: "lightbulb"),
        Item(id: "light.konyha", name: "Konyha", symbol: "lightbulb"),
        Item(id: "switch.lampa_kert", name: "Kerti világítás", symbol: "power"),
    ]

    @Test func fold() {
        #expect(EntityCatalog.fold("Nappali Lámpa") == "nappali lampa")
        #expect(EntityCatalog.fold("nappali_lampa") == "nappali lampa")
    }

    @Test func searchAllWordsExactFirst() {
        #expect(EntityCatalog.search("nappali lampa", in: items).map(\.id) == ["light.nappali_lampa"])
        #expect(EntityCatalog.search("NAPPALI", in: items).map(\.id) == ["light.nappali_lampa", "light.nappali_led"])
        #expect(EntityCatalog.search("konyha", in: items).first?.id == "light.konyha")
        // the id counts too
        #expect(EntityCatalog.search("kert lampa", in: items).map(\.id) == ["switch.lampa_kert"])
        #expect(EntityCatalog.search("garázs", in: items).isEmpty)
        #expect(EntityCatalog.search("   ", in: items) == items)
    }

    @Test func exactBeatsPrefixBeatsContains() {
        let list = [Item(id: "light.a", name: "Az előszoba lámpa", symbol: ""), Item(id: "light.b", name: "Lámpa sarok", symbol: ""),
                    Item(id: "light.c", name: "Lámpa", symbol: "")]
        #expect(EntityCatalog.search("lampa", in: list).map(\.id) == ["light.c", "light.b", "light.a"])
    }

    @Test func itemFromEntity() {
        let l = entity("light.x", "on", ["friendly_name": "X"])
        let item = Item(l)
        #expect(item?.name == "X")
        #expect(item?.symbol == "lightbulb") // resting (off) icon, not the lit one
        #expect(Item(entity("lock.l", "unlocked"))?.symbol == "lock.fill")
        #expect(Item(entity("weather.home", "sunny")) == nil)
        #expect(item?.domain == "light")
    }
}
