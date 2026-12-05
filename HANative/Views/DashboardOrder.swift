import SwiftUI

/// The app's own dashboard order (UserDefaults only – HA isn't touched). Empty = the HA sidebar order.
enum DashboardOrder {
    static let key = "dashboard_order"

    static func ids(_ raw: String) -> [String] { raw.split(separator: "\n").map(String.init) }

    /// Saved ids first in their order; new / unknown dashboards after them, in HA order.
    static func apply(_ dashboards: [DashboardInfo], raw: String) -> [DashboardInfo] {
        let saved = ids(raw)
        guard !saved.isEmpty else { return dashboards }
        let rank = Dictionary(saved.enumerated().map { ($1, $0) }, uniquingKeysWith: { a, _ in a })
        return dashboards.enumerated()
            .sorted { (rank[$0.element.id] ?? Int.max, $0.offset) < (rank[$1.element.id] ?? Int.max, $1.offset) }
            .map(\.element)
    }

    /// Bottom bar: the first few dashboards that are shown in the HA sidebar.
    static func tabs(_ ordered: [DashboardInfo]) -> [DashboardInfo] {
        Array(ordered.filter(\.showInSidebar).prefix(RootView.maxDashboardTabs))
    }
}

struct DashboardOrderView: View {
    @Environment(HAStore.self) private var store
    @AppStorage(DashboardOrder.key) private var raw = ""

    var body: some View {
        let ordered = DashboardOrder.apply(store.dashboards, raw: raw)
        let tabIDs = Set(DashboardOrder.tabs(ordered).map(\.id))
        List {
            Section {
                ForEach(ordered) { d in
                    HStack {
                        Label(d.title, systemImage: Icons.symbol(mdi: d.icon, entity: nil))
                        Spacer()
                        Text(tabIDs.contains(d.id) ? String(localized: "Tab bar") : d.showInSidebar ? String(localized: "Under Profile") : String(localized: "Under Profile · hidden"))
                            .font(Typo.caption)
                            .foregroundStyle(tabIDs.contains(d.id) ? Theme.accent : .secondary)
                    }
                }
                .onMove { from, to in
                    var ids = ordered.map(\.id)
                    ids.move(fromOffsets: from, toOffset: to)
                    raw = ids.joined(separator: "\n")
                }
            } footer: {
                Text("The first \(RootView.maxDashboardTabs) dashboards (shown in the HA sidebar) go to the tab bar, the rest under Profile. The order is stored only on this device; nothing changes in HA.")
            }
            if !raw.isEmpty {
                Section {
                    Button("Reset to HA order") { raw = "" }
                }
            }
        }
        .environment(\.editMode, .constant(.active))
        .scrollContentBackground(.hidden)
        .background(AppBackground())
        .navigationTitle("Dashboard order")
        .navigationBarTitleDisplayMode(.inline)
    }
}
