import AppIntents
import SwiftUI
import WidgetKit

struct SwitchesConfiguration: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Switches"
    static var description = IntentDescription("Lights, switches, locks, covers and scenes – one tap to switch.")

    @Parameter(title: "Devices", size: [.systemSmall: 1, .systemMedium: 4, .systemLarge: 8])
    var entities: [SwitchEntity]?
}

struct SwitchesEntry: TimelineEntry {
    let date: Date
    let items: [WidgetItem]
    let status: WidgetStatus
}

struct SwitchesProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> SwitchesEntry {
        SwitchesEntry(date: Date(), items: Self.samples(context.family), status: .live)
    }

    @MainActor
    func snapshot(for configuration: SwitchesConfiguration, in context: Context) async -> SwitchesEntry {
        let catalog = Self.catalog(configuration, context.family)
        if catalog.isEmpty, context.isPreview { return placeholder(in: context) }
        let result = WidgetLoader.cached(catalog.map(\.id))
        return SwitchesEntry(date: Date(), items: WidgetLoader.items(catalog, result), status: result.status)
    }

    @MainActor
    func timeline(for configuration: SwitchesConfiguration, in context: Context) async -> Timeline<SwitchesEntry> {
        let catalog = Self.catalog(configuration, context.family)
        let result = await WidgetLoader.load(catalog.map(\.id))
        let entry = SwitchesEntry(date: Date(), items: WidgetLoader.items(catalog, result), status: result.status)
        return Timeline(entries: [entry], policy: .after(Date().addingTimeInterval(WidgetLoader.refreshInterval)))
    }

    @MainActor
    private static func catalog(_ c: SwitchesConfiguration, _ family: WidgetFamily) -> [EntityCatalog.Item] {
        let picked = (c.entities ?? []).prefix(SwitchesWidgetView<EmptyView>.capacity[family] ?? 4)
        return picked.map { EntityCatalog.Item(id: $0.id, name: $0.name, symbol: $0.symbol) }
    }

    /// The widget gallery's preview.
    private static func samples(_ family: WidgetFamily) -> [WidgetItem] {
        let all = [
            WidgetItem(id: "light.living_room", name: String(localized: "Living room"), symbol: "lightbulb.fill", state: nil),
            WidgetItem(id: "switch.coffee", name: String(localized: "Coffee maker"), symbol: "cup.and.saucer", state: nil),
            WidgetItem(id: "cover.garage", name: String(localized: "Garage"), symbol: "door.garage.closed", state: nil),
            WidgetItem(id: "scene.movie", name: String(localized: "Movie night"), symbol: "theatermasks", state: nil),
        ]
        return Array(all.prefix(SwitchesWidgetView<EmptyView>.capacity[family] ?? 4))
    }
}

struct SwitchesWidget: Widget {
    static let kind = "com.istvanmakary.homatic.switches"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: Self.kind, intent: SwitchesConfiguration.self, provider: SwitchesProvider()) { entry in
            SwitchesWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("Switches")
        .description("Lights, switches, locks, covers and scenes – one tap to switch.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

struct SwitchesWidgetEntryView: View {
    let entry: SwitchesEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        SwitchesWidgetView(items: entry.items, family: family, status: entry.status) { item in
            Button(intent: intent(item)) {
                SwitchTile(item: item, large: family == .systemSmall)
            }
            .buttonStyle(.plain)
        }
        .containerBackground(for: .widget) { WidgetBackground() }
    }

    /// Locks and covers: behind Face ID / passcode.
    private func intent(_ item: WidgetItem) -> any AppIntent {
        item.isGuarded ? ToggleGuardedWidgetEntityIntent(item.id) : ToggleWidgetEntityIntent(item.id)
    }
}
