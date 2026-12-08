import SwiftUI

/// Native "more-info": domain-specific controls + attributes.
struct MoreInfoSheet: View {
    let entityID: String
    /// The card's `icon`, if any.
    var icon: String?
    @Environment(HAStore.self) private var store
    @State private var logbook = LogbookModel()
    private var activities: LiveActivities { .shared }

    var body: some View {
        let e = store.entity(entityID)
        NavigationStack {
            List {
                Section {
                    VStack(spacing: 10) {
                        EntityIcon(symbol: Icons.symbol(mdi: icon, entity: e),
                                   color: Format.stateColor(e) ?? .secondary, size: 64, filled: Format.isActive(e))
                        Text(Format.tileSecondary(e)).font(.title2.weight(.semibold)).contentTransition(.numericText())
                        Text("Last changed: \(Format.relative(e.lastChanged))")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .listRowBackground(Color.clear)
                }
                controls(e)
                if e.domain == "climate" || e.domain == "water_heater" {
                    Section("History (24 hours)") {
                        ClimateHistoryChart(entityID: e.id, hours: 24)
                            .padding(.vertical, 4)
                        statisticsLink(e)
                    }
                } else if Self.historyDomains.contains(e.domain) {
                    Section("History (24 hours)") {
                        HistoryChart(entities: [(e.id, nil)], hours: 24)
                            .padding(.vertical, 4)
                        statisticsLink(e)
                    }
                } else if !Self.noStatistics.contains(e.domain) {
                    Section { statisticsLink(e) }
                }
                if showsLogbook(e) {
                    EntityLogbookSections(entity: e, model: logbook)
                }
                liveActivity(e)
                Section("Attributes") {
                    ForEach(e.attributes.keys.sorted().filter { !hidden.contains($0) }, id: \.self) { k in
                        LabeledContent(Format.humanize(k), value: Format.attributeText(e, k) ?? e.attributes[k]?.displayString ?? "")
                    }
                    LabeledContent("Entity", value: e.id)
                }
            }
            .actionPending(e.id, store: store)
            .navigationTitle(e.name)
            .navigationBarTitleDisplayMode(.inline)
            // Reload on every new state (and reconnect) so the newest change shows up at the top.
            .task(id: "\(e.lastChanged.timeIntervalSince1970)|\(store.epoch)") {
                guard showsLogbook(e) else { return }
                await logbook.load(store, entityID: e.id, hours: 48)
            }
        }
    }

    /// Stateless / momentary entities: nothing to chart.
    private static let noStatistics: Set<String> = ["button", "input_button", "scene", "script", "event", "image", "camera",
                                                    "notify", "tts", "stt", "conversation"]

    /// Lock screen / Dynamic Island, updated while the app runs.
    @ViewBuilder private func liveActivity(_ e: EntityModel) -> some View {
        if activities.enabled, e.exists {
            Section {
                if activities.following.contains(e.id) {
                    Button("Stop Live Activity", systemImage: "pin.slash") { activities.stop(e.id) }
                } else {
                    Button("Follow in Live Activity", systemImage: "pin") { activities.start(e) }
                }
            } footer: {
                Text("Shows the state on the lock screen. Updates while Homatic is open.")
            }
        }
    }

    private func statisticsLink(_ e: EntityModel) -> some View {
        NavigationLink {
            StatisticsScreen(title: nil, entities: [(e.id, nil)])
        } label: {
            Label("Statistics", systemImage: "chart.xyaxis.line")
        }
    }

    private static let historyDomains: Set<String> = ["sensor", "binary_sensor", "input_number", "number"]

    /// Everything but numeric sensors: those have the chart, and HA's logbook skips continuous sensors anyway.
    private func showsLogbook(_ e: EntityModel) -> Bool {
        !(e.domain == "sensor" && (e.numericState != nil || e.unit != nil))
    }

    private let hidden: Set<String> = ["friendly_name", "icon", "entity_picture", "supported_features", "access_token",
                                       "hvac_modes", "options", "editable", "id", "min", "max", "step", "mode"]

    @ViewBuilder private func controls(_ e: EntityModel) -> some View {
        switch e.domain {
        case "light":
            Section {
                Toggle("On", isOn: Binding(get: { e.state == "on" }, set: { _ in store.toggle(e) }))
                if e.state == "on" {
                    BrightnessSlider(entity: e)
                }
            }
        case "switch", "input_boolean", "fan", "automation", "siren":
            Section { Toggle("On", isOn: Binding(get: { e.state == "on" }, set: { _ in store.toggle(e) })) }
        case "climate":
            ClimateControls(entity: e)
        case "water_heater":
            TargetStepper(entity: e, domain: "water_heater", service: "set_temperature")
        case "input_select", "select":
            Section {
                Picker("Option", selection: Binding(get: { e.state }, set: { v in
                    store.callService(e.domain, "select_option", entityID: e.id, data: ["option": .string(v)])
                })) {
                    ForEach((e.attributes["options"]?.array ?? []).compactMap(\.string), id: \.self) { Text($0).tag($0) }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            }
        case "input_number", "number":
            NumberControl(entity: e)
        case "lock":
            Section {
                Button { store.toggle(e) } label: {
                    Text(e.state == "locked" ? String(localized: "Unlock") : String(localized: "Lock")).pendingIndicator()
                }
            }
        case "cover":
            Section {
                HStack {
                    Button { store.perform("cover", "open_cover", entityID: e.id) } label: { Label(String(localized: "cover.open", defaultValue: "Open"), systemImage: "chevron.up") }
                    Spacer()
                    Button { store.perform("cover", "stop_cover", entityID: e.id) } label: { Label("Stop", systemImage: "stop.fill") }
                    Spacer()
                    Button { store.perform("cover", "close_cover", entityID: e.id) } label: { Label("Close", systemImage: "chevron.down") }
                }
                .buttonStyle(.borderless)
            }
        case "button", "input_button", "script", "scene":
            Section { Button { store.toggle(e) } label: { Text("Run").pendingIndicator() } }
        case "media_player":
            Section {
                HStack(spacing: 28) {
                    Button { store.callService("media_player", "media_previous_track", entityID: e.id) } label: { Image(systemName: "backward.fill") }
                    Button { store.callService("media_player", "media_play_pause", entityID: e.id) } label: {
                        Image(systemName: e.state == "playing" ? "pause.fill" : "play.fill") }
                    Button { store.callService("media_player", "media_next_track", entityID: e.id) } label: { Image(systemName: "forward.fill") }
                    Spacer()
                    Button { store.callService("media_player", "toggle", entityID: e.id) } label: { Image(systemName: "power") }
                }
                .buttonStyle(.borderless)
                .font(.title3)
                if let v = e.attributes["volume_level"]?.double {
                    Slider(value: Binding(get: { v }, set: { nv in
                        store.callService("media_player", "volume_set", entityID: e.id, data: ["volume_level": .number(nv)]) }), in: 0...1)
                }
            }
        default:
            EmptyView()
        }
    }
}

struct BrightnessSlider: View {
    let entity: EntityModel
    @Environment(HAStore.self) private var store
    @State private var value: Double = 0
    @State private var editing = false

    var body: some View {
        HStack {
            Image(systemName: "sun.min")
            Slider(value: $value, in: 1...100, step: 1) { editing = $0 }
            Image(systemName: "sun.max")
        }
        .onAppear { sync() }
        .onChange(of: entity.attributes["brightness"]) { _, _ in if !editing { sync() } }
        .onChange(of: value) { _, v in
            guard editing else { return }
            store.callService("light", "turn_on", entityID: entity.id, data: ["brightness_pct": .number(v)])
        }
    }

    private func sync() { value = ((entity.attributes["brightness"]?.double ?? 0) / 255 * 100).rounded() }
}

struct ClimateControls: View {
    let entity: EntityModel
    @Environment(HAStore.self) private var store

    var body: some View {
        TargetStepper(entity: entity, domain: "climate", service: "set_temperature")
        Section {
            let modes = (entity.attributes["hvac_modes"]?.array ?? []).compactMap(\.string)
            if !modes.isEmpty {
                Picker("Mode", selection: Binding(get: { entity.state }, set: { m in
                    store.callService("climate", "set_hvac_mode", entityID: entity.id, data: ["hvac_mode": .string(m)])
                })) {
                    ForEach(modes, id: \.self) { Text(Format.stateWord($0)).tag($0) }
                }
            }
            let presets = (entity.attributes["preset_modes"]?.array ?? []).compactMap(\.string)
            if !presets.isEmpty {
                Picker("Preset", selection: Binding(get: { entity.attributes["preset_mode"]?.string ?? "" }, set: { p in
                    store.callService("climate", "set_preset_mode", entityID: entity.id, data: ["preset_mode": .string(p)])
                })) {
                    ForEach(presets, id: \.self) { Text(Format.stateWord($0)).tag($0) }
                }
            }
        }
    }
}

/// Target temperature with debounce, so taps feel instant and the server gets one call.
struct TargetStepper: View {
    let entity: EntityModel
    let domain: String
    let service: String
    @Environment(HAStore.self) private var store
    @State private var target: Double?
    @State private var sendTask: Task<Void, Never>?

    var body: some View {
        let step = entity.attributes["target_temp_step"]?.double ?? 0.5
        let minT = entity.attributes["min_temp"]?.double ?? 5
        let maxT = entity.attributes["max_temp"]?.double ?? 35
        let current = target ?? entity.attributes["temperature"]?.double
        if let current {
            Section("Target") {
                HStack {
                    Button { change(max(minT, current - step)) } label: { Image(systemName: "minus.circle.fill").font(.largeTitle) }
                    Spacer()
                    Text(verbatim: "\(current.formatted(.number.precision(.fractionLength(step < 1 ? 1 : 0)))) °C")
                        .font(.system(size: 40, weight: .semibold, design: .rounded))
                        .contentTransition(.numericText())
                    Spacer()
                    Button { change(min(maxT, current + step)) } label: { Image(systemName: "plus.circle.fill").font(.largeTitle) }
                }
                .buttonStyle(.borderless)
                .foregroundStyle(.orange)
            }
        }
    }

    private func change(_ v: Double) {
        withAnimation { target = v }
        Actions.haptic()
        sendTask?.cancel()
        sendTask = Task {
            try? await Task.sleep(nanoseconds: 700_000_000)
            guard !Task.isCancelled else { return }
            store.callService(domain, service, entityID: entity.id, data: ["temperature": .number(v)])
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            target = nil
        }
    }
}

struct NumberControl: View {
    let entity: EntityModel
    @Environment(HAStore.self) private var store

    var body: some View {
        let step = entity.attributes["step"]?.double ?? 1
        let minV = entity.attributes["min"]?.double ?? 0
        let maxV = entity.attributes["max"]?.double ?? 100
        let v = entity.numericState ?? minV
        Section {
            Stepper(value: Binding(get: { v }, set: { nv in
                store.callService(entity.domain, "set_value", entityID: entity.id, data: ["value": .number(nv)])
            }), in: minV...maxV, step: step) {
                Text(Format.stateText(entity)).font(.title3.weight(.semibold))
            }
        }
    }
}
