import CoreLocation
import NetworkExtension

/// Current Wi-Fi name. iOS only reveals it with location permission + the Access WiFi Information entitlement
/// (paid developer team); otherwise nil.
@MainActor
enum WiFi {
    static func currentSSID() async -> String? {
        guard LocationAccess.shared.granted else { return nil }
        return await NEHotspotNetwork.fetchCurrent()?.ssid
    }
}

@MainActor
final class LocationAccess: NSObject, CLLocationManagerDelegate {
    static let shared = LocationAccess()
    private let manager = CLLocationManager()
    private var waiters: [CheckedContinuation<Void, Never>] = []

    override init() {
        super.init()
        manager.delegate = self
    }

    var granted: Bool { [.authorizedWhenInUse, .authorizedAlways].contains(manager.authorizationStatus) }
    /// Refused (or restricted): only iOS Settings can turn it on.
    var denied: Bool { [.denied, .restricted].contains(manager.authorizationStatus) }

    /// Asks once (when-in-use); returns whether access is granted.
    func request() async -> Bool {
        if manager.authorizationStatus == .notDetermined {
            await withCheckedContinuation { c in
                waiters.append(c)
                manager.requestWhenInUseAuthorization()
            }
        }
        return granted
    }

    nonisolated func locationManagerDidChangeAuthorization(_ m: CLLocationManager) {
        let status = m.authorizationStatus
        Task { @MainActor in
            guard status != .notDetermined else { return }
            waiters.forEach { $0.resume() }
            waiters.removeAll()
        }
    }
}
