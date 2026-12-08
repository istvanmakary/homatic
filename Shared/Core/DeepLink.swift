import Foundation

/// `homatic://entity/<entity_id>`: a widget / Live Activity tap opens the entity's more-info sheet in the app.
enum DeepLink {
    static func entity(_ entityID: String) -> URL? { URL(string: "homatic://entity/\(entityID)") }

    static func entityID(_ url: URL) -> String? {
        guard url.scheme == "homatic", url.host() == "entity" else { return nil }
        let id = url.lastPathComponent
        let valid = id.split(separator: ".").count == 2 && id.allSatisfy { $0.isLetter || $0.isNumber || $0 == "_" || $0 == "." }
        return valid ? id : nil
    }
}
