#if DEBUG
import SwiftUI

/// Profile → Siri, Widgets & Shortcuts as a catalog case: the main list or one category, with a preset choice.
struct SiriStory {
    enum Screen {
        case main
        case category(String)
    }

    let screen: Screen
    var exposure = SiriExposure()
    var height: CGFloat = 844
}

/// The story's screen; switches work in the catalog but nothing is saved.
struct SiriStoryScreen: View {
    let story: SiriStory
    @State private var exposure: SiriExposure

    init(story: SiriStory) {
        self.story = story
        _exposure = State(initialValue: story.exposure)
    }

    var body: some View {
        NavigationStack {
            switch story.screen {
            case .main:
                SiriSettingsView(items: SiriMock.items, exposure: $exposure)
            case .category(let id):
                let c = SiriCategory.all.first { $0.id == id }!
                SiriCategoryView(category: c, items: SiriMock.items.filter { c.domains.contains($0.domain) }, exposure: $exposure)
            }
        }
    }
}

@MainActor
enum SiriMock {
    static let items: [EntityCatalog.Item] = [
        .init(id: "light.nappali", name: "Nappali lámpa", symbol: "lightbulb"),
        .init(id: "light.konyha", name: "Konyha pult", symbol: "lightbulb"),
        .init(id: "light.haloszoba", name: "Hálószoba olvasólámpa", symbol: "lightbulb"),
        .init(id: "light.terasz", name: "Terasz fényfüzér", symbol: "lightbulb"),
        .init(id: "switch.kavefozo", name: "Kávéfőző", symbol: "power.circle"),
        .init(id: "input_boolean.vendeg_mod", name: "Vendég mód", symbol: "power.circle"),
        .init(id: "cover.garazs", name: "Garázskapu", symbol: "door.garage.closed"),
        .init(id: "cover.nappali_redony", name: "Nappali redőny", symbol: "blinds.vertical.closed"),
        .init(id: "lock.bejarat", name: "Bejárati ajtó", symbol: "lock.fill"),
        .init(id: "climate.nappali", name: "Nappali klíma", symbol: "thermometer.medium"),
        .init(id: "media_player.nappali", name: "Nappali hangszóró", symbol: "hifispeaker"),
        .init(id: "scene.mozi", name: "Mozi mód", symbol: "theatermasks"),
        .init(id: "script.kapu_nyitas", name: "Kapu nyitás", symbol: "scroll"),
        .init(id: "sensor.nappali_homerseklet", name: "Nappali hőmérséklet", symbol: "thermometer.medium"),
        .init(id: "sensor.nappali_paratartalom", name: "Nappali páratartalom", symbol: "humidity"),
        .init(id: "sensor.haz_fogyasztas", name: "Ház fogyasztás", symbol: "bolt"),
        .init(id: "binary_sensor.bejarati_ajto", name: "Bejárati ajtó nyitva", symbol: "door.left.hand.closed"),
    ]

    /// Lights all on but the terrace, a few single picks elsewhere.
    static let mixed = SiriExposure(allCategories: ["light", "scene"], included: ["cover.nappali_redony", "sensor.nappali_homerseklet"],
                                    excluded: ["light.terasz"])

    static let stories: [Story] = [
        Story(group: "Siri", title: "Beállítások", config: [:],
              variants: [.init(name: "alap", states: [:])],
              kind: .siri(SiriStory(screen: .main, height: 900))),
        Story(group: "Siri", title: "Beállítások – vegyes", config: [:],
              variants: [.init(name: "alap", states: [:])],
              kind: .siri(SiriStory(screen: .main, exposure: mixed, height: 900))),
        Story(group: "Siri", title: "Kategória – mind, egy kivétel", config: [:],
              variants: [.init(name: "alap", states: [:])],
              kind: .siri(SiriStory(screen: .category("light"), exposure: mixed, height: 600))),
        Story(group: "Siri", title: "Kategória – egyenként", config: [:],
              variants: [.init(name: "alap", states: [:])],
              kind: .siri(SiriStory(screen: .category("sensor"), exposure: mixed, height: 600))),
    ]
}
#endif
