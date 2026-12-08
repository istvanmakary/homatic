import AuthenticationServices
import SwiftUI

@main
struct HANativeApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var credentials = Credentials.load()
    @AppStorage(Appearance.key) private var appearance = Appearance.dark.rawValue

    init() {
        // Covers (music) and dashboard pictures come back from disk instead of the network.
        URLCache.shared = URLCache(memoryCapacity: 64 * 1024 * 1024, diskCapacity: 512 * 1024 * 1024)
        AppIntentsBridge.shared.install()
    }

    var body: some Scene {
        WindowGroup {
            Group {
                #if DEBUG
                if Self.isUnitTestHost {
                    Color.clear // unit tests: no connection, no saved credentials touched
                } else if let launch = GalleryLaunch.current {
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

    #if DEBUG
    /// Hosting `HANativeTests` (the scheme's test action sets `HA_UNIT_TESTS`).
    static let isUnitTestHost = ProcessInfo.processInfo.environment["HA_UNIT_TESTS"] != nil
    #endif

    private var launchScheme: ColorScheme? {
        #if DEBUG
        return GalleryLaunch.current?.colorScheme
        #else
        return nil
        #endif
    }

    @ViewBuilder private var app: some View {
        if let credentials {
            RootView(credentials: credentials, onSignIn: { self.credentials = $0 }) { self.credentials = nil }
                .id(credentials.auth.id)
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

/// App language: the OS language by default, or a fixed one. iOS picks the language when the app starts
/// (`AppleLanguages`), so a change shows after a restart.
enum AppLanguage: String, CaseIterable, Identifiable {
    case system = "", en, hu
    static let key = "app_language"
    /// The choice the running app was started with.
    static let atLaunch = AppLanguage(rawValue: UserDefaults.standard.string(forKey: key) ?? "") ?? .system
    var id: String { rawValue }
    var title: String {
        switch self {
        case .system: return String(localized: "System")
        case .en: return "English"
        case .hu: return "Magyar"
        }
    }

    static func apply(_ raw: String) {
        if raw.isEmpty { UserDefaults.standard.removeObject(forKey: "AppleLanguages") }
        else { UserDefaults.standard.set([raw], forKey: "AppleLanguages") }
    }
}

struct RootView: View {
    var onSignIn: (Credentials) -> Void = { _ in }
    let onSignOut: () -> Void
    @State private var store: HAStore
    @State private var tab = ""
    @State private var profilePath: [DashboardInfo] = []
    /// Set after the first failed attempt: the loading screen offers the server settings (e.g. away without a remote URL).
    @State private var connectFailed = false
    @State private var showServerSettings = false
    /// Opened from a widget / Live Activity (`homatic://entity/<id>`).
    @State private var linkedEntity: String?
    @AppStorage("last_dashboard") private var lastDashboard = ""
    @AppStorage(DashboardOrder.key) private var dashboardOrder = ""
    @Environment(\.scenePhase) private var scenePhase

    /// Bottom bar: up to 4 sidebar dashboards + Profil (max 5 items).
    static let maxDashboardTabs = 4
    static let profileTab = "_profil"

    init(credentials: Credentials, onSignIn: @escaping (Credentials) -> Void, onSignOut: @escaping () -> Void) {
        _store = State(initialValue: HAStore(credentials: credentials))
        self.onSignIn = onSignIn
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
            if store.connection.needsLogin {
                ReloginView(credentials: store.credentials, onSignIn: onSignIn, onSignOut: signOut)
            } else if store.dashboards.isEmpty {
                VStack(spacing: 12) {
                    LoadingView(text: statusText)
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
        .errorToast(store)
        .onAppear {
            store.start()
            #if DEBUG
            if store.connection.mock != nil { return } // offline run: Siri keeps using the real server
            #endif
            AppIntentsBridge.shared.store = store
        }
        .onChange(of: store.dashboards) { _, list in
            guard tab.isEmpty else { return }
            var wanted = lastDashboard
            #if DEBUG
            if let d = ProcessInfo.processInfo.environment["HA_DASHBOARD"] { wanted = d }
            #endif
            if let d = list.first(where: { $0.id == wanted }) { open(d) } else { tab = tabDashboards.first?.id ?? Self.profileTab }
        }
        .onChange(of: tab) { _, t in if t != Self.profileTab { lastDashboard = t } }
        .onOpenURL { url in
            if let id = DeepLink.entityID(url) { linkedEntity = id }
        }
        .onChange(of: PushManager.shared.pendingLink, initial: true) { _, url in
            // A tapped notification (also the one that launched the app).
            guard let url else { return }
            PushManager.shared.pendingLink = nil
            if let id = DeepLink.entityID(url) { linkedEntity = id }
        }
        .sheet(item: Binding(get: { linkedEntity.map(IdentifiedString.init) }, set: { linkedEntity = $0?.id })) { item in
            MoreInfoSheet(entityID: item.id)
                .presentationDetents([.medium, .large])
                .environment(store)
        }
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
        let connection = store.connection
        Task { await connection.signOut() } // stops now, revokes the refresh token in the background
        Credentials.clear()
        EntityCatalog.clear()
        WidgetSync.clear()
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
    @AppStorage(AppLanguage.key) private var language = AppLanguage.system.rawValue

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
            Section("Settings") {
                NavigationLink { ServerSettingsView() } label: {
                    LabeledContent {
                        Text(store.connection.shortStatus)
                    } label: {
                        Label("Server", systemImage: "server.rack")
                        if let url = store.connection.baseURL { Text(url.host() ?? url.absoluteString) }
                    }
                }
                NavigationLink { NotificationSettingsView() } label: {
                    LabeledContent {
                        Text(PushManager.shared.registration == nil ? "Off" : "On")
                    } label: {
                        Label("Notifications", systemImage: "bell")
                    }
                }
                NavigationLink { AppearanceSettingsView() } label: {
                    LabeledContent {
                        Text((Appearance(rawValue: appearance) ?? .dark).title)
                    } label: {
                        Label("Appearance", systemImage: "circle.lefthalf.filled")
                    }
                }
                NavigationLink { LanguageSettingsView() } label: {
                    LabeledContent {
                        Text((AppLanguage(rawValue: language) ?? .system).title)
                    } label: {
                        Label("Language", systemImage: "globe")
                    }
                }
                NavigationLink { DashboardOrderView() } label: {
                    Label("Dashboard order", systemImage: "arrow.up.arrow.down")
                }
                NavigationLink { SiriSettingsScreen() } label: {
                    Label("Siri, Widgets & Shortcuts", systemImage: "waveform")
                }
            }
            Section {
                Button("Sign out", role: .destructive, action: onSignOut)
            }
        }
        .navigationTitle("Profile")
    }
}

struct SetupView: View {
    let onDone: (Credentials) -> Void
    @Environment(\.webAuthenticationSession) private var webAuth
    @State private var local = "http://homeassistant.local:8123"
    @State private var remote = ""
    @State private var token = ""
    @State private var showToken = false
    @State private var signingIn = false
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
                if let error { Section { Text(error).foregroundStyle(.red) } }
                Section {
                    Button { Task { await signIn() } } label: {
                        HStack {
                            Text("Sign in").fontWeight(.semibold)
                            if signingIn { Spacer(); ProgressView() }
                        }
                    }
                    .disabled(signingIn || testing)
                } footer: {
                    Text("Sign in on your Home Assistant's own page (password, two-step code). Over the remote address if set, otherwise the local one.")
                }
                Section {
                    DisclosureGroup("Use a token instead", isExpanded: $showToken) {
                        SecureField("Long-lived access token", text: $token)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                        Button { Task { await test() } } label: {
                            if testing { ProgressView() } else { Text("Connect") }
                        }
                        .disabled(token.isEmpty || testing || signingIn)
                    }
                } footer: {
                    if showToken {
                        Text("HA → Profile → Security → Long-lived access tokens. The token is stored in the Keychain, only on this device.")
                    }
                }
            }
            .navigationTitle("Home")
        }
    }

    private func signIn() async {
        error = nil
        signingIn = true; defer { signingIn = false }
        do {
            let c = try ServerAddress.validate(local: local, remote: remote, auth: .longLived(""))
            if let signedIn = try await LoginFlow.run(c, webAuth: webAuth) { onDone(signedIn) }
        } catch {
            self.error = error.localizedDescription
        }
    }

    /// With a remote address the token is only checked over https.
    private func test() async {
        error = nil
        testing = true; defer { testing = false }
        let tok = token.trimmingCharacters(in: .whitespacesAndNewlines)
        let c: Credentials
        do { c = try ServerAddress.validate(local: local, remote: remote, auth: .longLived(tok)) }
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

/// HA login for the given addresses: on the https remote if set, else on the local address once it answers as HA.
enum LoginFlow {
    /// Saved credentials with the new refresh token; nil if the user closed the login page.
    @MainActor
    static func run(_ c: Credentials, webAuth: WebAuthenticationSession) async throws -> Credentials? {
        let base: URL
        if let r = c.remoteURL { base = r }
        else if let l = c.localURL, await HAConnection.looksLikeHA(l, timeout: 5) { base = l }
        else { throw ServerAddress.Invalid(message: String(localized: "The local address doesn't answer as Home Assistant")) }
        let auth: Credentials.Auth
        do {
            auth = try await HAAuth.login(base: base) { url in
                try await webAuth.authenticate(using: url, callback: .customScheme("homatic"),
                                               preferredBrowserSession: .ephemeral, additionalHeaderFields: [:])
            }
        } catch let e as ASWebAuthenticationSessionError where e.code == .canceledLogin {
            return nil
        }
        var signedIn = c
        signedIn.auth = auth
        signedIn.save()
        return signedIn
    }
}

/// The refresh token was revoked in HA: sign in again (same addresses) or sign out.
struct ReloginView: View {
    let credentials: Credentials
    let onSignIn: (Credentials) -> Void
    let onSignOut: () -> Void
    @Environment(\.webAuthenticationSession) private var webAuth
    @State private var signingIn = false
    @State private var error: String?

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "person.crop.circle.badge.exclamationmark")
                .font(.system(size: 44)).foregroundStyle(.secondary)
            Text("The session has expired. Please sign in again.")
                .multilineTextAlignment(.center)
            if let error { Text(error).font(.footnote).foregroundStyle(.red).multilineTextAlignment(.center) }
            Button { Task { await signIn() } } label: {
                if signingIn { ProgressView() } else { Text("Sign in") }
            }
            .buttonStyle(.borderedProminent)
            .disabled(signingIn)
            .padding(.top, 6)
            Button("Sign out", role: .destructive, action: onSignOut).font(.footnote)
        }
        .padding(.horizontal, 32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppBackground())
    }

    private func signIn() async {
        error = nil
        signingIn = true; defer { signingIn = false }
        do { if let c = try await LoginFlow.run(credentials, webAuth: webAuth) { onSignIn(c) } }
        catch { self.error = error.localizedDescription }
    }
}
