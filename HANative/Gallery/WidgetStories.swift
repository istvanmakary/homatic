#if DEBUG
import SwiftUI
import WidgetKit

/// A widget / Live Activity as a catalog case: the shared views (`Shared/WidgetViews/`) in their iPhone sizes, on the
/// mock store's states. Controls (Control Center) are system-drawn and have no case here.
struct WidgetStory {
    enum Content {
        case switches, state, states, activity
    }

    let content: Content
    /// Drawn top to bottom (one family per box). Ignored for `.activity`.
    var families: [WidgetFamily] = []
    var entityIDs: [String]
    var status: WidgetStatus = .live
    /// Turned off in Profile → Siri, Widgets & Shortcuts after the widget was set up.
    var disabled: Set<String> = []

    /// iPhone 17 Pro sizes (pt).
    static func size(_ f: WidgetFamily) -> CGSize {
        switch f {
        case .systemSmall: return CGSize(width: 170, height: 170)
        case .systemMedium: return CGSize(width: 364, height: 170)
        case .systemLarge: return CGSize(width: 364, height: 382)
        case .accessoryCircular: return CGSize(width: 76, height: 76)
        case .accessoryRectangular: return CGSize(width: 172, height: 76)
        case .accessoryInline: return CGSize(width: 257, height: 26)
        default: return CGSize(width: 170, height: 170)
        }
    }

    private static func story(_ title: String, _ widget: WidgetStory, _ variants: [(String, [String: JSON])]) -> Story {
        Story(group: "Widget", title: title, config: [:], variants: variants.map { Story.Variant(name: $0.0, states: $0.1) },
              kind: .widget(widget))
    }

    // MARK: - Entities

    static let lightOn = st("on", ["friendly_name": "Nappali lámpa", "brightness": 180, "color_mode": "hs",
                                   "rgb_color": [255, 180, 90]], ago: 300)
    static let lightOff = st("off", ["friendly_name": "Nappali lámpa"])
    static let lightLong = st("on", ["friendly_name": .string(Stories.longName), "brightness": 255], ago: 300)
    static let coffee = st("on", ["friendly_name": "Kávéfőző"], ago: 600)
    static let garage = st("closed", ["friendly_name": "Garázskapu", "device_class": "garage"])
    static let lock = st("locked", ["friendly_name": "Bejárati ajtó"])
    static let scene = st("2026-11-30T20:00:00+00:00", ["friendly_name": "Mozi mód"])
    static let guest = st("off", ["friendly_name": "Vendég mód"])
    static let fan = st("on", ["friendly_name": "Hálószoba ventilátor", "percentage": 66], ago: 900)
    static let speaker = st("playing", ["friendly_name": "Nappali hangszóró", "media_title": "Kind of Blue"], ago: 120)
    static let blind = st("open", ["friendly_name": "Nappali redőny", "current_position": 70, "device_class": "shutter"])
    static let temperature = st("21.46", ["friendly_name": "Nappali hőmérséklet", "unit_of_measurement": "°C",
                                          "device_class": "temperature", "state_class": "measurement"], ago: 420)
    static let humidity = st("48", ["friendly_name": "Nappali páratartalom", "unit_of_measurement": "%",
                                    "device_class": "humidity", "state_class": "measurement"], ago: 420)
    static let door = st("on", ["friendly_name": "Bejárati ajtó nyitva", "device_class": "door"], ago: 90)
    static let washer = st("on", ["friendly_name": "Mosógép", "program": "Pamut 60°", "remaining_time": "1:12:00",
                                  "progress": 35, "icon": "mdi:washing-machine"], ago: 1800)
    static let vacuum = st("cleaning", ["friendly_name": "Porszívó", "battery_level": 64, "status": "Nappali takarítása",
                                        "icon": "mdi:robot-vacuum"], ago: 600)

    static let gone = st("unavailable", ["friendly_name": "Nappali lámpa", "restored": true])

    private static let eight = ["light.nappali", "switch.kavefozo", "cover.garazs", "lock.bejarat",
                                "scene.mozi", "input_boolean.vendeg", "fan.haloszoba", "media_player.nappali"]
    private static var eightStates: [String: JSON] {
        ["light.nappali": lightOn, "switch.kavefozo": coffee, "cover.garazs": garage, "lock.bejarat": lock,
         "scene.mozi": scene, "input_boolean.vendeg": guest, "fan.haloszoba": fan, "media_player.nappali": speaker]
    }

