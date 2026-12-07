import SwiftUI

/// 270° ring (open at the bottom) for a 0…1 value; drag along it to change. The coloured arc is the value – no knob.
struct DialRing<Center: View>: View {
    let value: Double
    let color: Color
    var enabled = true
    /// The drag started on the ring (not in the middle / outside, e.g. while scrolling past).
    @State private var grabbed = false
    @State private var last: Double?
    let onChange: (Double) -> Void
    let onEnd: (Double) -> Void
    @ViewBuilder let center: () -> Center

    private static var start: Double { 135 }
    private static var sweep: Double { 270 }

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            let line = size * 0.09
            let r = size / 2 - line / 2
            let c = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
            let v = min(max(value, 0), 1)
            ZStack {
                ring(to: 1).stroke(.quaternary, style: StrokeStyle(lineWidth: line, lineCap: .round))
                ring(to: v).stroke(color, style: StrokeStyle(lineWidth: line, lineCap: .round))
                    .animation(.snappy(duration: 0.25), value: v)
                center().position(c)
            }
            .frame(width: size, height: size)
            .position(c)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 4)
                .onChanged { g in
                    guard enabled else { return }
                    if last == nil {
                        let d = hypot(g.startLocation.x - c.x, g.startLocation.y - c.y)
                        grabbed = abs(d - r) < line * 1.6
                        last = value
                    }
                    guard grabbed, let v = Self.value(at: g.location, center: c, previous: last ?? value) else { return }
                    last = v
                    onChange(v)
                }
                .onEnded { _ in
                    if enabled, grabbed, let v = last { onEnd(v) }
                    grabbed = false
                    last = nil
                })
        }
        .aspectRatio(1, contentMode: .fit)
    }

    private func ring(to v: Double) -> some Shape {
        Circle().trim(from: 0, to: Self.sweep / 360 * v).rotation(.degrees(Self.start))
    }

    /// Touch → 0…1 along the arc. In the gap at the bottom it sticks to the end the finger came from (from near 1 it stays
    /// 1, from near 0 it stays 0) – never jumps across. Too close to the centre: no value.
    static func value(at p: CGPoint, center c: CGPoint, previous: Double) -> Double? {
        guard hypot(p.x - c.x, p.y - c.y) > 12 else { return nil }
        var a = atan2(p.y - c.y, p.x - c.x) * 180 / .pi
        if a < 0 { a += 360 }
        let rel = (a - start + 360).truncatingRemainder(dividingBy: 360)
        if rel > sweep { return previous > 0.5 ? 1 : 0 }
        let v = rel / sweep
        // A jump of more than half the ring in one step is the finger crossing the gap: hold the end.
        if abs(v - previous) > 0.5 { return previous > 0.5 ? 1 : 0 }
        return v
    }
}

/// light card: brightness ring, tap the middle to toggle.
struct LightCard: View {
    let config: JSON
    @Environment(HAStore.self) private var store
    @State private var local: Double?

