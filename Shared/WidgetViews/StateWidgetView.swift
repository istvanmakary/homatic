import SwiftUI
import WidgetKit

/// One entity's state, read-only (a tap opens it in the app): home screen small / medium, lock screen
/// circular (gauge), rectangular and inline.
struct StateWidgetView: View {
    let item: WidgetItem?
    let family: WidgetFamily
    var status: WidgetStatus = .live
    /// Catalog: "x minutes ago" as fixed text from the pinned clock, so screenshots don't change from run to run.
    var fixedTime = false

    var body: some View {
        if status == .signedOut {
            if family.isAccessory {
                Image(systemName: "person.crop.circle.badge.exclamationmark")
            } else {
                WidgetMessage(symbol: "person.crop.circle.badge.exclamationmark", text: "Sign in to Homatic first.")
            }
        } else if let item {
            switch family {
            case .accessoryCircular: circular(item)
            case .accessoryRectangular: rectangular(item)
            case .accessoryInline: inline(item)
            default: tile(item)
            }
        } else if family.isAccessory {
            Image(systemName: "house")
        } else {
            WidgetMessage(symbol: "gauge.with.dots.needle.33percent", text: "Hold the widget and choose Edit Widget to pick a device.")
        }
    }

    private func value(_ item: WidgetItem) -> String {
        guard item.enabled else { return String(localized: "Not turned on") }
        return item.state.map { Format.stateText($0.model) } ?? "–"
    }

    private func color(_ item: WidgetItem) -> Color {
        item.state.flatMap { Format.stateColor($0.model) } ?? Theme.accent
    }

    // MARK: Home screen

    private func tile(_ item: WidgetItem) -> some View {
        let e = item.state?.model
        return VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .top) {
                Image(systemName: item.symbol)
                    .font(.system(size: 20, weight: .medium))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(color(item))
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(color(item).opacity(0.18)))
                Spacer(minLength: 0)
                OfflineMark(status: status)
            }
            Spacer(minLength: 0)
            Text(value(item))
                .font(.system(size: family == .systemSmall ? 30 : 34, weight: .semibold, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .contentTransition(.numericText())
            Text(item.name)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
                .lineLimit(family == .systemSmall ? 2 : 1)
            if family == .systemMedium, let e, e.lastChanged > .distantPast {
                since(e.lastChanged)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private func since(_ d: Date) -> Text {
        fixedTime ? Text(Format.relative(d)) : Text(d, style: .relative)
    }

    // MARK: Lock screen

    /// 0…1 for a gauge: percentages (humidity, battery, position), else nil.
    private func fraction(_ item: WidgetItem) -> Double? {
        guard let e = item.state?.model else { return nil }
        if e.unit == "%", let v = e.numericState { return min(max(v / 100, 0), 1) }
        if let p = e.attributes["current_position"]?.double { return min(max(p / 100, 0), 1) }
        return nil
    }

    @ViewBuilder private func circular(_ item: WidgetItem) -> some View {
        if let f = fraction(item) {
            Gauge(value: f) {
                Image(systemName: item.symbol)
            } currentValueLabel: {
                Text(item.state?.model.numericState.map { "\(Int($0.rounded()))" } ?? value(item))
            }
            .gaugeStyle(.accessoryCircularCapacity)
        } else {
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 0) {
                    Image(systemName: item.symbol).font(.system(size: 14, weight: .semibold))
                    Text(value(item))
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .padding(.horizontal, 4)
                }
            }
        }
    }

    private func rectangular(_ item: WidgetItem) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Label(item.name, systemImage: item.symbol)
                .font(.caption.weight(.semibold))
                .lineLimit(1)
            Text(value(item))
                .font(.system(size: 22, weight: .semibold, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            if let e = item.state?.model, e.lastChanged > .distantPast {
                since(e.lastChanged).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .widgetAccentable()
    }

    private func inline(_ item: WidgetItem) -> some View {
        Label("\(item.name): \(value(item))", systemImage: item.symbol)
    }
}

extension WidgetFamily {
    var isAccessory: Bool { [.accessoryCircular, .accessoryRectangular, .accessoryInline].contains(self) }
}
