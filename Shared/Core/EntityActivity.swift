import ActivityKit
import Foundation

/// "Follow in a Live Activity": one entity on the lock screen / Dynamic Island. Started from the app (more-info),
/// updated by the app while its socket is up (no push yet).
struct EntityActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var stateText: String
        /// Name of the current program / track etc., if the entity has one.
        var detail: String?
        /// 0…1: position, percentage, battery, brightness.
        var progress: Double?
        /// The end of the current run (timer, washing machine's remaining time).
        var endDate: Date?
        var active: Bool
        var symbol: String
    }

    let entityID: String
    let name: String
}

extension EntityActivityAttributes.ContentState {
    @MainActor
    init(_ e: EntityModel, now: Date = Date()) {
        stateText = Format.tileSecondary(e)
        active = Format.isActive(e)
        symbol = Icons.symbol(mdi: e.icon, entity: e)
        detail = ["media_title", "program", "job_state", "status"].lazy
            .compactMap { e.attributes[$0]?.string }.first { !$0.isEmpty && $0 != e.state }
        progress = Self.progress(e)
        endDate = Self.endDate(e, now: now)
    }

    private static func progress(_ e: EntityModel) -> Double? {
        let a = e.attributes
        for k in ["progress", "percentage", "current_position", "battery_level"] {
            if let v = a[k]?.double { return min(max(v / 100, 0), 1) }
        }
        if e.domain == "light", e.state == "on", let b = a["brightness"]?.double { return min(max(b / 255, 0), 1) }
        if e.unit == "%", let v = e.numericState { return min(max(v / 100, 0), 1) }
        return nil
    }

    private static func endDate(_ e: EntityModel, now: Date) -> Date? {
        let a = e.attributes
        let iso = ISO8601DateFormatter()
        if let s = a["finishes_at"]?.string, let d = iso.date(from: s) { return d }
        if e.deviceClass == "timestamp", let d = iso.date(from: e.state), d > now { return d }
        guard let r = a["remaining_time"] ?? a["remaining"] else { return nil }
        if let minutes = r.double { return minutes > 0 ? now.addingTimeInterval(minutes * 60) : nil }
        // "1:23:45" / "23:45"
        let parts = (r.string ?? "").split(separator: ":").compactMap { Double($0) }
        guard (2...3).contains(parts.count) else { return nil }
        let seconds = parts.reduce(0) { $0 * 60 + $1 } * (parts.count == 2 ? 60 : 1)
        return seconds > 0 ? now.addingTimeInterval(seconds) : nil
    }
}
