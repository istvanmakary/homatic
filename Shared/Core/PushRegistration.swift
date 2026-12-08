import Foundation
import Security

/// The app's `mobile_app` registration in Home Assistant: the webhook it reports to (notification actions, push
/// token changes) and the push token HA has. In the shared Keychain group – the webhook id fires events without
/// any other credential, so it gets the same protection as the HA token.
struct PushRegistration: Codable, Equatable {
    var webhookID: String
    var pushToken: String
    /// `notify.<service>` HA made from the device name.
    var service: String

    /// The relay HA posts notifications to (`auth-page/worker.js`).
    static let pushURL = "https://auth.homatic.app/push"
    static let deviceName = "Homatic"

    static func load() -> PushRegistration? {
        var q = query
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
        return try? JSONDecoder().decode(PushRegistration.self, from: d)
    }

    func save() {
        guard let d = try? JSONEncoder().encode(self) else { return }
        SecItemDelete(Self.query as CFDictionary)
        var q = Self.query
        q[kSecValueData as String] = d
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(q as CFDictionary, nil)
    }

    static func clear() { SecItemDelete(query as CFDictionary) }

    private static var query: [String: Any] {
        var q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrService as String: "com.istvanmakary.homatic",
                                kSecAttrAccount as String: "push"]
        if let group = AppGroup.keychainGroup { q[kSecAttrAccessGroup as String] = group }
        return q
    }

    /// `sandbox:<hex>` / `prod:<hex>`: the relay picks the APNs host by it. Debug builds are signed for the
    /// development environment, TestFlight / App Store ones for production.
    static func token(_ deviceToken: Data) -> String {
        #if DEBUG
        let env = "sandbox"
        #else
        let env = "prod"
        #endif
        return env + ":" + deviceToken.map { String(format: "%02x", $0) }.joined()
    }
}
