import SwiftUI

@main
struct HANativeApp: App {
    @State private var credentials = Credentials.load()
    @AppStorage(Appearance.key) private var appearance = Appearance.dark.rawValue

    init() {
        // Covers (music) and dashboard pictures come back from disk instead of the network.
        URLCache.shared = URLCache(memoryCapacity: 64 * 1024 * 1024, diskCapacity: 512 * 1024 * 1024)
    }

    var body: some Scene {
        WindowGroup {
            Group {
                #if DEBUG
                if let launch = GalleryLaunch.current {
                    GalleryLaunchView(launch: launch)
                } else {
                    app
                }
                #else
                app
                #endif
            }
            .fontDesign(.rounded)
            .preferredColorScheme(launchScheme ?? Appearance(rawValue: appearance)?.colorScheme ?? .dark)
        }
    }

    private var launchScheme: ColorScheme? {
        #if DEBUG
        return GalleryLaunch.current?.colorScheme
        #else
        return nil
        #endif
    }

    @ViewBuilder private var app: some View {
        if let credentials {
            RootView(credentials: credentials) { self.credentials = nil }
                .id(credentials.token.suffix(6))
        } else {
            SetupView { self.credentials = $0 }
        }
    }
}

/// Megjelenés – alapból sötét.
enum Appearance: String, CaseIterable, Identifiable {
    case dark, light, system
    static let key = "appearance"
    var id: String { rawValue }
    var title: String {
        switch self {
        case .dark: return String(localized: "Dark")
        case .light: return String(localized: "Light")
        case .system: return String(localized: "System")
        }
    }
    var colorScheme: ColorScheme? {
        switch self {
        case .dark: return .dark
        case .light: return .light
        case .system: return nil
        }
    }
}

struct RootView: View {
    let onSignOut: () -> Void
    @State private var store: HAStore
    @State private var tab = ""
    @State private var profilePath: [DashboardInfo] = []
    /// Set after the first failed attempt: the loading screen offers the server settings (e.g. away without a remote URL).
    @State private var connectFailed = false
    @State private var showServerSettings = false
    @AppStorage("last_dashboard") private var lastDashboard = ""
    @AppStorage(DashboardOrder.key) private var dashboardOrder = ""
    @Environment(\.scenePhase) private var scenePhase

    /// Bottom bar: up to 4 sidebar dashboards + Profil (max 5 items).
    static let maxDashboardTabs = 4
    static let profileTab = "_profil"

    init(credentials: Credentials, onSignOut: @escaping () -> Void) {
        _store = State(initialValue: HAStore(credentials: credentials))
        self.onSignOut = onSignOut
    }

    #if DEBUG
    /// Offline run on a mock store (`HA_FIXTURE`).
    init(store: HAStore, onSignOut: @escaping () -> Void) {
        _store = State(initialValue: store)
        self.onSignOut = onSignOut
    }
    #endif

    /// The app's own order (Profil → Dashboardok sorrendje), else the HA sidebar order.
    private var orderedDashboards: [DashboardInfo] { DashboardOrder.apply(store.dashboards, raw: dashboardOrder) }
    private var tabDashboards: [DashboardInfo] { DashboardOrder.tabs(orderedDashboards) }
    private var otherDashboards: [DashboardInfo] {
        let ids = Set(tabDashboards.map(\.id))
        return orderedDashboards.filter { !ids.contains($0.id) }
    }

    var body: some View {
        Group {
            if store.dashboards.isEmpty {
                VStack(spacing: 12) {
                    ProgressView()
                    Text(statusText).font(.footnote).foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    if connectFailed {
                        Button { showServerSettings = true } label: {
                            Label("Server settings", systemImage: "server.rack")
                        }
                        .buttonStyle(.bordered)
                        .padding(.top, 8)
                        Button("Sign out", role: .destructive, action: signOut)
                            .font(.footnote)
                    }
                }
                .padding(.horizontal, 32)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(AppBackground())
                .animation(.default, value: connectFailed)
                .onChange(of: store.connection.status) { _, s in
                    if case .failed = s { connectFailed = true }
                }
                .sheet(isPresented: $showServerSettings) {
                    NavigationStack {
                        ServerSettingsView()
                            .toolbar {
                                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { showServerSettings = false } }
                            }
                    }
                    .environment(store)
                }
            } else {
                TabView(selection: $tab) {
                    ForEach(tabDashboards) { d in
                        Tab(d.title, systemImage: Icons.symbol(mdi: d.icon, entity: nil), value: d.id) {
                            NavigationStack {
                                Group {
                                    if d.kind == .music {
                                        MusicScreen()
                                    } else {
                                        DashboardScreen(dashboard: d, onOpenDashboard: open, isRoot: true)
                                    }
                                }
                                .toolbar { ToolbarItem(placement: .topBarTrailing) { statusDot } }
                            }
                        }
                    }
                    Tab("Profile", systemImage: "person.crop.circle", value: Self.profileTab) {
                        NavigationStack(path: $profilePath) {
                            ProfileView(others: otherDashboards, onSignOut: signOut)
                                .scrollContentBackground(.hidden)
                                .background(AppBackground())
                                .navigationDestination(for: DashboardInfo.self) { d in
                                    if d.kind == .music {
                                        MusicScreen()
                                    } else {
                                        DashboardScreen(dashboard: d, onOpenDashboard: open)
                                    }
                                }
                        }
                    }
                }
                .themedTabBar()
            }
        }
        .environment(store)
        .onAppear { store.start() }
        .onChange(of: store.dashboards) { _, list in
            guard tab.isEmpty else { return }
            var wanted = lastDashboard
            #if DEBUG
            if let d = ProcessInfo.processInfo.environment["HA_DASHBOARD"] { wanted = d }
            #endif
            if let d = list.first(where: { $0.id == wanted }) { open(d) } else { tab = tabDashboards.first?.id ?? Self.profileTab }
        }
        .onChange(of: tab) { _, t in if t != Self.profileTab { lastDashboard = t } }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { store.connection.appBecameActive() }
        }
    }

    /// Tab dashboards switch tab; the rest open under Profil.
    private func open(_ d: DashboardInfo) {
        if tabDashboards.contains(d) {
            tab = d.id
        } else {
            tab = Self.profileTab
            profilePath = [d]
        }
    }

    private func signOut() {
        #if DEBUG
        if store.connection.mock != nil { return } // offline run: keep the real saved credentials
        #endif
        store.connection.stop()
        Credentials.clear()
        onSignOut()
    }

    private var statusText: String {
        switch store.connection.status {
        case .failed(let m): return m
        default: return String(localized: "Connecting…")
        }
    }

    @ViewBuilder private var statusDot: some View {
        switch store.connection.status {
        case .connected: EmptyView()
        case .connecting: ProgressView().controlSize(.small)
        case .disconnected, .failed: Image(systemName: "wifi.exclamationmark").foregroundStyle(.orange)
        }
    }
}

