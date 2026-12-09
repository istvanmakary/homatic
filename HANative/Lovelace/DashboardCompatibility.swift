import Foundation

/// How much of a Lovelace dashboard renders natively: leaf cards in views, sections, view headers and container
/// cards (stacks, grid, conditional, layout-card), counted against `CardSupport.nativeTypes`. The rest shows the
/// "not implemented" placeholder.
enum DashboardCompatibility {
    struct Report: Equatable {
        var total = 0
        /// Card type → how many of them have no native implementation.
        var unsupported: [String: Int] = [:]

        var supported: Int { total - unsupported.values.reduce(0, +) }
        /// Rounded down, so a single missing card never shows as 100%.
        var percent: Int { total == 0 ? 100 : supported * 100 / total }

        /// "button-card ×2, foo-card" – most frequent first, without the `custom:` prefix.
        var unsupportedText: String {
            unsupported.sorted { ($1.value, $0.key) < ($0.value, $1.key) }
                .map { t, n in
                    let name = t.hasPrefix("custom:") ? String(t.dropFirst(7)) : t
                    return n > 1 ? "\(name) ×\(n)" : name
                }
                .joined(separator: ", ")
        }
    }

    /// Cards whose children are rendered as cards of their own (counted instead of the container).
    private static let containers: Set<String> = ["vertical-stack", "horizontal-stack", "masonry", "grid", "conditional",
                                                  "custom:layout-card"]

    static func report(config: JSON) -> Report {
        var r = Report()
        for view in config["views"]?.array ?? [] {
            if let header = view["header"]?["card"] { add(header, to: &r) }
            for c in view["cards"]?.array ?? [] { add(c, to: &r) }
            for section in view["sections"]?.array ?? [] {
                for c in section["cards"]?.array ?? [] { add(c, to: &r) }
            }
        }
        return r
    }

    private static func add(_ card: JSON, to r: inout Report) {
        let type = card["type"]?.string ?? ""
        // Bubble pop-ups are sheets opened by `#hash` links, not cards on the page (as in `ViewRenderer`).
        if type == "custom:bubble-card", card["card_type"]?.string == "pop-up" { return }
        if containers.contains(type) {
            for c in card["cards"]?.array ?? [] { add(c, to: &r) }
            if let c = card["card"] { add(c, to: &r) }
            return
        }
        r.total += 1
        if !CardSupport.nativeTypes.contains(type) { r.unsupported[type, default: 0] += 1 }
    }

    /// Every Lovelace dashboard's report, keyed by `DashboardInfo.id`; configs load in parallel. Failed loads are left out.
    @MainActor
    static func load(_ store: HAStore) async -> [String: Report] {
        await withTaskGroup(of: (String, Report?).self) { group in
            for d in store.dashboards where d.kind == .lovelace {
                group.addTask { @MainActor in
                    (d.id, (try? await store.dashboardConfig(d.urlPath)).map { report(config: $0) })
                }
            }
            var out: [String: Report] = [:]
            for await (id, r) in group { if let r { out[id] = r } }
            return out
        }
    }
}
