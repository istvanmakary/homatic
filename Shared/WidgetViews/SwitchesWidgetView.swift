import SwiftUI
import WidgetKit

/// Why a widget shows cached or no data.
enum WidgetStatus: Hashable {
    case live
    /// The server couldn't be reached: last known states.
    case offline
    case signedOut
}

/// Home screen switches: 1 (small), up to 4 (medium) or 8 (large) entities. `tile` wraps each tile in its action
/// (the extension's intent buttons; the catalog shows them as they are).
struct SwitchesWidgetView<Tile: View>: View {
    let items: [WidgetItem]
    let family: WidgetFamily
    var status: WidgetStatus = .live
    @ViewBuilder let tile: (WidgetItem) -> Tile

    static var capacity: [WidgetFamily: Int] { [.systemSmall: 1, .systemMedium: 4, .systemLarge: 8] }

    var body: some View {
        if status == .signedOut {
            WidgetMessage(symbol: "person.crop.circle.badge.exclamationmark", text: "Sign in to Homatic first.")
        } else if items.isEmpty {
            WidgetMessage(symbol: "square.grid.2x2", text: "Hold the widget and choose Edit Widget to pick devices.")
        } else if family == .systemSmall, let item = items.first {
            tile(item)
                .overlay(alignment: .topTrailing) { OfflineMark(status: status) }
        } else {
            let shown = Array(items.prefix(Self.capacity[family] ?? 4))
            let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 2)
            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(shown) { tile($0) }
            }
            .frame(maxHeight: .infinity, alignment: shown.count <= 2 ? .center : .top)
            .overlay(alignment: .topTrailing) { OfflineMark(status: status).offset(x: -8, y: 8) }
        }
    }
}

/// One entity: icon, name, state; lit in the state's colour while on. `large`: the small widget's single tile.
struct SwitchTile: View {
    let item: WidgetItem
    var large = false

    var body: some View {
        let e = item.state?.model
        let color = e.flatMap { Format.stateColor($0) } ?? .secondary
        let on = item.isOn || (item.isAction && !item.isUnavailable)
        VStack(alignment: .leading, spacing: large ? 6 : 2) {
            Image(systemName: item.symbol)
                .font(.system(size: large ? 26 : 17, weight: .medium))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(on ? color : .secondary)
                .frame(width: large ? 44 : 30, height: large ? 44 : 30)
                .background(Circle().fill((on ? color : Color.secondary).opacity(on ? 0.2 : 0.12)))
            if large { Spacer(minLength: 0) }
            Text(item.name)
                .font((large ? Font.subheadline : .caption).weight(.semibold))
                .lineLimit(large ? 3 : 1)
                .minimumScaleFactor(0.85)
            Text(secondary(e))
                .font(large ? .caption : .caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, maxHeight: large ? .infinity : nil, alignment: .leading)
        .padding(large ? 0 : 8)
        .background {
            if !large {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(on && Format.tintsCard(e ?? EntityModel(id: item.id)) ? color.opacity(0.18) : Color.primary.opacity(0.06))
            }
        }
        .opacity((item.isUnavailable && item.state != nil) || !item.enabled ? 0.5 : 1)
        .contentShape(Rectangle())
    }

    /// Scenes / scripts / buttons: their state is the last run's time – say what a tap does instead.
    private func secondary(_ e: EntityModel?) -> String {
        guard item.enabled else { return String(localized: "Not turned on") }
        guard let e else { return "–" }
        if item.isAction, !e.isUnavailable, !(e.domain == "script" && e.state == "on") { return String(localized: "Tap to run") }
        return Format.tileSecondary(e)
    }
}

/// Small "last known state" mark when the server couldn't be reached.
struct OfflineMark: View {
    let status: WidgetStatus

    var body: some View {
        if status == .offline {
            Image(systemName: "wifi.slash")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.secondary)
                .accessibilityLabel(Text("Offline – last known state"))
        }
    }
}

struct WidgetMessage: View {
    let symbol: String
    let text: LocalizedStringKey

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: symbol).font(.title3).foregroundStyle(Theme.accent)
            Text(text).font(.caption).multilineTextAlignment(.center).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// The widgets' background: the app's navy → violet look in dark mode, a light tint otherwise.
struct WidgetBackground: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            LinearGradient(colors: scheme == .dark
                           ? [Color(red: 0.07, green: 0.11, blue: 0.23), Color(red: 0.03, green: 0.05, blue: 0.12)]
                           : [Color(red: 0.95, green: 0.96, blue: 1.0), Color(red: 0.98, green: 0.97, blue: 1.0)],
                           startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [Theme.violet.opacity(scheme == .dark ? 0.25 : 0.10), .clear],
                           center: .topTrailing, startRadius: 0, endRadius: 220)
        }
    }
}