    var body: some View {
        let id = config["entity"]?.string ?? ""
        let e = store.entity(id)
        let on = e.state == "on"
        let dimmable = e.attributes["brightness"] != nil
            || !(e.attributes["supported_color_modes"]?.array?.compactMap(\.string).allSatisfy { $0 == "onoff" } ?? true)
        let brightness = local ?? (on ? (e.attributes["brightness"]?.double ?? 255) / 255 : 0)
        let color = Format.stateColor(e, config: config["color"]?.string) ?? HAColor.amber
        VStack(spacing: 8) {
            DialRing(value: brightness, color: on ? color : .secondary, enabled: dimmable && !e.isUnavailable,
                     onChange: { local = max(0.01, $0) },
                     onEnd: { v in
                         local = max(0.01, v)
                         store.perform("light", "turn_on", entityID: id, data: ["brightness_pct": .number(max(1, (v * 100).rounded()))])
                         Task { try? await Task.sleep(nanoseconds: 2_000_000_000); local = nil }
                     }) {
                VStack(spacing: 4) {
                    EntityIcon(symbol: Icons.symbol(mdi: config["icon"]?.string, entity: e), color: on ? color : .secondary,
                               size: 52, filled: on)
                        .onTapGesture { store.toggle(e); Actions.haptic() }
                    Text(on && dimmable ? "\(Int((brightness * 100).rounded())) %" : Format.stateText(e))
                        .font(Typo.bigValue)
                        .contentTransition(.numericText())
                }
            }
            .frame(maxWidth: 190)
            .padding(.top, 10)
            Text(config["name"]?.string ?? e.name).font(Typo.tileName).lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .card(padding: 16)
        .actionPending(id, store: store)
    }
}

/// thermostat / humidifier card: target on the ring (measured value as a dot), −/+ below, debounced like `TargetStepper`.
struct TargetDialCard: View {
    enum Kind { case climate, humidifier }
    let config: JSON
    let kind: Kind
    @Environment(HAStore.self) private var store
    @State private var target: Double?
    @State private var sendTask: Task<Void, Never>?