    private static let sensors = ["sensor.nappali_homerseklet", "sensor.nappali_paratartalom", "sensor.kint",
                                  "sensor.haz_fogyasztas", "binary_sensor.bejarati_ajto", "lock.bejarat", "cover.garazs",
                                  "sensor.mosogep"]
    private static var sensorStates: [String: JSON] {
        ["sensor.nappali_homerseklet": temperature, "sensor.nappali_paratartalom": humidity,
         "sensor.kint": st("4.2", ["friendly_name": "Kinti hőmérséklet", "unit_of_measurement": "°C", "device_class": "temperature"]),
         "sensor.haz_fogyasztas": st("1240", ["friendly_name": "Ház fogyasztás", "unit_of_measurement": "W", "device_class": "power"]),
         "binary_sensor.bejarati_ajto": door, "lock.bejarat": lock, "cover.garazs": garage,
         "sensor.mosogep": st("Mosás", ["friendly_name": "Mosógép állapot", "icon": "mdi:washing-machine"])]
    }

    // MARK: - Stories

    static let stories: [Story] = [
        story("Kapcsoló, kicsi", WidgetStory(content: .switches, families: [.systemSmall], entityIDs: ["light.nappali"]), [
            ("be", ["light.nappali": lightOn]),
            ("ki", ["light.nappali": lightOff]),
            ("nem elérhető", ["light.nappali": gone]),
            ("hosszú név", ["light.nappali": lightLong]),
        ]),
        story("Kapcsolók, közepes", WidgetStory(content: .switches, families: [.systemMedium],
                                                entityIDs: Array(eight.prefix(4))), [
            ("vegyes", eightStates),
            ("nem elérhető", eightStates.merging(["light.nappali": gone, "switch.kavefozo": st("unavailable", ["friendly_name": "Kávéfőző"])]) { $1 }),
        ]),
        story("Kapcsolók, közepes, kettő", WidgetStory(content: .switches, families: [.systemMedium],
                                                       entityIDs: ["light.nappali", "scene.mozi"]), [
            ("alap", eightStates),
        ]),
        story("Kapcsolók, nagy", WidgetStory(content: .switches, families: [.systemLarge], entityIDs: eight), [
            ("alap", eightStates),
        ]),
        story("Kapcsolók, offline", WidgetStory(content: .switches, families: [.systemSmall, .systemMedium],
                                                entityIDs: Array(eight.prefix(4)), status: .offline), [
            ("alap", eightStates),
        ]),
        story("Kapcsolók, kikapcsolt entitás", WidgetStory(content: .switches, families: [.systemMedium],
                                                         entityIDs: Array(eight.prefix(4)), disabled: ["switch.kavefozo"]), [
            ("alap", eightStates),
        ]),
        story("Állapot, kikapcsolt entitás", WidgetStory(content: .state, families: [.systemSmall, .accessoryRectangular],
                                                         entityIDs: ["sensor.nappali_homerseklet"],
                                                         disabled: ["sensor.nappali_homerseklet"]), [
            ("alap", ["sensor.nappali_homerseklet": temperature]),
        ]),
        story("Kapcsolók, üres", WidgetStory(content: .switches, families: [.systemSmall, .systemMedium], entityIDs: []), [
            ("alap", [:]),
        ]),
        story("Kijelentkezve", WidgetStory(content: .switches, families: [.systemSmall, .systemMedium],
                                           entityIDs: ["light.nappali"], status: .signedOut), [
            ("alap", ["light.nappali": lightOn]),
        ]),
        story("Állapot", WidgetStory(content: .state, families: [.systemSmall, .systemMedium],
                                     entityIDs: ["sensor.nappali_homerseklet"]), [
            ("hőmérséklet", ["sensor.nappali_homerseklet": temperature]),
            ("ajtó", ["sensor.nappali_homerseklet": door]),
            ("nem elérhető", ["sensor.nappali_homerseklet": st("unavailable", ["friendly_name": "Nappali hőmérséklet",
                                                                               "device_class": "temperature"])]),
            ("hosszú név", ["sensor.nappali_homerseklet": st("21.46", ["friendly_name": .string(Stories.longName),
                                                                       "unit_of_measurement": "°C", "device_class": "temperature"], ago: 420)]),
        ]),
        story("Állapot, offline", WidgetStory(content: .state, families: [.systemSmall], entityIDs: ["sensor.nappali_homerseklet"],
                                              status: .offline), [
            ("alap", ["sensor.nappali_homerseklet": temperature]),
        ]),
        story("Zárolási képernyő", WidgetStory(content: .state, families: [.accessoryCircular, .accessoryRectangular, .accessoryInline],
                                               entityIDs: ["sensor.nappali"]), [
            ("páratartalom", ["sensor.nappali": humidity]),
            ("hőmérséklet", ["sensor.nappali": temperature]),
            ("redőny", ["sensor.nappali": blind]),
        ]),
        story("Állapotok", WidgetStory(content: .states, families: [.systemSmall, .systemMedium], entityIDs: Array(sensors.prefix(4))), [
            ("alap", sensorStates),
            ("hosszú név", sensorStates.merging(["sensor.nappali_homerseklet": st("21.46", ["friendly_name": .string(Stories.longName),
                "unit_of_measurement": "°C", "device_class": "temperature"], ago: 420)]) { $1 }),
            ("nem elérhető", sensorStates.merging(["sensor.kint": st("unavailable", ["friendly_name": "Kinti hőmérséklet"])]) { $1 }),
        ]),
        story("Állapotok, nagy", WidgetStory(content: .states, families: [.systemLarge], entityIDs: sensors), [
            ("alap", sensorStates),
        ]),
        story("Állapotok, zárolási képernyő", WidgetStory(content: .states, families: [.accessoryRectangular],
                                                          entityIDs: Array(sensors.prefix(3))), [
            ("alap", sensorStates),
        ]),
        story("Állapotok, offline", WidgetStory(content: .states, families: [.systemMedium], entityIDs: Array(sensors.prefix(4)),
                                                status: .offline, disabled: ["sensor.haz_fogyasztas"]), [
            ("alap", sensorStates),
        ]),
        story("Állapotok, üres", WidgetStory(content: .states, families: [.systemSmall, .accessoryRectangular], entityIDs: []), [
            ("alap", [:]),
        ]),
        story("Live Activity", WidgetStory(content: .activity, entityIDs: ["sensor.kovetett"]), [
            ("mosógép", ["sensor.kovetett": washer]),
            ("porszívó", ["sensor.kovetett": vacuum]),
            ("lámpa", ["sensor.kovetett": lightOn]),
            ("redőny", ["sensor.kovetett": blind]),
        ]),
    ]
}

