import SwiftUI

/// todo-list: open items (tap the circle to complete), completed ones underneath, a field to add a new one.
struct TodoListCard: View {
    let config: JSON
    @Environment(HAStore.self) private var store
    @State private var items: [JSON] = []
    @State private var loaded = false
    @State private var newItem = ""
    @State private var showDone = false

    var body: some View {
        // The old shopping-list card has no entity: it is the built-in shopping list.
        let id = config["entity"]?.string ?? "todo.shopping_list"
        let e = store.entity(id)
        let open = items.filter { $0["status"]?.string != "completed" }
        let done = items.filter { $0["status"]?.string == "completed" }
        VStack(alignment: .leading, spacing: 4) {
            Text(config["title"]?.string ?? e.name).font(Typo.cardTitle).padding(.bottom, 4)
            if !loaded {
                ProgressView().frame(maxWidth: .infinity, minHeight: 60)
            } else {
                if open.isEmpty { Text("Nothing to do").font(Typo.caption).foregroundStyle(.secondary).padding(.vertical, 6) }
                ForEach(Array(open.enumerated()), id: \.offset) { _, it in row(it, done: false, entity: id) }
                if config["hide_create"]?.bool != true {
                    HStack(spacing: 10) {
                        Image(systemName: "plus").foregroundStyle(.secondary).frame(width: 26)
                        TextField("Add item", text: $newItem)
                            .font(Typo.rowName)
                            .submitLabel(.done)
                            .onSubmit { add(id) }
                    }
                    .padding(.vertical, 6)
                }
                if !done.isEmpty, config["hide_completed"]?.bool != true {
                    Button { withAnimation(.snappy) { showDone.toggle() } } label: {
                        HStack {
                            Text("Completed (\(done.count))").font(Typo.caption)
                            Spacer()
                            Image(systemName: showDone ? "chevron.up" : "chevron.down").font(.caption)
                        }
                        .foregroundStyle(.secondary)
                        .padding(.top, 6)
                    }
                    .buttonStyle(.plain)
                    if showDone {
                        ForEach(Array(done.enumerated()), id: \.offset) { _, it in row(it, done: true, entity: id) }
                    }
                }
            }
        }
        .card()
        // The entity's state is the open item count: reload whenever it (or the connection) changes.
        .task(id: "\(e.state)|\(e.lastUpdated.timeIntervalSince1970)|\(store.epoch)") { await load(id) }
    }

    private func row(_ it: JSON, done: Bool, entity: String) -> some View {
        HStack(spacing: 10) {
            Button {
                guard let uid = it["uid"]?.string else { return }
                Actions.haptic()
                store.perform("todo", "update_item", entityID: entity,
                              data: ["item": .string(uid), "status": .string(done ? "needs_action" : "completed")])
            } label: {
                Image(systemName: done ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(done ? AnyShapeStyle(HAColor.green) : AnyShapeStyle(.secondary))
                    .frame(width: 26)
            }
            .buttonStyle(.plain)
            VStack(alignment: .leading, spacing: 1) {
                Text(it["summary"]?.string ?? "").font(Typo.rowName)
                    .strikethrough(done).foregroundStyle(done ? .secondary : .primary)
                if let due = it["due"]?.string { Text(Self.dueText(due)).font(Typo.caption).foregroundStyle(.secondary) }
            }
            Spacer()
        }
        .padding(.vertical, 5)
    }

    static func dueText(_ s: String) -> String {
        if let d = ISO8601DateFormatter().date(from: s) { return d.formatted(.dateTime.month(.abbreviated).day().hour().minute()) }
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f.date(from: s).map { $0.formatted(.dateTime.month(.abbreviated).day()) } ?? s
    }

    private func add(_ id: String) {
        let text = newItem.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return }
        newItem = ""
        store.perform("todo", "add_item", entityID: id, data: ["item": .string(text)])
    }

    private func load(_ id: String) async {
        if let r = try? await store.connection.command(["type": "todo/item/list", "entity_id": .string(id)]) {
            items = r["items"]?.array ?? []
        }
        loaded = true
    }
}

/// calendar card: the coming week's events of the given calendars, grouped by day.
struct CalendarCard: View {
    let config: JSON
    @Environment(HAStore.self) private var store
    @State private var events: [Event] = []
    @State private var loaded = false

    struct Event: Identifiable {
        let id = UUID()
        let calendar: String
        let summary: String
        let start: Date
        let end: Date
        let allDay: Bool
        let location: String?
    }

