#if DEBUG
import Foundation
import Observation
import UIKit

/// Offline stand-in for the HA WebSocket API: the catalog, fixture runs and screenshot tests use it instead of a server.
/// `HAConnection` routes `command` / `subscribe` / `unsubscribe` here when `mock` is set; everything above it
/// (store, cards, screens) runs unchanged. Data is deterministic for a given `Date.current` (pin it with `HA_NOW`).
@Observable
@MainActor
final class MockBackend {
    /// entity_id → compressed state as `subscribe_entities` sends it: {s, a, lc, lu} (lc / lu: epoch seconds).
    private(set) var states: [String: JSON]
    /// url_path → Lovelace config ("lovelace" = the default dashboard).
    var dashboards: [String: JSON]
    var dashboardList: [JSON]
    /// `frontend/get_user_data` sidebar value (panel order / hidden panels).
    var sidebar: JSON?
    /// `config/entity_registry/list_for_display` rows ({ei, dp, …}).
    var registry: [JSON]
    /// Template source (or "entity_id|source" for card templates using `entity`) → rendered result. Unlisted templates get a tiny built-in evaluator, else their raw text.
    var templates: [String: JSON]
    /// Recorded history (fixtures), already shifted to `Date.current`: entity_id → [{s, lu, a?}].
    var history: [String: [JSON]]
    /// Service calls received, oldest first.
    private(set) var calls: [String] = []
    /// How `call_service` answers: at once, late, never (timeout) or with a HA error.
    enum ServiceBehavior { case instant, delay(ms: Int), timeout, serverError(String) }
    @ObservationIgnored var serviceBehavior: ServiceBehavior = .instant
    /// Music Assistant's own API (catalog music screens); nil → MA isn't reachable, the app falls back to HA services.
    @ObservationIgnored var musicAssistant: MusicAssistantMock?

    @ObservationIgnored private var entityHandlers: [Int: (JSON) -> Void] = [:]
    @ObservationIgnored private var templateSubs: [Int: (template: String, entity: String?, handler: (JSON) -> Void)] = [:]
    @ObservationIgnored private var nextID = 1

    init(states: [String: JSON] = [:], dashboards: [String: JSON] = [:], dashboardList: [JSON]? = nil,
         sidebar: JSON? = nil, registry: [JSON] = [], templates: [String: JSON] = [:], history: [String: [JSON]] = [:]) {
        self.states = Self.normalize(states)
        self.dashboards = dashboards
        self.dashboardList = dashboardList ?? dashboards.keys.sorted().filter { $0 != "lovelace" }.map {
            ["url_path": .string($0), "title": .string(Format.humanize($0)), "mode": "storage", "show_in_sidebar": true]
        }
        self.sidebar = sidebar
        self.registry = registry
        self.templates = templates
        self.history = history
    }

    /// Missing lc / lu → an hour ago, so "last changed" texts are stable.
    private static func normalize(_ states: [String: JSON]) -> [String: JSON] {
        let hourAgo = JSON.number((Date.current.timeIntervalSince1970 - 3600).rounded())
        return states.mapValues { s in
            var o = s.object ?? [:]
            if o["s"] == nil { o["s"] = "unknown" }
            if o["a"] == nil { o["a"] = [:] }
            if o["lc"] == nil { o["lc"] = hourAgo }
            if o["lu"] == nil { o["lu"] = o["lc"] }
            return .object(o)
        }
    }

    // MARK: - Fixtures

