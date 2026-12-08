import SwiftUI
import WidgetKit

/// Several entities' states in one widget, read-only: small 2, medium 4 (2 × 2), large 8 (list), lock screen
/// rectangular 3 (one line each). `link` wraps each entry (the extension: a link opening it in the app).
struct StatesWidgetView<Entry: View>: View {
    let items: [WidgetItem]
    let family: WidgetFamily
    var status: WidgetStatus = .live
    @ViewBuilder let link: (WidgetItem, AnyView) -> Entry

    static var capacity: [WidgetFamily: Int] {
        [.systemSmall: 2, .systemMedium: 4, .systemLarge: 8, .accessoryRectangular: 3]
    }

    var body: some View {
        let shown = Array(items.prefix(Self.capacity[family] ?? 4))
        if status == .signedOut {
            if family.isAccessory {
                Label("Sign in to Homatic first.", systemImage: "person.crop.circle.badge.exclamationmark").font(.caption)
            } else {
                WidgetMessage(symbol: "person.crop.circle.badge.exclamationmark", text: "Sign in to Homatic first.")
            }
        } else if shown.isEmpty {
            if family.isAccessory {
                Label("Choose devices", systemImage: "house").font(.caption)
            } else {
                WidgetMessage(symbol: "list.bullet.rectangle", text: "Hold the widget and choose Edit Widget to pick devices.")
            }
        } else {
            switch family {
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 1) {
                    ForEach(shown) { line($0) }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .widgetAccentable()
            case .systemMedium:
                // Two rows always (fixed cell height); a single row keeps the same cell size.
                Grid(horizontalSpacing: 8, verticalSpacing: 8) {
                    ForEach(0..<2, id: \.self) { r in
                        GridRow {
                            ForEach(0..<2, id: \.self) { c in
                                let i = r * 2 + c
                                if i < shown.count { link(shown[i], AnyView(cell(shown[i]))) } else { Color.clear }
                            }
                        }
                    }
                }
                .overlay(alignment: .topTrailing) { OfflineMark(status: status).offset(x: -6, y: 6) }
            case .systemLarge:
                VStack(spacing: 0) {
                    ForEach(Array(shown.enumerated()), id: \.element.id) { i, item in
                        if i > 0 { Divider().opacity(0.5) }
                        link(item, AnyView(row(item)))
                    }
                    Spacer(minLength: 0)
                }
                .overlay(alignment: .bottomTrailing) { OfflineMark(status: status) }
            default:
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(shown) { stacked($0) }
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .overlay(alignment: .topTrailing) { OfflineMark(status: status) }
            }
        }
    }

    private func value(_ item: WidgetItem) -> String {
        guard item.enabled else { return String(localized: "Not turned on") }
        return item.state.map { Format.stateText($0.model) } ?? "–"
    }

    private func color(_ item: WidgetItem) -> Color {
        guard item.enabled else { return .secondary }
        return item.state.flatMap { Format.stateColor($0.model) } ?? Theme.accent
    }

    private func icon(_ item: WidgetItem, size: CGFloat) -> some View {
        Image(systemName: item.symbol)
            .font(.system(size: size * 0.5, weight: .medium))
            .symbolRenderingMode(.hierarchical)
            .foregroundStyle(color(item))
            .frame(width: size, height: size)
            .background(Circle().fill(color(item).opacity(0.18)))
    }

    /// Small: icon + name on one line, the value under it.
    private func stacked(_ item: WidgetItem) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                icon(item, size: 22)
                Text(item.name).font(.caption.weight(.semibold)).foregroundStyle(.secondary).lineLimit(1)
            }
            Text(value(item))
                .font(.system(size: 22, weight: .semibold, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
        }
        .opacity(item.enabled ? 1 : 0.5)
    }

    /// Medium: a tile per entity – icon beside the value and name, so 2 × 2 fit the height.
    private func cell(_ item: WidgetItem) -> some View {
        HStack(spacing: 8) {
            icon(item, size: 28)
            VStack(alignment: .leading, spacing: 0) {
                Text(value(item))
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                Text(item.name).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .padding(.horizontal, 8)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.primary.opacity(0.06)))
        .opacity(item.enabled ? 1 : 0.5)
    }

    /// Large: icon, name, value on the right.
    private func row(_ item: WidgetItem) -> some View {
        HStack(spacing: 10) {
            icon(item, size: 30)
            Text(item.name).font(.subheadline.weight(.medium)).lineLimit(1)
            Spacer(minLength: 8)
            Text(value(item))
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(item.enabled ? .primary : .secondary)
                .lineLimit(1)
        }
        .padding(.vertical, 6)
        .opacity(item.enabled ? 1 : 0.5)
    }

    /// Lock screen: "icon name   value".
    private func line(_ item: WidgetItem) -> some View {
        HStack(spacing: 4) {
            Image(systemName: item.symbol).font(.caption2).frame(width: 14)
            Text(item.name).font(.caption).lineLimit(1)
            Spacer(minLength: 4)
            Text(value(item)).font(.caption.weight(.semibold)).lineLimit(1).layoutPriority(1)
        }
    }
}