    var body: some View {
        let id = config["entity"]?.string ?? ""
        let e = store.entity(id)
        let r = range(e)
        let set = target ?? targetValue(e)
        let current = currentValue(e)
        let off = e.state == "off" || e.isUnavailable
        let color = off ? Color.secondary : accent(e)
        VStack(spacing: 6) {
            Text(config["name"]?.string ?? e.name).font(Typo.tileName).lineLimit(1)
                .padding(.top, 2).padding(.bottom, 14)
            DialRing(value: off ? 0 : set.map { (r.min...r.max).fraction($0) } ?? 0, color: color,
                     enabled: !off && set != nil,
                     onChange: { v in withAnimation(.snappy) { target = snap(r.min + v * (r.max - r.min), r) } },
                     onEnd: { change(snap(r.min + $0 * (r.max - r.min), r), entity: e) }) {
                VStack(spacing: 2) {
                    if !e.isUnavailable { Text(actionText(e)).font(Typo.caption).foregroundStyle(.secondary) }
                    if let set, !off {
                        Text(verbatim: format(set, step: r.step) + unit)
                            .font(.system(size: 34, weight: .semibold, design: .rounded).monospacedDigit())
                            .contentTransition(.numericText())
                    } else {
                        Text(Format.stateText(e)).font(.system(size: 28, weight: .semibold, design: .rounded))
                    }
                    if let current {
                        Label { Text(verbatim: format(current, step: 0.1) + unit) } icon: {
                            Image(systemName: kind == .climate ? "thermometer.medium" : "humidity")
                        }
                        .font(Typo.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .frame(maxWidth: 200)
            HStack(spacing: 18) {
                stepButton("minus", enabled: !off && set != nil) { if let set { change(max(r.min, set - r.step), entity: e) } }
                modeButton(e)
                stepButton("plus", enabled: !off && set != nil) { if let set { change(min(r.max, set + r.step), entity: e) } }
            }
        }
        .frame(maxWidth: .infinity)
        .card(padding: 16)
        .actionPending(id, store: store)
        .lovelaceActions(["tap_action": ["action": "none"]], entityID: id)
    }

    private var unit: String { kind == .climate ? " °C" : " %" }

    private func range(_ e: EntityModel) -> (min: Double, max: Double, step: Double) {
        switch kind {
        case .climate:
            return (e.attributes["min_temp"]?.double ?? 7, e.attributes["max_temp"]?.double ?? 35,
                    e.attributes["target_temp_step"]?.double ?? (e.attributes["temperature_unit"]?.string == "°F" ? 1 : 0.5))
        case .humidifier:
            return (e.attributes["min_humidity"]?.double ?? 0, e.attributes["max_humidity"]?.double ?? 100, 1)
        }
    }

    private func targetValue(_ e: EntityModel) -> Double? {
        e.attributes[kind == .climate ? "temperature" : "humidity"]?.double
    }

    private func currentValue(_ e: EntityModel) -> Double? {
        e.attributes[kind == .climate ? "current_temperature" : "current_humidity"]?.double
    }

    private func accent(_ e: EntityModel) -> Color {
        if kind == .humidifier { return HAColor.lightBlue }
        switch e.attributes["hvac_action"]?.string ?? e.state {
        case "cooling", "cool": return HAColor.blue
        case "idle": return HAColor.amber
        default: return HAColor.deepOrange
        }
    }

    private func actionText(_ e: EntityModel) -> String {
        if kind == .climate, let a = e.attributes["hvac_action"]?.string { return Format.stateWord(a) }
        if kind == .humidifier, let a = e.attributes["action"]?.string {
            switch a {
            case "humidifying": return String(localized: "Humidifying")
            case "drying": return String(localized: "Drying")
            case "idle": return String(localized: "Idle")
            default: return Format.stateWord(a)
            }
        }
        return Format.stateWord(e.state)
    }

    private func snap(_ v: Double, _ r: (min: Double, max: Double, step: Double)) -> Double {
        min(r.max, max(r.min, (v / r.step).rounded() * r.step))
    }

    private func format(_ v: Double, step: Double) -> String {
        v.formatted(.number.precision(.fractionLength(step < 1 ? 1 : 0)))
    }

    private func stepButton(_ symbol: String, enabled: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.title3.weight(.semibold)).frame(width: 44, height: 44)
        }
        .buttonStyle(.plain)
        .glassBackground(Circle(), interactive: true)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.4)
    }

    /// Climate: HVAC mode menu; humidifier: on / off.
    @ViewBuilder private func modeButton(_ e: EntityModel) -> some View {
        switch kind {
        case .climate:
            let modes = (e.attributes["hvac_modes"]?.array ?? []).compactMap(\.string)
            Menu {
                ForEach(modes, id: \.self) { m in
                    Button(Format.stateWord(m)) {
                        store.perform("climate", "set_hvac_mode", entityID: e.id, data: ["hvac_mode": .string(m)])
                    }
                }
            } label: {
                Image(systemName: modeSymbol(e.state)).font(.title3).frame(width: 44, height: 44)
            }
            .glassBackground(Circle(), interactive: true)
            .disabled(modes.isEmpty)
        case .humidifier:
            Button { store.toggle(e); Actions.haptic() } label: {
                Image(systemName: "power").font(.title3).frame(width: 44, height: 44)
                    .foregroundStyle(e.state == "on" ? HAColor.lightBlue : .secondary)
            }
            .buttonStyle(.plain)
            .glassBackground(Circle(), interactive: true)
        }
    }

    private func modeSymbol(_ mode: String) -> String {
        switch mode {
        case "heat": return "flame.fill"
        case "cool": return "snowflake"
        case "heat_cool", "auto": return "thermometer.variable.and.figure"
        case "dry": return "drop.degreesign"
        case "fan_only": return "fan.fill"
        default: return "power"
        }
    }

    private func change(_ v: Double, entity e: EntityModel) {
        withAnimation { target = v }
        Actions.haptic()
        sendTask?.cancel()
        sendTask = Task {
            try? await Task.sleep(nanoseconds: 700_000_000)
            guard !Task.isCancelled else { return }
            switch kind {
            case .climate: store.perform("climate", "set_temperature", entityID: e.id, data: ["temperature": .number(v)])
            case .humidifier: store.perform("humidifier", "set_humidity", entityID: e.id, data: ["humidity": .number(v)])
            }
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            target = nil
        }
    }
}

extension ClosedRange where Bound == Double {
    /// Where `v` sits in the range, 0…1.
    func fraction(_ v: Double) -> Double {
        upperBound > lowerBound ? Swift.min(Swift.max((v - lowerBound) / (upperBound - lowerBound), 0), 1) : 0
    }
}
