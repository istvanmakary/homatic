import SwiftUI

/// energy-grid-neutrality-gauge: today's net grid import (right) / export (left), from the Energy dashboard's grid sources.
struct GridNeutralityGaugeCard: View {
    let config: JSON
    @Environment(HAStore.self) private var store
    @State private var fromGrid: Double?
    @State private var toGrid: Double?
    @State private var failed = false

    private static let returnColor = Color(red: 0.64, green: 0.50, blue: 0.85)
    private static let importColor = Color(red: 0.73, green: 0.73, blue: 0.93)

    var body: some View {
        VStack(spacing: 6) {
            if let from = fromGrid, let to = toGrid {
                let net = from - to
                let range = max(from, to, 0.001)
                SemiGauge(value: net / range, left: Self.returnColor, right: Self.importColor) {
                    Text(verbatim: "\(String(format: "%.2f", abs(net))) kWh")
                        .font(Typo.bigValue)
                        .contentTransition(.numericText())
                }
                .frame(maxWidth: 260)
                Text(net > 0 ? String(localized: "Net import from the grid") : String(localized: "Net export to the grid"))
                    .font(Typo.caption)
                    .foregroundStyle(.secondary)
            } else if failed {
                Text("No grid source in the Energy settings").font(Typo.caption).foregroundStyle(.secondary)
            } else {
                ProgressView().frame(maxWidth: .infinity, minHeight: 120)
            }
        }
        .frame(maxWidth: .infinity)
        .card()
        .task(id: store.epoch) {
            while !Task.isCancelled {
                await load()
                try? await Task.sleep(nanoseconds: 300_000_000_000)
            }
        }
    }

    /// Sums today's hourly `change` of every grid import / export statistic (old flow_from/flow_to and new flat grid formats).
    private func load() async {
        guard let prefs = try? await store.connection.command(["type": "energy/get_prefs"]) else { return }
        var from: [String] = [], to: [String] = []
        for s in prefs["energy_sources"]?.array ?? [] where s["type"]?.string == "grid" {
            if let id = s["stat_energy_from"]?.string { from.append(id) }
            if let id = s["stat_energy_to"]?.string { to.append(id) }
            from += (s["flow_from"]?.array ?? []).compactMap { $0["stat_energy_from"]?.string }
            to += (s["flow_to"]?.array ?? []).compactMap { $0["stat_energy_to"]?.string }
        }
        guard !from.isEmpty || !to.isEmpty else { failed = true; return }
        let start = Calendar.current.startOfDay(for: Date.current)
        guard let r = try? await store.connection.command([
            "type": "recorder/statistics_during_period",
            "start_time": .string(ISO8601DateFormatter().string(from: start)),
            "statistic_ids": .array((from + to).map { .string($0) }),
            "period": "hour", "types": ["change"],
            "units": ["energy": "kWh"],
        ]) else { return }
        func sum(_ ids: [String]) -> Double {
            ids.reduce(0) { acc, id in acc + (r[id]?.array ?? []).reduce(0) { $0 + ($1["change"]?.double ?? 0) } }
        }
        withAnimation {
            fromGrid = sum(from)
            toGrid = sum(to)
        }
    }
}

/// Half-circle gauge for a value in -1…1: left half `left`, right half `right`, a marker at the value.
struct SemiGauge<Label: View>: View {
    let value: Double
    let left: Color
    let right: Color
    @ViewBuilder let label: () -> Label

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let thickness = w * 0.14
            let r = w / 2 - thickness / 2
            let center = CGPoint(x: w / 2, y: w / 2)
            let v = min(max(value, -1), 1)
            let marker = thickness * 0.75
            // -1 → 180°, 0 → 270° (top), 1 → 360°; pulled in at the ends so the marker stays inside the arc.
            let inset = asin(min(1, marker / 2 / r)) * 180 / .pi
            let angle = Angle(degrees: 270 + (90 - inset) * v)
            ZStack {
                arc(center, r, 180, 270).stroke(left, style: StrokeStyle(lineWidth: thickness))
                arc(center, r, 270, 360).stroke(right, style: StrokeStyle(lineWidth: thickness))
                Circle()
                    .fill(.white)
                    .overlay(Circle().stroke(.black.opacity(0.35), lineWidth: 1.5))
                    .frame(width: marker, height: marker)
                    .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
                    .position(x: center.x + r * cos(angle.radians), y: center.y + r * sin(angle.radians))
                    .animation(.spring(duration: 0.5), value: v)
                label()
                    .position(x: center.x, y: center.y - thickness * 0.9)
            }
        }
        // Room under the arc's baseline for the marker, so it doesn't sit on the caption.
        .aspectRatio(1.75, contentMode: .fit)
        .padding(.top, 4)
    }

    private func arc(_ c: CGPoint, _ r: CGFloat, _ from: Double, _ to: Double) -> Path {
        Path { p in p.addArc(center: c, radius: r, startAngle: .degrees(from), endAngle: .degrees(to), clockwise: false) }
    }
}
