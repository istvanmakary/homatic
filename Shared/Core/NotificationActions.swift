import Foundation
import UserNotifications

/// HA's notification `data` (the Companion app's format), which the relay forwards under `homatic`.
/// Read by the Notification Service Extension (image, buttons) and by the app (taps, button presses).
struct PushContent {
    let data: [String: JSON]

    init?(_ userInfo: [AnyHashable: Any]) {
        guard let raw = userInfo["homatic"], JSONSerialization.isValidJSONObject(raw),
              let d = try? JSONSerialization.data(withJSONObject: raw),
              let o = (try? JSON.from(data: d))?.object else { return nil }
        data = o
    }

    struct Action: Equatable {
        let id: String
        let title: String
        let destructive: Bool
        let authenticationRequired: Bool
        let textInput: Bool
        let uri: String?
    }

    var actions: [Action] {
        (data["actions"]?.array ?? []).prefix(10).compactMap { a in
            guard let id = a["action"]?.string, let title = a["title"]?.string else { return nil }
            return Action(id: id, title: title, destructive: a["destructive"]?.bool ?? false,
                          authenticationRequired: a["authenticationRequired"]?.bool ?? false,
                          textInput: a["behavior"]?.string == "textInput", uri: a["uri"]?.string)
        }
    }

    /// iOS only shows buttons of a registered category: one per distinct button set, named after it.
    var category: UNNotificationCategory? {
        let actions = actions
        guard !actions.isEmpty else { return nil }
        let key = actions.map { "\($0.id)|\($0.title)|\($0.destructive)|\($0.authenticationRequired)|\($0.textInput)" }
            .joined(separator: "\n")
        let hash = key.utf8.reduce(UInt64(5381)) { ($0 &* 33) ^ UInt64($1) }
        let buttons: [UNNotificationAction] = actions.map { a in
            var options: UNNotificationActionOptions = []
            if a.destructive { options.insert(.destructive) }
            if a.authenticationRequired { options.insert(.authenticationRequired) }
            if a.uri != nil { options.insert(.foreground) }
            return a.textInput
                ? UNTextInputNotificationAction(identifier: a.id, title: a.title, options: options)
                : UNNotificationAction(identifier: a.id, title: a.title, options: options)
        }
        return UNNotificationCategory(identifier: "homatic.actions.\(String(hash, radix: 36))", actions: buttons,
                                      intentIdentifiers: [])
    }

    /// Adds the category (keeping the ones already registered) before the notification is shown.
    static func register(_ category: UNNotificationCategory) async {
        let center = UNUserNotificationCenter.current()
        var all = await center.notificationCategories()
        guard !all.contains(where: { $0.identifier == category.identifier }) else { return }
        all.insert(category)
        center.setNotificationCategories(all)
    }

    enum Image: Equatable {
        /// On the HA server (`/api/camera_proxy/...`, `/media/...`): fetched with the token.
        case ha(String)
        /// Anywhere else: fetched without it.
        case external(URL)
    }

    /// `image`, `attachment.url`, or a camera's current picture (`entity_id: camera.x`).
    var image: Image? {
        let s = data["image"]?.string ?? data["attachment"]?["url"]?.string
        if let s {
            if s.hasPrefix("/") { return .ha(String(s.dropFirst())) }
            if let u = URL(string: s), u.scheme == "https" { return .external(u) }
            return nil
        }
        if let id = data["entity_id"]?.string, id.hasPrefix("camera.") { return .ha("api/camera_proxy/\(id)") }
        return nil
    }

    /// Where a tap goes: `url` if it is a Homatic link, else the entity's more-info sheet.
    var link: URL? {
        if let s = data["url"]?.string, let u = URL(string: s), u.scheme == "homatic" { return u }
        return data["entity_id"]?.string.flatMap(DeepLink.entity)
    }

    /// The `mobile_app_notification_action` event the Companion app fires too, so existing automations match.
    func actionEvent(_ action: String, reply: String?) -> JSON {
        var eventData = data["action_data"]?.object ?? [:]
        eventData["action"] = .string(action)
        if let reply { eventData["reply_text"] = .string(reply) }
        if let tag = data["tag"] { eventData["tag"] = tag }
        return .object(["type": .string("fire_event"),
                        "data": .object(["event_type": .string("mobile_app_notification_action"),
                                         "event_data": .object(eventData)])])
    }

    func uri(for action: String) -> URL? {
        actions.first { $0.id == action }?.uri.flatMap(URL.init(string:))
    }
}