    var body: some View {
        let ids = entityList(config["entities"]).map(\.0)
        VStack(alignment: .leading, spacing: 8) {
            if let t = config["title"]?.string { Text(t).font(Typo.cardTitle) }
            if !loaded {
                ProgressView().frame(maxWidth: .infinity, minHeight: 60)
            } else if events.isEmpty {
                Text("No upcoming events").font(Typo.caption).foregroundStyle(.secondary)
            } else {
                let days = Dictionary(grouping: events) { Calendar.current.startOfDay(for: $0.start) }
                ForEach(days.keys.sorted(), id: \.self) { day in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(dayTitle(day)).font(Typo.caption).foregroundStyle(.secondary)
                        ForEach(days[day] ?? []) { ev in
                            HStack(alignment: .top, spacing: 10) {
                                RoundedRectangle(cornerRadius: 2).fill(color(ev.calendar, ids)).frame(width: 4)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(ev.summary).font(Typo.rowName)
                                    Text(timeText(ev)).font(Typo.caption).foregroundStyle(.secondary)
                                }
                            }
                            .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .task(id: store.epoch) { await load(ids) }
    }

    private func color(_ cal: String, _ ids: [String]) -> Color {
        chartPalette[(ids.firstIndex(of: cal) ?? 0) % chartPalette.count]
    }

    private func dayTitle(_ d: Date) -> String {
        let cal = Calendar.current, now = Date.current
        if cal.isDate(d, inSameDayAs: now) { return String(localized: "Today") }
        if let t = cal.date(byAdding: .day, value: 1, to: now), cal.isDate(d, inSameDayAs: t) { return String(localized: "Tomorrow") }
        return d.formatted(.dateTime.weekday(.wide).month(.wide).day())
    }

    private func timeText(_ ev: Event) -> String {
        if ev.allDay { return String(localized: "All day") }
        let t = "\(ev.start.formatted(date: .omitted, time: .shortened)) – \(ev.end.formatted(date: .omitted, time: .shortened))"
        return ev.location.map { "\(t) · \($0)" } ?? t
    }

    private func load(_ ids: [String]) async {
        let start = Calendar.current.startOfDay(for: Date.current)
        let days = config["days_to_show"]?.double ?? 7
        let f = ISO8601DateFormatter()
        var out: [Event] = []
        for id in ids {
            guard let r = try? await store.connection.callServiceResponse("calendar", "get_events", entityID: id, data: [
                "start_date_time": .string(f.string(from: start)),
                "end_date_time": .string(f.string(from: start.addingTimeInterval(days * 86400))),
            ]) else { continue }
            for ev in r[id]?["events"]?.array ?? [] {
                guard let s = ev["start"]?.string, let e = ev["end"]?.string, let (sd, allDay) = Self.parse(s) else { continue }
                out.append(Event(calendar: id, summary: ev["summary"]?.string ?? "", start: sd, end: Self.parse(e)?.0 ?? sd,
                                 allDay: allDay, location: ev["location"]?.string))
            }
        }
        events = out.sorted { $0.start < $1.start }
        loaded = true
    }

    /// "2026-12-08T07:00:00+01:00" or an all-day "2026-12-08".
    static func parse(_ s: String) -> (Date, Bool)? {
        if let d = ISO8601DateFormatter().date(from: s) { return (d, false) }
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f.date(from: s).map { ($0, true) }
    }
}

/// logbook card: the given entities' changes in the last `hours_to_show`, newest first.
struct LogbookCard: View {
    let config: JSON
    @Environment(HAStore.self) private var store
    @State private var entries: [LogbookEntry] = []
    @State private var loaded = false

    var body: some View {
        let ids = entityList(config["entities"] ?? config["target"]?["entity_id"]).map(\.0)
        VStack(alignment: .leading, spacing: 0) {
            Text(config["title"]?.string ?? String(localized: "Logbook")).font(Typo.cardTitle).padding(.bottom, 6)
            if !loaded {
                ProgressView().frame(maxWidth: .infinity, minHeight: 60)
            } else if entries.isEmpty {
                Text("No events").font(Typo.caption).foregroundStyle(.secondary)
            } else {
                ForEach(entries.prefix(8)) { en in
                    let e = store.entity(en.entityID ?? "")
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: Icons.symbol(mdi: nil, entity: e)).foregroundStyle(.secondary).frame(width: 22)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(verbatim: "\(e.name) · \(en.message ?? Format.stateText(e, state: en.state))")
                                .font(Typo.rowName).lineLimit(2)
                            Text(caption(en)).font(Typo.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 5)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .task(id: store.epoch) { await load(ids) }
    }

    private func caption(_ en: LogbookEntry) -> String {
        let when = Format.relative(en.when)
        if let u = en.contextUserID, let name = store.personName(userID: u) { return "\(when) · \(name)" }
        if let n = en.contextName { return "\(when) · \(n)" }
        return when
    }

    private func load(_ ids: [String]) async {
        let hours = config["hours_to_show"]?.double ?? 24
        var all: [LogbookEntry] = []
        for id in ids {
            if let r = try? await store.logbook(entityID: id, hours: hours) { all += r }
        }
        entries = all.sorted { $0.when > $1.when }
        loaded = true
    }
}

/// area card: the area's name, temperature / humidity, active alerts and toggles for its lights / switches / fans.
struct AreaCard: View {
    let config: JSON
    @Environment(HAStore.self) private var store
    @State private var area: JSON?
    @State private var entityIDs: [String] = []

    private static let toggleDomains: Set<String> = ["light", "switch", "fan"]
    private static let alertClasses: Set<String> = ["moisture", "motion", "door", "window", "smoke", "gas", "occupancy"]

    var body: some View {
        let entities = entityIDs.map { store.entity($0) }.filter(\.exists)
        let toggles = entities.filter { Self.toggleDomains.contains($0.domain) }
        let alerts = entities.filter { $0.domain == "binary_sensor" && $0.state == "on" && Self.alertClasses.contains($0.deviceClass ?? "") }
        let temp = average(entities.filter { $0.domain == "sensor" && $0.deviceClass == "temperature" })
        let hum = average(entities.filter { $0.domain == "sensor" && $0.deviceClass == "humidity" })
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(area?["name"]?.string ?? config["area"]?.string ?? "").font(Typo.sectionTitle)
                    let parts = [temp.map { "\(Format.numberText($0, raw: "", precision: 1)) °C" },
                                 hum.map { "\(Format.numberText($0, raw: "", precision: 0)) %" }].compactMap { $0 }
                    if !parts.isEmpty { Text(parts.joined(separator: " · ")).font(Typo.tileValue).foregroundStyle(.secondary) }
                }
                Spacer()
                ForEach(alerts, id: \.id) { a in
                    Image(systemName: Icons.symbol(mdi: nil, entity: a)).foregroundStyle(HAColor.red)
                        .padding(6).glassBackground(Circle())
                }
            }
            if !toggles.isEmpty {
                HStack(spacing: 8) {
                    ForEach(toggles, id: \.id) { t in
                        let on = t.state == "on"
                        Button { store.toggle(t); Actions.haptic() } label: {
                            EntityIcon(symbol: Icons.symbol(mdi: nil, entity: t), color: on ? (Format.stateColor(t) ?? HAColor.amber) : .secondary,
                                       size: 40, filled: on)
                        }
                        .buttonStyle(.plain)
                        .actionPending(t.id, store: store)
                    }
                    Spacer()
                }
            }
        }
        .frame(maxWidth: .infinity, minHeight: 90, alignment: .topLeading)
        .background(alignment: .center) {
            if let pic = area?["picture"]?.string {
                RemoteImage(path: pic).opacity(0.35).allowsHitTesting(false)
            }
        }
        .card()
        .lovelaceActions(config["navigation_path"].map { ["tap_action": ["action": "navigate", "navigation_path": $0]] } ?? config,
                         entityID: nil, defaultTap: "none")
        .task(id: store.epoch) { await load() }
    }

    private func average(_ es: [EntityModel]) -> Double? {
        let v = es.compactMap(\.numericState)
        return v.isEmpty ? nil : v.reduce(0, +) / Double(v.count)
    }

    /// Area name from the area registry; members = entities in the area directly or through their device.
    private func load() async {
        guard let areaID = config["area"]?.string else { return }
        let areas = (try? await store.connection.command(["type": "config/area_registry/list"]))?.array ?? []
        area = areas.first { $0["area_id"]?.string == areaID }
        let reg = (try? await store.connection.command(["type": "config/entity_registry/list_for_display"]))?["entities"]?.array ?? []
        let devices = (try? await store.connection.command(["type": "config/device_registry/list"]))?.array ?? []
        let devicesHere = Set(devices.filter { $0["area_id"]?.string == areaID }.compactMap { $0["id"]?.string })
        entityIDs = reg.compactMap { r -> String? in
            guard let id = r["ei"]?.string, r["hb"]?.bool != true else { return nil }
            if let a = r["ai"]?.string { return a == areaID ? id : nil }
            return r["di"]?.string.map(devicesHere.contains) == true ? id : nil
        }.sorted()
    }
}
