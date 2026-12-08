import AppIntents
import SwiftUI
import WidgetKit

struct StatesConfiguration: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "States"
    static var description = IntentDescription("Several sensors or devices at a glance. Tap one to open it in Homatic.")

    @Parameter(title: "Sensors or devices",
               size: [.systemSmall: 2, .systemMedium: 4, .systemLarge: 8, .accessoryRectangular: 3])
    var entities: [SensorEntity]?
}

struct StatesEntry: TimelineEntry {
    let date: Date
    let items: [WidgetItem]
    let status: WidgetStatus
}

struct StatesProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> StatesEntry {
        StatesEntry(date: Date(), items: Array(Self.samples.prefix(Self.capacity(context.family))), status: .live)
    }

    @MainActor
    func snapshot(for configuration: StatesConfiguration, in context: Context) async -> StatesEntry {
        let catalog = Self.catalog(configuration, context.family)
        if catalog.isEmpty, context.isPreview { return placeholder(in: context) }
        let result = WidgetLoader.cached(catalog.map(\.id))
        return StatesEntry(date: Date(), items: WidgetLoader.items(catalog, result), status: result.status)
    }

    @MainActor
    func timeline(for configuration: StatesConfiguration, in context: Context) async -> Timeline<StatesEntry> {
        let catalog = Self.catalog(configuration, context.family)
        let result = await WidgetLoader.load(catalog.map(\.id))
        let entry = StatesEntry(date: Date(), items: WidgetLoader.items(catalog, result), status: result.status)
        return Timeline(entries: [entry], policy: .after(Date().addingTimeInterval(WidgetLoader.refreshInterval)))
    }

    private static func capacity(_ family: WidgetFamily) -> Int {
        StatesWidgetView<EmptyView>.capacity[family] ?? 4
    }

    private static func catalog(_ c: StatesConfiguration, _ family: WidgetFamily) -> [EntityCatalog.Item] {
        (c.entities ?? []).prefix(capacity(family)).map { EntityCatalog.Item(id: $0.id, name: $0.name, symbol: $0.symbol) }
    }

    /// The widget gallery's preview.
    private static var samples: [WidgetItem] {
        func sample(_ id: String, _ name: String, _ state: String, _ attrs: [String: JSON], _ symbol: String) -> WidgetItem {
            let e = EntityModel(id: id)
            e.state = state
            e.attributes = attrs.merging(["friendly_name": .string(name)]) { $1 }
            return WidgetItem(id: id, name: name, symbol: symbol, state: WidgetEntityState(e))
        }
        return [
            sample("sensor.inside", String(localized: "Living room"), "21.5",
                   ["unit_of_measurement": "°C", "device_class": "temperature"], "thermometer.medium"),
            sample("sensor.humidity", String(localized: "Humidity"), "48",
                   ["unit_of_measurement": "%", "device_class": "humidity"], "humidity"),
            sample("sensor.outside", String(localized: "Outside"), "4.2",
                   ["unit_of_measurement": "°C", "device_class": "temperature"], "thermometer.medium"),
            sample("sensor.power", String(localized: "Power"), "1240",
                   ["unit_of_measurement": "W", "device_class": "power"], "bolt"),
        ]
    }
}

struct StatesWidget: Widget {
    static let kind = "com.istvanmakary.homatic.states"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: Self.kind, intent: StatesConfiguration.self, provider: StatesProvider()) { entry in
            StatesWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("States")
        .description("Several sensors or devices at a glance. Tap one to open it in Homatic.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular])
    }
}

struct StatesWidgetEntryView: View {
    let entry: StatesEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        StatesWidgetView(items: entry.items, family: family, status: entry.status) { item, content in
            // Small / lock screen can't have several links: the whole widget opens the first one.
            if let url = DeepLink.entity(item.id), family == .systemMedium || family == .systemLarge {
                Link(destination: url) { content }
            } else {
                content
            }
        }
        .widgetURL(entry.items.first.flatMap { DeepLink.entity($0.id) })
        .containerBackground(for: .widget) {
            if family.isAccessory { Color.clear } else { WidgetBackground() }
        }
    }
}