/// The story's widget(s) on the mock store, framed like on the home / lock screen.
struct WidgetStoryCanvas: View {
    let story: WidgetStory
    @Environment(HAStore.self) private var store
    @Environment(\.colorScheme) private var scheme

    private var items: [WidgetItem] {
        story.entityIDs.map { id in
            let e = store.entity(id)
            let enabled = !story.disabled.contains(id)
            return WidgetItem(id: id, name: e.exists ? e.name : id, symbol: Icons.symbol(mdi: e.icon, entity: e),
                              state: e.exists && enabled ? WidgetEntityState(e) : nil, enabled: enabled)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if story.content == .activity {
                activity
            } else {
                ForEach(story.families, id: \.self) { family(_: $0) }
            }
        }
        .padding(.horizontal, 12)
    }

    @ViewBuilder private func family(_ f: WidgetFamily) -> some View {
        let size = WidgetStory.size(f)
        Group {
            switch story.content {
            case .switches:
                SwitchesWidgetView(items: items, family: f, status: story.status) { SwitchTile(item: $0, large: f == .systemSmall) }
            case .states:
                StatesWidgetView(items: items, family: f, status: story.status) { _, content in content }
            case .state, .activity:
                StateWidgetView(item: items.first, family: f, status: story.status, fixedTime: true)
            }
        }
        .padding(f.isAccessory ? 0 : 16)
        .frame(width: size.width, height: size.height)
        .foregroundStyle(f.isAccessory ? Color.white : Color.primary)
        .background {
            if f.isAccessory {
                RoundedRectangle(cornerRadius: f == .accessoryCircular ? size.width / 2 : 12, style: .continuous)
                    .fill(Color.black.opacity(0.55))
            } else {
                WidgetBackground()
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: f.isAccessory ? (f == .accessoryCircular ? size.width / 2 : 12) : 22,
                                    style: .continuous))
        .environment(\.colorScheme, f.isAccessory ? .dark : scheme)
    }

    private var activity: some View {
        let e = store.entity(story.entityIDs.first ?? "")
        return EntityActivityView(name: e.name, state: EntityActivityAttributes.ContentState(e, now: .current), fixedTime: true)
            .frame(width: 370, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(.ultraThinMaterial))
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.black.opacity(0.35)))
            .environment(\.colorScheme, .dark)
    }
}
#endif
