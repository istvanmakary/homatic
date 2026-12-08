import Foundation
@testable import HANative

/// A live-looking entity for the formatting / logic tests.
func entity(_ id: String, _ state: String = "on", _ attributes: [String: JSON] = [:], precision: Int? = nil) -> EntityModel {
    let e = EntityModel(id: id)
    e.exists = true
    e.state = state
    e.attributes = attributes
    e.displayPrecision = precision
    return e
}

/// The scheme's pinned clock (`HA_NOW`).
let pinnedNow = ISO8601DateFormatter().date(from: "2026-12-01T09:41:00Z")!

func date(_ iso: String) -> Date { ISO8601DateFormatter().date(from: iso)! }
