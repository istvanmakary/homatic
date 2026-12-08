import Foundation

/// What the app and its widget extension share: settings (`defaults`), files (`container`) and the Keychain group.
enum AppGroup {
    static let id = "group.com.istvanmakary.homatic"

    /// Server addresses etc. Falls back to the process's own defaults if the group is missing (unsigned build).
    static let defaults = UserDefaults(suiteName: id) ?? .standard

    /// Shared files (Siri catalog, widget states). Falls back to Application Support if the group is missing.
    static var container: URL {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id)?
            .appendingPathComponent("Library/Application Support", isDirectory: true) ?? URL.applicationSupportDirectory
    }

    /// `<team>.com.istvanmakary.homatic.shared` (`keychain-access-groups`); the team prefix comes from Info.plist
    /// (`AppIdentifierPrefix`, filled in at build time).
    static var keychainGroup: String? {
        guard let prefix = Bundle.main.object(forInfoDictionaryKey: "AppIdentifierPrefix") as? String,
              !prefix.isEmpty, !prefix.hasPrefix("$(") else { return nil }
        return prefix + "com.istvanmakary.homatic.shared"
    }

    /// Readable while locked (after the first unlock), like the token in the Keychain – widgets refresh then.
    static func write(_ data: Data, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}
