import SwiftUI

/// Local + remote (Nabu Casa) address and the home Wi-Fi networks the local address belongs to.
struct ServerSettingsView: View {
    @Environment(HAStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var local = ""
    @State private var remote = ""
    @State private var error: String?
    @State private var loaded = false
    @State private var ssids: [String] = []
    @State private var addingSSID = false

    var body: some View {
        Form {
            Section("Connection") {
                LabeledContent("Status", value: store.connection.statusText)
                if !store.entityIDs.isEmpty {
                    LabeledContent("Entities", value: "\(store.entityIDs.count)")
                }
            }
            Section {
                URLField(placeholder: "http://homeassistant.local:8123", text: $local)
            } header: { Text("Local address") } footer: {
                Text("Used on the home Wi-Fi. If no home Wi-Fi is set, it is tried first on any Wi-Fi, but the token is only sent here if the address answers as Home Assistant.")
            }
            Section {
                URLField(placeholder: "https://….ui.nabu.casa", text: $remote)
            } header: { Text("Remote address (Nabu Casa)") } footer: {
                Text("Away from home, and when the local address doesn't respond.")
            }
            Section {
                ForEach(ssids, id: \.self) { Label($0, systemImage: "wifi") }
                    .onDelete { ssids.remove(atOffsets: $0) }
                Button { Task { await addCurrent() } } label: {
                    HStack {
                        Label("Add current Wi-Fi", systemImage: "plus.circle")
                        if addingSSID { Spacer(); ProgressView() }
                    }
                }
                .disabled(addingSSID)
            } header: { Text("Home Wi-Fi") } footer: {
                Text("On other Wi-Fi networks and on cellular the remote address is used. iOS only reveals the Wi-Fi name with location access.")
            }
            NotificationsSection()
            if let error { Section { Text(error).foregroundStyle(.red) } }
        }
        .scrollContentBackground(.hidden)
        .background(AppBackground())
        .navigationTitle("Server")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) { Button("Save", action: save) }
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            let c = store.credentials
            local = c.localURL?.absoluteString ?? ""
            remote = c.remoteURL?.absoluteString ?? ""
            ssids = c.homeSSIDs
        }
    }

    private func addCurrent() async {
        error = nil
        addingSSID = true; defer { addingSSID = false }
        guard await LocationAccess.shared.request() else {
            error = String(localized: "Location access is needed for the Wi-Fi name: Settings → Home → Location → While Using the App.")
            return
        }
        guard let s = await WiFi.currentSSID() else {
            error = String(localized: "Couldn't read the Wi-Fi name. Are you on Wi-Fi?")
            return
        }
        if !ssids.contains(s) { ssids.append(s) }
    }

    private func save() {
        error = nil
        let c: Credentials
        do { c = try ServerAddress.validate(local: local, remote: remote, auth: store.credentials.auth, ssids: ssids) }
        catch { self.error = error.localizedDescription; return }
        if c != store.credentials { store.connection.update(c) }
        dismiss()
    }
}

struct URLField: View {
    let placeholder: String
    @Binding var text: String
    var body: some View {
        TextField(placeholder, text: $text)
            .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
    }
}

enum ServerAddress {
    struct Invalid: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    static func validate(local: String, remote: String, auth: Credentials.Auth, ssids: [String] = []) throws -> Credentials {
        let l = local.trimmingCharacters(in: .whitespaces), r = remote.trimmingCharacters(in: .whitespaces)
        let lu = Credentials.normalize(l, defaultScheme: "http")
        let ru = Credentials.normalize(r, defaultScheme: "https")
        if !l.isEmpty, lu == nil { throw Invalid(message: String(localized: "Invalid local address")) }
        if !r.isEmpty, ru == nil { throw Invalid(message: String(localized: "Invalid remote address")) }
        if let ru, ru.scheme != "https" { throw Invalid(message: String(localized: "The remote address must use https")) }
        if lu == nil, ru == nil { throw Invalid(message: String(localized: "At least one address is required")) }
        return Credentials(localURL: lu, remoteURL: ru, homeSSIDs: ssids, auth: auth)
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
