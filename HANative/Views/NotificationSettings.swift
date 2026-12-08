import SwiftUI

/// Profile → Notifications: push from Home Assistant on this phone.
struct NotificationSettingsView: View {
    var body: some View {
        Form { NotificationsSection() }
            .scrollContentBackground(.hidden)
            .background(AppBackground())
            .navigationTitle("Notifications")
            .navigationBarTitleDisplayMode(.inline)
    }
}

/// Push notifications from Home Assistant (`notify.mobile_app_homatic`). Turning them on registers this phone as a
/// device in HA, so it is never done without the user asking.
struct NotificationsSection: View {
    @Environment(HAStore.self) private var store
    private var push: PushManager { .shared }

    var body: some View {
        Section {
            if let r = push.registration {
                LabeledContent("Service", value: "notify.\(r.service)")
                Button { Task { await push.sendTest() } } label: { Label("Send test notification", systemImage: "bell.badge") }
                    .disabled(push.busy)
                Button("Turn off", role: .destructive) { push.disable() }
            } else if push.permission == .denied {
                Button("Open iOS Settings") {
                    if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }
                }
            } else {
                Button { Task { await push.enable(userName: await userName()) } } label: {
                    HStack {
                        Label("Turn on notifications", systemImage: "bell")
                        if push.busy { Spacer(); ProgressView() }
                    }
                }
                .disabled(push.busy)
            }
            if let e = push.error { Text(e).foregroundStyle(.red) }
        } header: { Text("Notifications") } footer: {
            Text(push.registration == nil
                 ? "Adds this phone to Home Assistant as a device, so automations can send notifications to Homatic."
                 : "To stop for good, also delete the Homatic device in Home Assistant (Settings → Devices).")
        }
        .task { await push.refreshPermission() }
    }

    /// The signed-in HA user's display name ("Istvan Makary"); empty if it can't be read.
    private func userName() async -> String {
        (try? await store.connection.command(.object(["type": .string("auth/current_user")])))?["name"]?.string ?? ""
    }
}