    /// Real-data snapshots (`scripts/fixture.mjs`) live next to the project, not in the bundle: they hold home state
    /// and must never ship. Read straight from the source tree – works in the simulator and in Xcode previews.
    static var fixturesDirectory: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("fixtures")
    }

    static func fixtureNames() -> [String] {
        let files = (try? FileManager.default.contentsOfDirectory(atPath: fixturesDirectory.path)) ?? []
        return files.filter { $0.hasSuffix(".json") }.map { String($0.dropLast(5)) }.sorted()
    }

    static func loadFixture(_ name: String) throws -> JSON {
        try JSON.from(data: Data(contentsOf: fixturesDirectory.appendingPathComponent("\(name).json")))
    }

    /// Timestamps move by (now − captured_at), so the snapshot looks as fresh as when it was taken.
    convenience init(fixture: JSON) {
        let shift = Date.current.timeIntervalSince1970 - (fixture["captured_at"]?.double ?? Date.current.timeIntervalSince1970)
        func moved(_ j: JSON?) -> JSON? { j?.double.map { .number(($0 + shift).rounded()) } }
        var states: [String: JSON] = [:]
        for (id, s) in fixture["states"]?.object ?? [:] {
            var o = s.object ?? [:]
            o["lc"] = moved(o["lc"]); o["lu"] = moved(o["lu"])
            // Server-relative pictures (camera proxy, person photos) can't load offline.
            if var a = o["a"]?.object, a["entity_picture"]?.string?.hasPrefix("/") == true {
                a["entity_picture"] = .string(Self.placeholderImage)
                o["a"] = .object(a)
            }
            states[id] = .object(o)
        }
        var history: [String: [JSON]] = [:]
        for (id, pts) in fixture["history"]?.object ?? [:] {
            history[id] = (pts.array ?? []).map { p in
                var o = p.object ?? [:]
                o["lu"] = moved(o["lu"])
                return .object(o)
            }
        }
        self.init(states: states, dashboards: fixture["dashboards"]?.object ?? [:],
                  dashboardList: fixture["dashboard_list"]?.array, sidebar: fixture["sidebar"],
                  registry: fixture["registry"]?.array ?? [], templates: fixture["templates"]?.object ?? [:],
                  history: history)
    }

    /// A gradient picture written once to tmp – stands in for camera stills and entity pictures.
    static let placeholderImage: String = {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("mock-picture.png")
        if !FileManager.default.fileExists(atPath: url.path) {
            let size = CGSize(width: 640, height: 360)
            let img = UIGraphicsImageRenderer(size: size).image { ctx in
                let colors = [UIColor(red: 0.20, green: 0.32, blue: 0.55, alpha: 1).cgColor,
                              UIColor(red: 0.55, green: 0.40, blue: 0.75, alpha: 1).cgColor]
                let g = CGGradient(colorsSpace: nil, colors: colors as CFArray, locations: [0, 1])!
                ctx.cgContext.drawLinearGradient(g, start: .zero, end: CGPoint(x: size.width, y: size.height), options: [])
                UIColor(white: 1, alpha: 0.25).setFill()
                ctx.cgContext.fillEllipse(in: CGRect(x: 250, y: 110, width: 140, height: 140))
            }
            try? img.pngData()?.write(to: url)
        }
        return url.absoluteString
    }()

    // MARK: - API surface used by HAConnection

    func command(_ msg: JSON) async throws -> JSON {
        switch msg["type"]?.string ?? "" {
        case "lovelace/config":
            let key = msg["url_path"]?.string ?? "lovelace"
            guard let c = dashboards[key] else { throw HAError.server("Config not found.") }
            return c
        case "lovelace/dashboards/list": return .array(dashboardList)
        case "frontend/get_user_data": return ["value": sidebar ?? .null]
        case "config/entity_registry/list_for_display": return ["entities": .array(registry)]
        case "config_entries/get": return []
        case "history/history_during_period": return historyResponse(msg)
        case "recorder/statistics_during_period": return statisticsResponse(msg)
        case "logbook/get_events": return logbookResponse(msg)
        case "energy/get_prefs":
            return ["energy_sources": [["type": "grid", "stat_energy_from": .string(Self.gridImport),
                                        "stat_energy_to": .string(Self.gridExport)]]]
        case "call_service":
            switch serviceBehavior {
            case .instant: return callService(msg)
            case .delay(let ms):
                try await Task.sleep(nanoseconds: UInt64(ms) * 1_000_000)
                return callService(msg)
            case .timeout:
                // Logged but never applied: like a request that went out and got no answer.
                calls.append(Self.callLine(msg) + " (timeout)")
                try await Task.sleep(nanoseconds: 6_000_000_000)
                throw HAError.timeout
            case .serverError(let m):
                calls.append(Self.callLine(msg) + " (error)")
                throw HAError.server(m)
            }
        case "supervisor/api", "supervisor/ingress/info", "supervisor/ingress/session": throw HAError.server("Nincs supervisor (mock)")
        case "config/entity_registry/get_entries":
            return .object((musicAssistant?.entityPlayerIDs ?? [:]).mapValues { ["unique_id": .string($0)] })
        default: return .null
        }
    }

    func subscribe(_ msg: JSON, handler: @escaping (JSON) -> Void) -> Int {
        let id = nextID; nextID += 1
        switch msg["type"]?.string {
        case "subscribe_entities":
            entityHandlers[id] = handler
            handler(["a": .object(states)])
        case "render_template":
            let t = msg["template"]?.string ?? ""
            let entity = msg["variables"]?["entity"]?.string
            templateSubs[id] = (t, entity, handler)
            handler(["result": render(t, entity: entity)])
        default: break
        }
        return id
    }

    func unsubscribe(_ id: Int) {
        entityHandlers[id] = nil
        templateSubs[id] = nil
    }

    /// Swaps the whole state set (catalog variant picker): full adds for the new ones, removals for the rest.
    func replaceStates(_ new: [String: JSON]) {
        let n = Self.normalize(new)
        let removed = Set(states.keys).subtracting(n.keys)
        states = n
        var ev: [String: JSON] = ["a": .object(n)]
        if !removed.isEmpty { ev["r"] = .array(removed.sorted().map { .string($0) }) }
        entityHandlers.values.forEach { $0(.object(ev)) }
        rerenderTemplates()
    }

    // MARK: - Services

    private func callService(_ msg: JSON) -> JSON {
        var (domain, service, ids, data) = Self.parseCall(msg)
        calls.append(Self.callLine(msg))
        // Grouping touches every member, not just the target.
        var groups: [String: JSON] = [:]
        if domain == "media_player", service == "join" || service == "unjoin" {
            groups = groupChange(service, ids, data)
            ids = groups.keys.sorted()
        }

        var diffs: [String: JSON] = [:]
        for id in ids {
            guard let cur = states[id] else { continue }
            let oldState = cur["s"]?.string ?? "unknown"
            let oldAttrs = cur["a"]?.object ?? [:]
            var (s, a) = Self.apply(service: service, domain: domain, id: id, state: oldState, attrs: oldAttrs, data: data)
            if let g = groups[id] { s = oldState; a = oldAttrs; a["group_members"] = g }
            guard s != oldState || a != oldAttrs else { continue }
            let now = JSON.number(Date.current.timeIntervalSince1970.rounded())
            var plus: [String: JSON] = ["lu": now]
            if s != oldState { plus["s"] = .string(s); plus["lc"] = now }
            let changed = a.filter { oldAttrs[$0.key] != $0.value }
            if !changed.isEmpty { plus["a"] = .object(changed) }
            var diff: [String: JSON] = ["+": .object(plus)]
            let gone = oldAttrs.keys.filter { a[$0] == nil }.sorted()
            if !gone.isEmpty { diff["-"] = ["a": .array(gone.map { .string($0) })] }
            diffs[id] = .object(diff)
            var o = cur.object ?? [:]
            o["s"] = .string(s); o["a"] = .object(a); o["lu"] = now
            if s != oldState { o["lc"] = now }
            states[id] = .object(o)
        }
        if !diffs.isEmpty {
            entityHandlers.values.forEach { $0(["c": .object(diffs)]) }
            rerenderTemplates()
        }
        return ["context": ["id": "mock"], "response": .null]
    }

    /// `media_player.join` / `unjoin` → the new `group_members` (leader first) of every player involved.
    private func groupChange(_ service: String, _ ids: [String], _ data: [String: JSON]) -> [String: JSON] {
        func members(_ id: String) -> [String] { states[id]?["a"]?["group_members"]?.array?.compactMap(\.string) ?? [] }
        var out: [String: [String]] = [:]
        func leave(_ x: String) {
            let g = out[x] ?? members(x)
            guard g.count > 1, g.contains(x) else { return }
            let rest = g.filter { $0 != x }
            for m in rest { out[m] = rest.count > 1 ? rest : [] }
            out[x] = []
        }
        if service == "unjoin" {
            ids.forEach(leave)
        } else if let leader = ids.first {
            let add = (data["group_members"]?.array ?? []).compactMap(\.string).filter { $0 != leader }
            add.forEach(leave)
            var g = out[leader] ?? members(leader)
            if g.count < 2 { g = [leader] }
            g += add.filter { !g.contains($0) }
            for m in g { out[m] = g }
        }
        return out.mapValues { .array($0.map { .string($0) }) }
    }

    // MARK: - Music Assistant API

    /// What `MAClient` answers with in the catalog instead of the ingress socket.
    struct MusicAssistantMock {
        var providers: [JSON] = []
        var players: [JSON] = []
        /// HA entity → MA player id (registry `unique_id`).
        var entityPlayerIDs: [String: String] = [:]
        /// `music/<plural>/library_items` by plural ("albums").
        var library: [String: [JSON]] = [:]
        var recommendations: [JSON] = []
        /// `music/browse` by path.
        var browse: [String: [JSON]] = [:]
        var search: JSON = [:]
    }

    func maCommand(_ command: String, _ args: [String: JSON]) throws -> JSON {
        guard let ma = musicAssistant else { throw HAError.server("Nincs Music Assistant (mock)") }
        switch command {
        case "providers": return .array(ma.providers)
        case "players/all": return .array(ma.players)
        case "music/recommendations": return .array(ma.recommendations)
        case "music/browse": return .array(ma.browse[args["path"]?.string ?? ""] ?? [])
        case "music/recommendations/items":
            let list = ma.browse["recommendations://\(args["item_id"]?.string ?? "")"] ?? []
            return .array(Self.inProviders(list, args["providers"]))
        case "music/search": return ma.search
        default:
            guard command.hasPrefix("music/"), command.hasSuffix("/library_items") else { return .array([]) }
            var list = ma.library[String(command.split(separator: "/")[1])] ?? []
            if args["favorite"]?.bool == true { list = list.filter { $0["favorite"]?.bool == true } }
            list = Self.inProviders(list, args["provider"])
            let limit = args["limit"]?.int ?? 50, offset = args["offset"]?.int ?? 0
            return .array(Array(list.dropFirst(offset).prefix(limit)))
        }
    }

    /// MA's source filter: a provider instance id or a list of them; nil keeps everything.
    private static func inProviders(_ list: [JSON], _ filter: JSON?) -> [JSON] {
        guard let filter else { return list }
        let ids = Set(filter.array?.compactMap(\.string) ?? filter.string.map { [$0] } ?? [])
        return list.filter { ($0["provider_mappings"]?.array ?? []).contains { ids.contains($0["provider_instance"]?.string ?? "") } }
    }

    private static func parseCall(_ msg: JSON) -> (domain: String, service: String, ids: [String], data: [String: JSON]) {
        var data = msg["service_data"]?.object ?? [:]
        let target = msg["target"]?["entity_id"] ?? data.removeValue(forKey: "entity_id")
        let ids = target?.array?.compactMap(\.string) ?? target?.string.map { [$0] } ?? []
        return (msg["domain"]?.string ?? "", msg["service"]?.string ?? "", ids, data)
    }

    /// "light.toggle light.nappali brightness=80" – one row of the catalog's call log.
    private static func callLine(_ msg: JSON) -> String {
        let (domain, service, ids, data) = parseCall(msg)
        let args = data.isEmpty ? "" : " " + data.keys.sorted().map { "\($0)=\(data[$0]!.displayString)" }.joined(separator: " ")
        return "\(domain).\(service) \(ids.joined(separator: ","))\(args)"
    }

        private static let onStates: Set<String> = ["on", "open", "opening", "unlocked", "playing", "home", "heat", "cool", "auto"]

    /// Roughly what HA would do to the state – enough for controls to visibly react.
    static func apply(service: String, domain: String, id: String, state: String, attrs: [String: JSON],
                      data: [String: JSON]) -> (String, [String: JSON]) {
        let dom = String(id.split(separator: ".").first ?? "")
        var s = state, a = attrs
        func turnOn() {
            switch dom {
            case "cover": s = "open"; a["current_position"] = 100
            case "lock": s = "unlocked"
            case "media_player": s = "playing"
            case "climate": s = "heat"
            default: s = "on"
            }
            if dom == "light" {
                if let p = data["brightness_pct"]?.double { a["brightness"] = .number((p * 2.55).rounded()) }
                else if let b = data["brightness"] { a["brightness"] = b }
                else if a["brightness"] == nil || a["brightness"]?.isNull == true { a["brightness"] = 255 }
            }
        }
        func turnOff() {
            switch dom {
            case "cover": s = "closed"; a["current_position"] = 0
            case "lock": s = "locked"
            case "media_player": s = "paused"
            default: s = "off"
            }
            if dom == "light" { a["brightness"] = nil }
        }
        switch service {
        case "turn_on", "open_cover", "unlock", "open", "media_play": turnOn()
        case "turn_off", "close_cover", "lock", "media_pause": turnOff()
        case "toggle", "media_play_pause": onStates.contains(state) ? turnOff() : turnOn()
        case "set_cover_position":
            let p = data["position"]?.double ?? 0
            a["current_position"] = .number(p); s = p > 0 ? "open" : "closed"
        case "volume_set": a["volume_level"] = data["volume_level"] ?? 0
        case "volume_mute": a["is_volume_muted"] = data["is_volume_muted"] ?? false
        case "set_temperature": if let t = data["temperature"] { a["temperature"] = t }
        case "set_hvac_mode": if let m = data["hvac_mode"]?.string { s = m }
        case "set_preset_mode": if let m = data["preset_mode"] { a["preset_mode"] = m }
        case "select_option": if let o = data["option"]?.string { s = o }
        case "set_value": if let v = data["value"]?.string { s = v }
        case "press": s = ISO8601DateFormatter().string(from: Date.current)
        default: break
        }
        return (s, a)
    }

    // MARK: - Templates

    private func rerenderTemplates() {
        for (t, e, h) in templateSubs.values { h(["result": render(t, entity: e)]) }
    }

    /// Listed result, else `{{ states('x') }}` / `{{ state_attr('x', 'a') }}` / `{{ is_state('x', 'v') }}` substituted,
    /// else the raw template text (visibly "not rendered", never blank).
    func render(_ template: String, entity: String? = nil) -> JSON {
        if let entity, let r = templates["\(entity)|\(template)"] { return r }
        if let r = templates[template] { return r }
        guard !template.contains("{%") else { return .string(template) }
        let expr = try! Regex<(Substring, Substring)>(#"\{\{\s*(.*?)\s*\}\}"#)
        var out = template, failed = false
        for m in template.matches(of: expr).reversed() {
            guard let v = evaluate(String(m.output.1)) else { failed = true; break }
            out.replaceSubrange(m.range, with: v)
        }
        return .string(failed ? template : out)
    }

    private func evaluate(_ e: String) -> String? {
        let call = try! Regex<(Substring, Substring, Substring)>(#"^(states|state_attr|is_state)\((.*)\)$"#)
        guard let m = e.wholeMatch(of: call) else { return nil }
        let args = m.output.2.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "'\"")) }
        guard let id = args.first else { return nil }
        let st = states[id]
        switch m.output.1 {
        case "states": return st?["s"]?.string ?? "unknown"
        case "state_attr": return args.count > 1 ? (st?["a"]?[args[1]]?.displayString ?? "None") : nil
        default: return args.count > 1 ? ((st?["s"]?.string == args[1]) ? "True" : "False") : nil
        }
    }

    // MARK: - History / statistics / logbook (recorded or generated)

    static let gridImport = "sensor.mock_grid_import"
    static let gridExport = "sensor.mock_grid_export"

    private static func date(_ j: JSON?) -> Date? {
        guard let s = j?.string else { return nil }
        let f = ISO8601DateFormatter()
        if let d = f.date(from: s) { return d }
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.date(from: s)
    }

    /// Stable per-entity number in 0…1 (phase, amplitude, rhythm).
    private static func seed(_ id: String) -> Double {
        var h: UInt64 = 1469598103934665603
        for b in id.utf8 { h = (h ^ UInt64(b)) &* 1099511628211 }
        return Double(h % 10_000) / 10_000
    }

    /// Smooth daily wave around the current value.
    private static func wave(_ id: String, base: Double, at t: TimeInterval) -> Double {
        let k = seed(id)
        let amp = max(abs(base) * 0.12, 0.8)
        let v = base + amp * sin(2 * .pi * (t / 86400 + k)) + amp * 0.35 * sin(2 * .pi * (t / 9000 + k * 3))
        return (v * 10).rounded() / 10
    }

    private static func opposite(_ s: String) -> String? {
        let pairs = [("on", "off"), ("open", "closed"), ("locked", "unlocked"), ("playing", "paused"), ("home", "not_home"),
                     ("heat", "off"), ("detected", "clear")]
        for (a, b) in pairs { if s == a { return b }; if s == b { return a } }
        return nil
    }

    private func historyResponse(_ msg: JSON) -> JSON {
        let end = Self.date(msg["end_time"]) ?? Date.current
        let start = Self.date(msg["start_time"]) ?? end.addingTimeInterval(-86400)
        let withAttrs = msg["no_attributes"]?.bool == false
        var out: [String: JSON] = [:]
        for id in (msg["entity_ids"]?.array ?? []).compactMap(\.string) {
            if let rec = history[id], !rec.isEmpty, !withAttrs || rec.first?["a"] != nil {
                let s = start.timeIntervalSince1970, e = end.timeIntervalSince1970
                let before = rec.last { ($0["lu"]?.double ?? 0) <= s }
                var pts = rec.filter { let t = $0["lu"]?.double ?? 0; return t > s && t <= e }
                if var b = before?.object { b["lu"] = .number(s); pts.insert(.object(b), at: 0) }
                out[id] = .array(pts)
            } else if let pts = generatedHistory(id, start: start, end: end, attributes: withAttrs) {
                out[id] = .array(pts)
            }
        }
        return .object(out)
    }

    /// Grid-aligned (absolute time) so the same window always yields the same points.
    private func generatedHistory(_ id: String, start: Date, end: Date, attributes: Bool) -> [JSON]? {
        guard let cur = states[id] else { return nil }
        let state = cur["s"]?.string ?? "unknown"
        let s = start.timeIntervalSince1970, e = end.timeIntervalSince1970
        let span = e - s
        if id.hasPrefix("climate.") || id.hasPrefix("water_heater.") {
            let step = max(600, (span / 144 / 600).rounded(.down) * 600)
            let baseT = cur["a"]?["current_temperature"]?.double ?? 21
            var t = (s / step).rounded(.down) * step, pts: [JSON] = []
            while t <= e {
                let measured = Self.wave(id, base: baseT, at: t)
                let hour = Calendar.current.component(.hour, from: Date(timeIntervalSince1970: t))
                let target: Double = (6..<22).contains(hour) ? 21.5 : 19
                let action = measured < target - 0.2 ? "heating" : "idle"
                var p: [String: JSON] = ["s": "heat", "lu": .number(max(t, s))]
                if attributes {
                    p["a"] = ["current_temperature": .number(measured), "temperature": .number(target), "hvac_action": .string(action)]
                }
                pts.append(.object(p))
                t += step
            }
            return pts
        }
        if let base = Double(state) {
            let step = max(300, (span / 200 / 300).rounded(.down) * 300)
            var t = (s / step).rounded(.down) * step, pts: [JSON] = []
            while t <= e {
                pts.append(["s": .string(String(Self.wave(id, base: base, at: t))), "lu": .number(max(t, s))])
                t += step
            }
            return pts
        }
        // Discrete: flips between the state and its opposite on an entity-specific rhythm.
        let other = Self.opposite(state) ?? state
        let period = 3600 * (2 + 5 * Self.seed(id))
        var t = (s / period).rounded(.down) * period, pts: [JSON] = []
        while t <= e {
            let k = Int((t / period).rounded())
            let v = (k % 3 == 0) ? other : state
            if pts.last?["s"]?.string != v { pts.append(["s": .string(v), "lu": .number(max(t, s))]) }
            t += period
        }
        if pts.last?["s"]?.string != state { pts.append(["s": .string(state), "lu": .number(e - 1800)]) }
        return pts
    }

    private func statisticsResponse(_ msg: JSON) -> JSON {
        let end = Self.date(msg["end_time"]) ?? Date.current
        guard let start = Self.date(msg["start_time"]) else { return [:] }
        let period = msg["period"]?.string ?? "hour"
        let cal = Calendar.current
        let unit: Calendar.Component
        switch period {
        case "5minute", "hour": unit = .hour
        case "day": unit = .day
        case "week": unit = .weekOfYear
        default: unit = .month
        }
        var out: [String: JSON] = [:]
        for id in (msg["statistic_ids"]?.array ?? []).compactMap(\.string) {
            let st = states[id]
            let a = st?["a"]
            let counter = ["total", "total_increasing"].contains(a?["state_class"]?.string ?? "")
                || ["kWh", "Wh", "m³", "L"].contains(a?["unit_of_measurement"]?.string ?? "")
                || id == Self.gridImport || id == Self.gridExport
            let base = st?["s"]?.double ?? 20
            var t = cal.dateInterval(of: unit, for: start)?.start ?? start
            var rows: [JSON] = [], sum = 0.0
            while t < end {
                let next = period == "5minute" ? t.addingTimeInterval(300) : cal.date(byAdding: unit, value: 1, to: t)!
                let ts = t.timeIntervalSince1970
                var row: [String: JSON] = ["start": .number(ts * 1000), "end": .number(next.timeIntervalSince1970 * 1000)]
                if counter {
                    let hours = next.timeIntervalSince(t) / 3600
                    let rate = id == Self.gridExport ? 0.25 : 0.4 + 0.3 * Self.seed(id)
                    let change = ((rate * hours * (1 + 0.5 * sin(ts / 30000 + Self.seed(id) * 6))) * 100).rounded() / 100
                    sum += change
                    row["change"] = .number(change); row["sum"] = .number(sum); row["state"] = .number(sum)
                } else {
                    let mean = Self.wave(id, base: base, at: ts)
                    let spread = max(abs(base) * 0.05, 0.3)
                    row["mean"] = .number(mean)
                    row["min"] = .number(((mean - spread) * 10).rounded() / 10)
                    row["max"] = .number(((mean + spread) * 10).rounded() / 10)
                }
                rows.append(.object(row))
                t = next
            }
            out[id] = .array(rows)
        }
        return .object(out)
    }

    /// The generated history's changes, newest last; some caused by a person, some by an automation.
    private func logbookResponse(_ msg: JSON) -> JSON {
        let end = Self.date(msg["end_time"]) ?? Date.current
        let start = Self.date(msg["start_time"]) ?? end.addingTimeInterval(-48 * 3600)
        let person = states.keys.sorted().first { $0.hasPrefix("person.") }.flatMap { states[$0]?["a"]?["user_id"]?.string }
        var out: [JSON] = []
        for id in (msg["entity_ids"]?.array ?? []).compactMap(\.string) {
            let pts = generatedHistory(id, start: start, end: end, attributes: false) ?? []
            for (i, p) in pts.enumerated() where i > 0 {
                var row: [String: JSON] = ["when": p["lu"] ?? .null, "state": p["s"] ?? .null, "entity_id": .string(id)]
                if i % 2 == 0 {
                    row["context_event_type"] = "automation_triggered"
                    row["context_domain"] = "automation"
                    row["context_entity_id"] = "automation.esti_vilagitas"
                    row["context_entity_id_name"] = "Esti világítás"
                } else if let person {
                    row["context_user_id"] = .string(person)
                }
                out.append(.object(row))
            }
        }
        return .array(out)
    }
}
#endif
