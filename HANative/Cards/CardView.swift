import SwiftUI

private struct ScreenWidthKey: EnvironmentKey { static let defaultValue: CGFloat = 390 }
extension EnvironmentValues {
    /// Width the dashboard is laid out in (CSS px ≈ points) – used by screen visibility conditions.
    var screenWidth: CGFloat {
        get { self[ScreenWidthKey.self] }
        set { self[ScreenWidthKey.self] = newValue }
    }
}

struct CardBackground: ViewModifier {
    var padding: CGFloat = 12
    var interactive = false
    var tint: Color? = nil

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .glassBackground(RoundedRectangle(cornerRadius: 20, style: .continuous), interactive: interactive, tint: tint)
    }
}

extension View {
    /// `interactive`: tappable (button / tile) – reacts like iOS 26 Liquid Glass controls.
    func card(padding: CGFloat = 12, interactive: Bool = false, tint: Color? = nil) -> some View {
        modifier(CardBackground(padding: padding, interactive: interactive, tint: tint))
    }

    /// Liquid Glass on iOS 26+, material before.
    @ViewBuilder func glassBackground<S: Shape>(_ shape: S, interactive: Bool = false, tint: Color? = nil) -> some View {
        if #available(iOS 26.0, *) {
            let base: Glass = tint.map { Glass.regular.tint($0.opacity(0.14)) } ?? .regular
            self.glassEffect(interactive ? base.interactive() : base, in: shape)
        } else {
            self.background(.regularMaterial, in: shape)
                .background(tint.map { shape.fill($0.opacity(0.12)) })
        }
    }
}

/// Dispatches a Lovelace card config to its native implementation.
struct CardView: View {
    let config: JSON
    @Environment(HAStore.self) private var store
    @Environment(\.screenWidth) private var width

    var body: some View {
        if Visibility.isVisible(config["visibility"], store: store, width: width) {
            content
        }
    }

    @ViewBuilder private var content: some View {
        let type = config["type"]?.string ?? ""
        switch type {
        case "tile", "custom:mushroom-light-card", "custom:mushroom-climate-card", "custom:mushroom-entity-card",
             "custom:mushroom-fan-card", "custom:mushroom-cover-card", "custom:mushroom-lock-card",
             "custom:mushroom-media-player-card", "custom:mushroom-person-card", "custom:mushroom-select-card",
             "custom:mushroom-number-card", "custom:mushroom-alarm-control-panel-card", "custom:mushroom-update-card":
            TileCard(config: config)
        case "entity", "sensor":
            TileCard(config: config)
        case "button":
            ButtonCard(config: config)
        case "heading":
            HeadingCard(config: config)
        case "custom:mushroom-title-card":
            MushroomTitleCard(config: config)
        case "markdown":
            MarkdownCard(config: config)
        case "entities":
            EntitiesCard(config: config)
        case "glance":
            GlanceCard(config: config)
        case "gauge":
            GaugeCard(config: config)
        case "history-graph":
            HistoryGraphCard(title: config["title"]?.string,
                             entities: entityList(config["entities"]),
                             hours: config["hours_to_show"]?.double ?? 24, config: config)
        case "custom:apexcharts-card":
            HistoryGraphCard(title: config["header"]?["title"]?.string,
                             entities: (config["series"]?.array ?? []).compactMap { s in
                                 s["entity"]?.string.map { ($0, s["name"]?.string) } },
                             hours: span(config["graph_span"]?.string) ?? 24, config: config)
        case "energy-grid-neutrality-gauge":
            GridNeutralityGaugeCard(config: config)
        case "statistics-graph":
            StatisticsGraphCard(config: config)
        case "conditional":
            if Visibility.isVisible(config["conditions"], store: store, width: width), let c = config["card"] {
                CardView(config: c)
            }
        case "vertical-stack", "masonry":
            VStack(spacing: 8) { cards }
        case "horizontal-stack":
            HStack(alignment: .top, spacing: 8) { cards }
        case "grid":
            GridCard(config: config)
        case "picture-entity", "picture-glance":
            PictureEntityCard(config: config)
        case "weather-forecast":
            WeatherCard(config: config)
        case "custom:mushroom-template-card", "custom:mushroom-legacy-template-card":
            TemplateTileCard(config: config)
        case "custom:mushroom-chips-card":
            ChipsCard(config: config)
        case "custom:auto-entities":
            AutoEntitiesCard(config: config)
        case "custom:mini-media-player", "media-control":
            MediaCard(config: config)
        case "custom:bubble-card":
            if config["card_type"]?.string == "pop-up" { EmptyView() } else { TileCard(config: config) }
        case "entity-filter":
            EntitiesCard(config: config)
        default:
            PlaceholderCard(type: type)
        }
    }

    @ViewBuilder private var cards: some View {
        ForEach(Array((config["cards"]?.array ?? []).enumerated()), id: \.offset) { _, c in
            CardView(config: c)
        }
    }

    private func span(_ s: String?) -> Double? {
        guard let s, let n = Double(s.dropLast()) else { return nil }
        switch s.last {
        case "h": return n
        case "d": return n * 24
        case "w": return n * 24 * 7
        default: return nil
        }
    }
}

/// `entities:` lists come as strings or {entity, name} objects.
func entityList(_ j: JSON?) -> [(String, String?)] {
    (j?.array ?? []).compactMap { e in
        if let s = e.string { return (s, nil) }
        if let id = e["entity"]?.string { return (id, e["name"]?.string) }
        return nil
    }
}

struct PlaceholderCard: View {
    let type: String
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "puzzlepiece.extension").foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text(type.replacingOccurrences(of: "custom:", with: "")).font(.subheadline.weight(.medium))
                Text("This card isn't implemented natively yet").font(.caption).foregroundStyle(.secondary)
            }
        }
        .card()
    }
}

struct GridCard: View {
    let config: JSON
    @Environment(HAStore.self) private var store
    @Environment(\.screenWidth) private var width

    var body: some View {
        let columns = max(1, config["columns"]?.int ?? 3)
        let cards = (config["cards"]?.array ?? []).filter { Visibility.isShown($0, store: store, width: width) }
        // HA: `square` defaults to true – every cell is as tall as it is wide.
        let square = config["square"]?.bool != false
        VStack(alignment: .leading, spacing: 8) {
            if let t = config["title"]?.string { Text(t).font(Typo.cardTitle).padding(.leading, 4) }
            Grid(horizontalSpacing: 8, verticalSpacing: 8) {
                ForEach(0..<Int(ceil(Double(cards.count) / Double(columns))), id: \.self) { row in
                    GridRow {
                        ForEach(0..<columns, id: \.self) { col in
                            let i = row * columns + col
                            if i >= cards.count {
                                Color.clear
                            } else if square {
                                Color.clear.aspectRatio(1, contentMode: .fit).overlay { CardView(config: cards[i]) }
                            } else {
                                CardView(config: cards[i])
                            }
                        }
                    }
                }
            }
        }
    }
}