struct ProfileView: View {
    let others: [DashboardInfo]
    let onSignOut: () -> Void
    @Environment(HAStore.self) private var store
    @AppStorage(Appearance.key) private var appearance = Appearance.dark.rawValue

    var body: some View {
        List {
            if !others.isEmpty {
                Section("More dashboards") {
                    ForEach(others) { d in
                        NavigationLink(value: d) {
                            Label(d.title, systemImage: Icons.symbol(mdi: d.icon, entity: nil))
                        }
                    }
                }
            }
            Section("Appearance") {
                Picker("Appearance", selection: $appearance) {
                    ForEach(Appearance.allCases) { Text($0.title).tag($0.rawValue) }
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
            }
            Section("Server") {
                LabeledContent("Status", value: statusText)
                if let url = store.connection.baseURL {
                    LabeledContent("Address", value: url.host() ?? url.absoluteString)
                }
                LabeledContent("Entities", value: "\(store.entityIDs.count)")
                NavigationLink("Addresses and home Wi-Fi") { ServerSettingsView() }
            }
            Section("Navigation") {
                NavigationLink { DashboardOrderView() } label: {
                    Label("Dashboard order", systemImage: "arrow.up.arrow.down")
                }
            }
            Section {
                Button("Sign out", role: .destructive, action: onSignOut)
            }
        }
        .navigationTitle("Profile")
    }

    private var statusText: String {
        switch store.connection.status {
        case .connected: return String(localized: "Connected") + (store.connection.route.map { " · \($0.title)" } ?? "")
        case .connecting: return String(localized: "Connecting…")
        case .disconnected: return String(localized: "Disconnected")
        case .failed(let m): return m
        }
    }
}

struct SetupView: View {
    let onDone: (Credentials) -> Void
    @State private var local = "http://homeassistant.local:8123"
    @State private var remote = ""
    @State private var token = ""
    @State private var testing = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    URLField(placeholder: "http://homeassistant.local:8123", text: $local)
                } header: { Text("Local address") }
                Section {
                    URLField(placeholder: "https://….ui.nabu.casa", text: $remote)
                } header: { Text("Remote address (Nabu Casa, optional)") }
                Section {
                    SecureField("Long-lived access token", text: $token)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                } header: { Text("Token") } footer: {
                    Text("HA → Profile → Security → Long-lived access tokens. The token is stored in the Keychain, only on this device.")
                }
                if let error { Section { Text(error).foregroundStyle(.red) } }
                Section {
                    Button { Task { await test() } } label: {
                        if testing { ProgressView() } else { Text("Connect") }
                    }
                    .disabled(token.isEmpty || testing)
                }
            }
            .navigationTitle("Home")
        }
    }

    /// With a remote address the token is only checked over https.
    private func test() async {
        error = nil
        testing = true; defer { testing = false }
        let tok = token.trimmingCharacters(in: .whitespacesAndNewlines)
        let c: Credentials
        do { c = try ServerAddress.validate(local: local, remote: remote, token: tok) }
        catch { self.error = error.localizedDescription; return }
        do {
            try await Self.probe(c.remoteURL ?? c.localURL!, token: tok, timeout: c.remoteURL == nil ? 5 : 10)
        } catch {
            self.error = error.localizedDescription
            return
        }
        c.save()
        onDone(c)
    }

    /// GET /api/: 200 with a valid token; without a token an HA server answers 401.
    private static func probe(_ base: URL, token: String?, timeout: TimeInterval) async throws {
        var req = URLRequest(url: base.appendingPathComponent("api/"))
        if let token { req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        req.timeoutInterval = timeout
        let (_, resp) = try await URLSession.shared.data(for: req)
        guard let http = resp as? HTTPURLResponse else { throw HAError.notConnected }
        if token == nil { guard http.statusCode == 401 else { throw HAError.notConnected }; return }
        guard http.statusCode == 200 else { throw HAError.authFailed("HTTP \(http.statusCode)") }
    }
}
