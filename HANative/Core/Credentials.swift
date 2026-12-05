import Foundation
import Security

/// Server addresses + how we authenticate. The secret (long-lived token or OAuth refresh token) lives in the Keychain only;
/// OAuth access tokens are kept in memory (`HAAuth`).
/// `localURL`: on one of `homeSSIDs` when the Wi-Fi name is readable, otherwise when it answers like an HA server.
/// `remoteURL` (Nabu Casa) must be https.
struct Credentials: Equatable {
    var localURL: URL?
    var remoteURL: URL?
    var homeSSIDs: [String] = []
    var auth: Auth

    enum Auth: Codable, Equatable {
        /// Pasted long-lived access token (HA → Profile → Security).
        case longLived(String)
        /// HA login (OAuth): short-lived access tokens are fetched with this refresh token.
        case oauth(refresh: String)

        /// Stable view identity for the signed-in session (changes on re-login / new token).
        var id: String {
            switch self {
            case .longLived(let t): return "llat-" + t.suffix(6)
            case .oauth(let r): return "oauth-" + r.suffix(6)
            }
        }
    }

    /// OAuth client: the page lists `redirect` as an allowed redirect_uri (`auth-page/` – Cloudflare Worker).
    static let clientID = "https://auth.homatic.app/"
    static let redirect = "homatic://auth"

    static func websocketURL(_ base: URL) -> URL {
        var c = URLComponents(url: base, resolvingAgainstBaseURL: false)!
        c.scheme = (c.scheme == "https") ? "wss" : "ws"
        c.path = "/api/websocket"
        c.query = nil
        return c.url!
    }

    /// "homeassistant.local:8123" → "http://homeassistant.local:8123"; drops path / trailing slash. Nil if not a URL.
    static func normalize(_ raw: String, defaultScheme: String) -> URL? {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.isEmpty { return nil }
        if !s.contains("://") { s = "\(defaultScheme)://\(s)" }
        guard var c = URLComponents(string: s), let scheme = c.scheme?.lowercased(), ["http", "https"].contains(scheme),
              let host = c.host, !host.isEmpty else { return nil }
        c.scheme = scheme
        c.path = ""; c.query = nil; c.fragment = nil
        return c.url
    }

    private static let service = "com.istvanmakary.homatic"
    private static let legacyURLKey = "ha_base_url"
    private static let localKey = "ha_local_url"
    private static let ssidKey = "ha_home_ssids"
    private static let remoteKey = "ha_remote_url"
    private static let keychainVersionKey = "keychain_v2"

    /// Debug builds can be pointed at a server via launch environment (HA_URL / HA_TOKEN); never persisted.
    static func load() -> Credentials? {
        #if DEBUG
        let env = ProcessInfo.processInfo.environment
        if let u = env["HA_URL"], let url = URL(string: u), let t = env["HA_TOKEN"], !t.isEmpty {
            return Credentials(localURL: url, auth: .longLived(t))
        }
        #endif
        let d = UserDefaults.standard
        guard let auth = keychainRead() else { return nil }
        migrateKeychainIfNeeded()
        var c = Credentials(localURL: d.string(forKey: localKey).flatMap(URL.init(string:)),
                            remoteURL: d.string(forKey: remoteKey).flatMap(URL.init(string:)),
                            homeSSIDs: d.stringArray(forKey: ssidKey) ?? [],
                            auth: auth)
        // Single-URL setups from before local/remote: https → remote, anything else → local.
        if c.localURL == nil, c.remoteURL == nil, let u = d.string(forKey: legacyURLKey).flatMap(URL.init(string:)) {
            if u.scheme == "https" { c.remoteURL = u } else { c.localURL = u }
            c.save()
            d.removeObject(forKey: legacyURLKey)
        }
        return (c.localURL != nil || c.remoteURL != nil) ? c : nil
    }

    func save() {
        let d = UserDefaults.standard
        d.set(localURL?.absoluteString, forKey: Self.localKey)
        d.set(remoteURL?.absoluteString, forKey: Self.remoteKey)
        d.set(homeSSIDs, forKey: Self.ssidKey)
        Self.keychainWrite(auth)
    }

    static func clear() {
        let d = UserDefaults.standard
        for k in [legacyURLKey, localKey, remoteKey, ssidKey] { d.removeObject(forKey: k) }
        SecItemDelete(baseQuery as CFDictionary)
    }

    private static var baseQuery: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: "token"]
    }

    /// JSON-encoded `Auth`; items written by older builds are the bare long-lived token.
    private static func keychainRead() -> Auth? {
        var q = baseQuery
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
        if let a = try? JSONDecoder().decode(Auth.self, from: d) { return a }
        return String(data: d, encoding: .utf8).flatMap { $0.isEmpty ? nil : .longLived($0) }
    }

    /// Never leaves the device (not in backups / device transfer).
    private static let accessibility = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly

    private static func keychainWrite(_ auth: Auth) {
        guard let data = try? JSONEncoder().encode(auth) else { return }
        SecItemDelete(baseQuery as CFDictionary)
        var q = baseQuery
        q[kSecValueData as String] = data
        q[kSecAttrAccessible as String] = accessibility
        SecItemAdd(q as CFDictionary, nil)
    }

    /// Tokens saved by older builds were AfterFirstUnlock (backed up / migratable) – tighten once.
    private static func migrateKeychainIfNeeded() {
        guard !UserDefaults.standard.bool(forKey: keychainVersionKey) else { return }
        let status = SecItemUpdate(baseQuery as CFDictionary, [kSecAttrAccessible as String: accessibility] as CFDictionary)
        if status == errSecSuccess { UserDefaults.standard.set(true, forKey: keychainVersionKey) }
    }
}
