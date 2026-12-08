import AppIntents
import SwiftUI
import WidgetKit

struct StateConfiguration: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "State"
    static var description = IntentDescription("A sensor's value or a device's state. Tap to open it in Homatic.")

    @Parameter(title: "Sensor or device") var entity: SensorEntity?
}

struct StateEntry: TimelineEntry {
    let date: Date
    let item: WidgetItem?
    let status: WidgetStatus
}

struct StateProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> StateEntry {
        StateEntry(date: Date(), item: Self.sample, status: .live)
    }

    @MainActor
    func snapshot(for configuration: StateConfiguration, in context: Context) async -> StateEntry {
        guard let item = Self.catalogItem(configuration) else {
            return context.isPreview ? placeholder(in: context) : StateEntry(date: Date(), item: nil, status: .live)
        }
        let result = WidgetLoader.cached([item.id])
        return StateEntry(date: Date(), item: WidgetLoader.items([item], result).first, status: result.status)
    }

    @MainActor
    func timeline(for configuration: StateConfiguration, in context: Context) async -> Timeline<StateEntry> {
        let item = Self.catalogItem(configuration)
        let result = await WidgetLoader.load(item.map { [$0.id] } ?? [])
        let entry = StateEntry(date: Date(), item: item.flatMap { WidgetLoader.items([$0], result).first }, status: result.status)
        return Timeline(entries: [entry], policy: .after(Date().addingTimeInterval(WidgetLoader.refreshInterval)))
    }

    private static func catalogItem(_ c: StateConfiguration) -> EntityCatalog.Item? {
        c.entity.map { EntityCatalog.Item(id: $0.id, name: $0.name, symbol: $0.symbol) }
    }

    /// The widget gallery's preview.
    private static var sample: WidgetItem {
        let e = EntityModel(id: "sensor.living_room_temperature")
        e.state = "21.5"
        e.attributes = ["unit_of_measurement": "°C", "device_class": "temperature",
                        "friendly_name": .string(String(localized: "Living room"))]
        return WidgetItem(id: e.id, name: e.name, symbol: "thermometer.medium", state: WidgetEntityState(e))
    }
}

struct StateWidget: Widget {
    static let kind = "com.istvanmakary.homatic.state"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: Self.kind, intent: StateConfiguration.self, provider: StateProvider()) { entry in
            StateWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("State")
        .description("A sensor's value or a device's state. Tap to open it in Homatic.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct StateWidgetEntryView: View {
    let entry: StateEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        StateWidgetView(item: entry.item, family: family, status: entry.status)
            .widgetURL(entry.item.flatMap { DeepLink.entity($0.id) })
            .containerBackground(for: .widget) {
                if family.isAccessory { Color.clear } else { WidgetBackground() }
            }
    }
}
